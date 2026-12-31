import AppKit
import HydrantCore
import SwiftUI

// Renders the main screens to PNG files, off screen and on synthetic data only.
// Compiled together with the app sources by scripts/snapshots.sh.
@MainActor func pump(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }

@MainActor func capture(_ view: some View, _ name: String, dark: Bool, size: CGSize) {
    let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size),
                          styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
    window.orderBack(nil)
    pump(1)
    let content = window.contentView!
    let image = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
    window.effectiveAppearance.performAsCurrentDrawingAppearance { content.cacheDisplay(in: content.bounds, to: image) }
    try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2] + "/\(name).png"))
    // Views left alive would keep working on the shared model.
    window.contentView = nil
    window.close()
}

@MainActor func run() {
    NSApplication.shared.setActivationPolicy(.accessory)
    // Folders granted by an earlier run belong to other files. The preferences are those of this tool only.
    UserDefaults.standard.removeObject(forKey: "grantedFolders")
    let model = AppModel()
    model.settings.largeFileMB = 1
    let base = URL(fileURLWithPath: CommandLine.arguments[1])
    let home = base.appending(path: "home"), apps = base.appending(path: "Applications")
    // Nothing real may appear: neither files nor installed apps.
    guard PathTools.realHome == home.path else { fatalError("HYDRANT_TEST_HOME is not set") }
    model.appFolders = [apps.path]
    model.backgroundFolders = [(home.path + "/Library/LaunchAgents", .user)]
    model.access.grant([home, apps])
    model.refreshVolume()
    let size = CGSize(width: 1000, height: 680)
    func shot(_ destination: Destination, _ name: String, dark: Bool = false) {
        model.destination = destination
        capture(RootView().environment(model), name, dark: dark, size: size)
    }
    shot(.cleanup(.system), "0-empty")
    model.analyze()
    while model.scan.isRunning || !model.hasScanned { pump(0.05) }
    model.findDuplicates()
    while model.duplicateProgress != nil { pump(0.05) }
    shot(.overview, "1-overview")
    shot(.overview, "1-overview-dark", dark: true)
    shot(.cleanup(nil), "1-cleanup")
    shot(.cleanup(nil), "1-cleanup-dark", dark: true)
    shot(.diskMap, "2-map")
    shot(.largeFiles, "3-large")
    shot(.duplicates, "4-duplicates")
    shot(.history, "5-history", dark: true)
    shot(.cleanup(.developer), "7-developer")
    var isReady = false
    Task { await model.loadApps(); await model.findLeftovers(); isReady = true }
    while !isReady { pump(0.05) }
    shot(.applications, "8-apps")
    shot(.leftovers, "9-leftovers")
    shot(.backups, "10-disks")
    shot(.cloud, "11-cloud")
    shot(.loginItems, "12-login", dark: true)
    for (chart, name) in [("rings", "13-rings"), ("folders", "14-folders")] {
        UserDefaults.standard.set(chart, forKey: "diskChart")
        shot(.diskMap, name, dark: chart == "rings")
    }
    UserDefaults.standard.set("map", forKey: "diskChart")
    if let player = model.apps?.first(where: { $0.name == "Player" }) {
        capture(AppDetailView(app: player).background(Color.hydrantBackground).environment(model), "15-app-detail", dark: false, size: CGSize(width: 760, height: 420))
    }
    for tab in SettingsView.Tab.allCases {
        capture(SettingsView(tab: tab).environment(model), "16-settings-\(tab.rawValue)", dark: false, size: CGSize(width: 540, height: 460))
    }
    let tree = model.trees[0]
    let items = tree.largeFiles(.init(minimumBytes: 1_000_000)).compactMap { model.manualItem(tree: tree, index: $0) }
    capture(CleanupReviewSheet(plan: CleanupPlan(items: items)).environment(model), "6-review", dark: false, size: CGSize(width: 820, height: 560))
}
run()
