import Foundation
import Testing
@testable import HydrantCore

private let appID = "com.example.editor"

@Suite struct ApplicationPolicyTests {
    let policy = SafetyPolicy(home: "/Users/test", authorizedRoots: ["/Users/test", "/Applications"])

    @Test(arguments: [
        "/Applications/Editor.app", "/Applications/Suite/Editor.app", "/Users/test/Applications/Editor.app",
    ])
    func acceptsBundles(path: String) {
        #expect(policy.denial(for: path, purpose: .application(bundleID: appID)) == nil)
    }

    @Test(arguments: [
        ("/Applications", appID), ("/Applications/Editor", appID), ("/Applications/a/b/Editor.app", appID),
        ("/Applications/Editor.app/Contents/Helper.app", appID), ("/System/Applications/Mail.app", appID),
        ("/Applications/../System/Mail.app", appID), ("/Users/test/Documents/Editor.app", appID), ("/usr/Editor.app", appID),
        ("/Applications/Safari.app", "com.apple.Safari"), ("/Applications/Safari.app", "COM.APPLE.Safari"),
        ("/Applications/Editor.app", ""), ("/Applications/Editor.app", "com..x"), ("/Applications/Editor.app", "com/x.y"),
    ])
    func refusesBundles(path: String, id: String) {
        #expect(policy.denial(for: path, purpose: .application(bundleID: id)) != nil)
    }

    @Test func bundlesNeedTheFolderToBeGranted() {
        let homeOnly = SafetyPolicy(home: "/Users/test", authorizedRoots: ["/Users/test"])
        #expect(homeOnly.denial(for: "/Applications/Editor.app", purpose: .application(bundleID: appID)) == .outsideAuthorizedFolders)
        #expect(homeOnly.denial(for: "/Users/test/Applications/Editor.app", purpose: .application(bundleID: appID)) == nil)
    }

    @Test(arguments: [
        "Preferences/com.example.editor.plist", "Application Support/com.example.editor", "Containers/com.example.editor",
        "Saved Application State/com.example.editor.savedState", "Caches/COM.example.Editor", "Logs/com.example.editor",
        "Preferences/ByHost/com.example.editor.00000000-0000-1000-8000-000000000000.plist",
    ])
    func acceptsExactData(relative: String) {
        let path = "/Users/test/Library/" + relative
        #expect(policy.denial(for: path, purpose: .applicationData(bundleID: appID)) == nil)
        // The same place stays closed to an ordinary cleanup, caches and logs aside.
        if !relative.hasPrefix("Caches"), !relative.hasPrefix("Logs") { #expect(policy.denial(for: path) != nil) }
    }

    @Test(arguments: [
        "Preferences/com.example.editor2.plist", "Preferences/com.example.plist", "Preferences/com.example.editor",
        "Preferences/ByHost/com.example.editor.plist", "Preferences/ByHost/com.example.editor.extra.plist",
        "Application Support", "Application Support/Editor", "Application Support/com.example.editor/inner",
        "Containers/com.example.editor.helper", "Group Containers/com.example.editor", "Keychains/com.example.editor",
        "Mail/com.example.editor", "LaunchAgents/com.example.editor.plist", "Mobile Documents/com.example.editor",
    ])
    func refusesNeighbours(relative: String) {
        #expect(policy.denial(for: "/Users/test/Library/" + relative, purpose: .applicationData(bundleID: appID)) != nil)
    }

    @Test func refusesSystemData() {
        let path = "/Users/test/Library/Preferences/com.apple.finder.plist"
        #expect(policy.denial(for: path, purpose: .applicationData(bundleID: "com.apple.finder")) == .systemApplication)
    }
}

@Suite struct ApplicationTests {
    private func inspect(_ path: String) throws -> InstalledApp {
        try #require(try AppInspector.inspect(path, control: ScanControl()))
    }

    @Test func readsBundles() async throws {
        let f = try Fixture()
        try f.app("Editor", id: appID)
        try f.app("Player", id: "com.example.player", in: "Applications/Suite")
        try f.app("Uninstall Player", id: "com.example.uninstall", in: "Applications/Suite")
        try f.app("Inner", id: "com.example.inner", in: "Applications/Editor.app/Contents/Library/LoginItems")
        let apps = try await AppCatalog.scan(folders: [f.base + "/Applications"])
        #expect(apps.map(\.name) == ["Editor", "Player", "Uninstall Player"])
        #expect(apps[0].bundleID == appID && apps[0].version == "1.2" && apps[0].bytes > 5000)
        #expect(apps[0].architectures == [.arm64, .intel64] && apps[0].uninstallerPath == nil)
        #expect(apps[1].uninstallerPath?.hasSuffix("Suite/Uninstall Player.app") == true)
    }

    @Test func uninstallsAndPutsBack() async throws {
        let f = try Fixture()
        // Apps ship certificates and databases: they leave with the bundle.
        let app = try inspect(try f.app("Editor", id: appID, extra: ["Contents/Resources/cacert.pem", "Contents/Resources/seed.sqlite"]))
        let settings = try f.file("Library/Preferences/\(appID).plist")
        let data = try await AppDataFinder(policy: f.policy()).data(of: app)
        let items = [try #require(app.cleanupItem)] + data.compactMap(\.cleanupItem)
        #expect(items.count == 2)
        let engine = CleanupEngine(safety: f.safety())
        let report = await engine.run(CleanupPlan(items: items), dryRun: false)
        #expect(report.failures.isEmpty && !f.exists(app.path) && !f.exists(settings))
        for record in report.moved {
            let copy = try JSONDecoder().decode(RestoreRecord.self, from: JSONEncoder().encode(record))
            try await engine.restore(copy)
        }
        #expect(f.exists(app.path) && f.exists(settings))
    }

    @Test func dataStaysWhenTheAppStays() async throws {
        let f = try Fixture()
        let app = try inspect(try f.app("Editor", id: appID, extra: ["Contents/Library/SystemExtensions/x"]))
        let settings = try f.file("Library/Preferences/\(appID).plist")
        let data = try await AppDataFinder(policy: f.policy()).data(of: app)
        for dryRun in [true, false] {
            let report = await CleanupEngine(safety: f.safety()).run(
                CleanupPlan(items: data.compactMap(\.cleanupItem) + [try #require(app.cleanupItem)]), dryRun: dryRun)
            #expect(report.moved.isEmpty && Set(report.failures.map(\.reason)) == [.systemExtension, .applicationStillInstalled])
        }
        #expect(f.exists(app.path) && f.exists(settings))
    }

    @Test func refusesRunningReplacedAndSystemApps() throws {
        let f = try Fixture()
        let app = try inspect(try f.app("Editor", id: appID))
        let item = try #require(app.cleanupItem)
        #expect(denial { try f.safety(running: [appID]).verify(item, control: ScanControl()) } == .applicationRunning)
        // Same folder, other app.
        try f.app("Editor", id: "com.example.other")
        #expect(denial { try f.safety().verify(item, control: ScanControl()) } == .bundleMismatch)
        #expect(try inspect(try f.app("System", id: "com.apple.system")).cleanupItem == nil)
        // Something personal left loose inside the bundle, outside what the developer ships.
        let odd = try inspect(try f.app("Odd", id: "com.example.odd", extra: ["mine.sqlite"]))
        #expect(denial { try f.safety().verify(try #require(odd.cleanupItem), control: ScanControl()) } == .containsProtectedItems)
    }

    @Test func classifiesData() async throws {
        let f = try Fixture()
        let app = try inspect(try f.app("Editor", id: appID))
        try f.file("Library/Application Support/\(appID)/state.json")
        try f.file("Library/Application Support/Editor/file")
        try f.file("Library/Caches/\(appID)/Cache.db")
        try f.file("Library/Containers/\(appID)/Data/Documents/novel.txt")
        try f.file("Library/WebKit/\(appID)/WebsiteData/x.sqlite")
        try f.file("Library/Preferences/com.example.editor2.plist")
        let data = try await AppDataFinder(policy: f.policy()).data(of: app)
        let byName = Dictionary(uniqueKeysWithValues: data.map { ($0.path.replacingOccurrences(of: f.home + "/Library/", with: ""), $0) })
        #expect(byName.count == 5)
        #expect(byName["Application Support/\(appID)"]?.cleanupItem?.risk == .expert)
        #expect(byName["Caches/\(appID)"]?.cleanupItem?.risk == .low)
        #expect(byName["Application Support/Editor"]?.link == .uncertain && byName["Application Support/Editor"]?.cleanupItem == nil)
        #expect(byName["Containers/\(appID)"]?.denial == .userDocuments)
        #expect(byName["WebKit/\(appID)"]?.denial == .containsProtectedItems)
    }

    @Test func findsOnlyCertainLeftovers() async throws {
        let f = try Fixture()
        let old = ["Preferences/com.gone.app.plist", "Preferences/com.example.helper.plist", "Preferences/com.apple.thing.x.plist",
                   "Preferences/com.known.app.plist", "Preferences/short.name.plist", "Preferences/notes.plist"]
        for name in old { try f.file("Library/" + name, daysOld: 90) }
        // One recent item means that the app may still be in use from somewhere else.
        try f.file("Library/Preferences/com.recent.app.plist", daysOld: 90)
        try f.file("Library/Logs/com.recent.app")
        let finder = AppDataFinder(policy: f.policy())
        let found = try await finder.leftovers(installed: [appID], isInstalled: { $0 == "com.known.app" })
        #expect(found.map(\.bundleID) == ["com.gone.app"])
        #expect(found.first?.items.first?.cleanupItem?.risk == .review)
        #expect(try await finder.leftovers(installed: [], isInstalled: { _ in false }).isEmpty)
    }

    @Test func unreadableAppsFolderStopsTheSearch() async throws {
        let f = try Fixture()
        try f.app("Editor", id: appID)
        let folder = f.base + "/Applications"
        #expect(try await AppCatalog.identifiers(folders: [folder, f.base + "/missing"]) == [appID])
        chmod(folder, 0)
        defer { chmod(folder, 0o700) }
        await #expect(throws: SafetyDenial.permissionDenied) { try await AppCatalog.identifiers(folders: [folder]) }
    }

    @Test func dataOutsideGrantedFoldersIsNotListed() async throws {
        let f = try Fixture()
        let app = try inspect(try f.app("Editor", id: appID))
        try f.file("Library/Preferences/\(appID).plist")
        #expect(try await AppDataFinder(policy: f.policy(roots: [f.base + "/Applications"])).data(of: app).isEmpty)
    }

    @Test func readsBackgroundItems() throws {
        let f = try Fixture()
        let job: [String: Any] = ["Label": "com.example.job", "RunAtLoad": true, "ProgramArguments": ["/nowhere/tool", "--token=secret"]]
        try f.file("Library/LaunchAgents/com.example.job.plist", PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0))
        try f.file("Library/LaunchAgents/broken.plist", Data("nonsense".utf8))
        let items = BackgroundItems.find(in: [(f.home + "/Library/LaunchAgents", .user), (f.home + "/missing", .system)])
        #expect(items.count == 1)
        #expect(items[0].label == "com.example.job" && items[0].program == "/nowhere/tool")
        #expect(items[0].programIsMissing && items[0].startsAutomatically)
        #expect(!String(describing: items[0]).contains("secret"))
    }
}
