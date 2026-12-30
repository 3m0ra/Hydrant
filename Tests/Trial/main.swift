import AppKit
import HydrantCore
import SwiftUI

// Drives the app's own model through complete tasks, without showing anything.
// Synthetic files go to the real Trash and come back. Compiled by scripts/trial.sh.
@MainActor func check(_ condition: Bool, _ what: String) {
    print(condition ? "✔ \(what)" : "✘ \(what)")
    if !condition { exit(1) }
}

@MainActor func wait(_ what: String, until condition: () -> Bool) {
    let limit = Date(timeIntervalSinceNow: 60)
    while !condition(), Date() < limit { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
    check(condition(), what)
}

@MainActor func perform(_ work: @escaping @MainActor () async -> Void) {
    var isDone = false
    Task { await work(); isDone = true }
    while !isDone { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
}

@MainActor func run() {
    let home = URL(fileURLWithPath: CommandLine.arguments[1]).appending(path: "home")
    guard PathTools.realHome == home.path else { fatalError("HYDRANT_TEST_HOME is not set") }
    let exists = { (relative: String) in FileManager.default.fileExists(atPath: home.path + "/" + relative) }
    let model = AppModel()
    model.appFolders = []
    model.backgroundFolders = [(home.path + "/Library/LaunchAgents", .user)]
    model.access.grant([home])

    func finish(_ items: [CleanupItem], dryRun: Bool = false) -> CleanupReport {
        model.review(items)
        guard let plan = model.pendingPlan else { fatalError("no plan") }
        var report: CleanupReport?
        perform { report = await model.run(plan, dryRun: dryRun, control: ScanControl()) { _ in } }
        model.pendingPlan = nil
        for failure in report!.failures { print("  refused: \(failure.path) \(failure.reason)") }
        return report!
    }
    func putBackLatest() {
        let records = model.historyEntries.first?.records ?? []
        check(!records.isEmpty && records.allSatisfy { $0.trashedPath != nil }, "history can put items back")
        perform { for record in records { await model.restore(record) } }
        check(!model.isShowingError, "nothing went wrong \(model.errorMessage ?? "")")
    }

    model.analyze()
    wait("analysis finishes") { model.hasScanned && !model.scan.isRunning }
    let finding = { (name: String) in model.findings.first { $0.path.hasSuffix(name) } }
    check(finding("Installer.dmg") != nil && finding("node_modules") != nil && finding("DerivedData/Sample-abc") != nil, "suggestions found")

    let chosen = ["Installer.dmg", "node_modules"].compactMap { finding($0)?.cleanupItem }
    check(finish(chosen, dryRun: true).moved.count == 2 && exists("Downloads/Installer.dmg"), "simulation moves nothing")
    let report = finish(chosen)
    check(report.moved.count == 2 && report.failures.isEmpty, "two items moved")
    check(!exists("Downloads/Installer.dmg") && !exists("Developer/website/node_modules"), "they left their folders")
    putBackLatest()
    check(exists("Downloads/Installer.dmg") && exists("Developer/website/node_modules/library/index.js"), "they are back")

    model.findDuplicates()
    wait("duplicates found") { model.duplicateProgress == nil && model.duplicates?.count == 1 }

    perform { await model.loadApps() }
    guard let app = model.apps?.first(where: { $0.name == "Trial Player" }) else { fatalError("app not listed") }
    var data: [AppDataItem] = []
    perform { data = await model.data(of: app) }
    check(data.count == 2, "settings and cache linked to the app")
    let removal = finish([app.cleanupItem].compactMap { $0 } + data.compactMap(\.cleanupItem))
    check(removal.moved.count == 3 && removal.failures.isEmpty && !exists("Applications/Trial Player.app"), "app uninstalled with its files")
    putBackLatest()
    check(exists("Applications/Trial Player.app/Contents/Info.plist") && exists("Library/Preferences/org.trial.player.plist"), "app is back")

    perform { await model.findLeftovers() }
    let ids = model.leftovers?.map(\.bundleID) ?? []
    check(ids.contains("com.gone.editor") && !ids.contains("org.trial.player"), "only the removed app has leftovers")
    perform { await model.clearHistory() }
}
run()
print("Trial passed")
