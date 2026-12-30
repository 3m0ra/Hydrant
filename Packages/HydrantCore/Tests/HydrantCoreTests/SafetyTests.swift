import Darwin
import Foundation
import Testing
@testable import HydrantCore

@Suite struct SafetyPolicyTests {
    let policy = SafetyPolicy(home: "/Users/test", authorizedRoots: ["/Users/test", "/Volumes/Disk"])

    @Test(arguments: [
        ("/System/Library/x", SafetyDenial.systemLocation), ("/bin/ls", .systemLocation), ("/usr/bin/x", .systemLocation),
        ("/private/var/db/x", .systemLocation), ("/Library/Caches/x", .systemLocation), ("/SYSTEM/x", .systemLocation),
        ("/Applications/Foo.app", .systemLocation), ("/", .malformedPath), ("relative", .malformedPath),
        ("/Users/test/../other/x", .malformedPath), ("/Users/test//x", .malformedPath), ("/Users/test/a\0b", .malformedPath),
        ("/Users/other/file", .outsideAuthorizedFolders), ("/Users/test", .outsideAuthorizedFolders),
        ("/Users/test2/file", .outsideAuthorizedFolders), ("/Volumes/Disk", .outsideAuthorizedFolders),
        ("/Users/test/Documents", .standardFolder), ("/Users/test/library", .standardFolder),
        ("/Users/test/Library/Keychains/login.keychain-db", .credentials), ("/Users/test/.ssh/id_rsa", .credentials),
        ("/Users/test/Documents/cert.p12", .credentials), ("/Users/test/dev/.env", .credentials),
        ("/Users/test/dev/.env.local", .credentials), ("/Users/test/.zshrc", .hiddenConfiguration),
        ("/Users/test/.cache", .hiddenConfiguration), ("/Users/test/.cache/huggingface/token", .hiddenConfiguration),
        ("/Users/test/Library/Mail/V10", .protectedLibrary), ("/Users/test/Library/Preferences/x.plist", .protectedLibrary),
        ("/Users/test/Library/Application Support/App", .protectedLibrary), ("/Users/test/Library/Caches", .protectedLibrary),
        ("/Users/test/Library/Caches/com.apple.Safari", .protectedLibrary), ("/Users/test/Library/Caches/CloudKit/x", .protectedLibrary),
        ("/Users/test/Library/Mobile Documents/x", .protectedLibrary), ("/Users/test/Library/CloudStorage/x", .protectedLibrary),
        ("/Users/test/Library/Developer", .protectedLibrary), ("/Users/test/Library/Developer/Xcode/DerivedData", .protectedLibrary),
        ("/Users/test/Pictures/My.photoslibrary", .personalLibrary),
        ("/Users/test/Pictures/My.photoslibrary/originals/a.jpg", .personalLibrary),
        ("/Users/test/dev/app/.git", .sourceControl), ("/Users/test/dev/app/.git/objects/x", .sourceControl),
        ("/Users/test/Documents/data.sqlite", .database), ("/Volumes/Disk/Backups.backupdb/x", .personalLibrary),
    ])
    func refuses(path: String, expected: SafetyDenial) { #expect(policy.denial(for: path) == expected) }

    @Test(arguments: [
        "/Users/test/Downloads/old.dmg", "/Users/test/Movies/film.mov", "/Users/test/Library/Caches/com.example.app",
        "/Users/test/Library/Caches/Google/Chrome/Default/Cache", "/Users/test/.npm/_cacache",
        "/Users/test/Library/Developer/Xcode/DerivedData/App-abc", "/Volumes/Disk/video.mov",
        "/Users/test/.cache/huggingface/hub/models--a--b",
    ])
    func accepts(path: String) { #expect(policy.denial(for: path) == nil) }

    @Test func noRootsMeansNothingIsAllowed() {
        #expect(SafetyPolicy(home: "/Users/test", authorizedRoots: []).denial(for: "/Users/test/Downloads/a") != nil)
    }

    @Test func everyRuleOffersOnlyAllowedLocations() {
        for rule in CleanupRule.all where !rule.analysisOnly {
            var path = "/Users/test/" + rule.location.replacingOccurrences(of: "*", with: "x")
            switch rule.target {
            case .folder: break
            case .children: path += "/item"
            case .files(let extensions): path += "/item." + extensions.sorted()[0]
            }
            #expect(policy.denial(for: path) == nil, "\(rule.id): \(path)")
        }
    }
}

@Suite struct SafetyEngineTests {
    @Test func movesAndRestores() throws {
        let f = try Fixture()
        let path = try f.file("Downloads/old.dmg", Data(repeating: 7, count: 9000))
        let record = try f.safety().moveToTrash(try f.item(path), control: ScanControl())
        #expect(!f.exists(path))
        try f.safety().restore(record)
        #expect(try Data(contentsOf: URL(fileURLWithPath: path)).count == 9000)
    }

    @Test func restoreNeverOverwrites() throws {
        let f = try Fixture()
        let path = try f.file("Downloads/a.zip")
        let record = try f.safety().moveToTrash(try f.item(path), control: ScanControl())
        try f.file("Downloads/a.zip", Data("new".utf8))
        #expect(denial { try f.safety().restore(record) } == .destinationOccupied)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "new")
    }

    @Test func refusesFileChangedOrReplaced() throws {
        let f = try Fixture()
        let path = try f.file("Downloads/a.zip")
        let item = try f.item(path)
        try Data("longer content".utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
        #expect(denial { try f.safety().verify(item, control: ScanControl()) } == .changedSinceScan)
        unlink(path)
        #expect(denial { try f.safety().verify(item, control: ScanControl()) } == .notFound)
    }

    @Test func refusesSymlinkInParentAndAsTarget() throws {
        let f = try Fixture()
        let real = try f.file("Documents/real/a.bin")
        symlink(f.home + "/Documents/real", f.home + "/Downloads-link")
        let through = f.home + "/Downloads-link/a.bin"
        #expect(denial { try f.safety().verify(try f.item(through), control: ScanControl()) } == .symbolicLinkInPath)
        symlink(real, f.home + "/Documents/link")
        #expect(denial { try f.safety().verify(try f.item(f.home + "/Documents/link"), control: ScanControl()) } == .unsupportedType)
        #expect(f.exists(real))
    }

    @Test func parentSwappedForSymlinkAfterScan() throws {
        let f = try Fixture()
        let path = try f.file("Movies/clips/a.mov")
        let precious = try f.file("Documents/precious/a.mov")
        let item = try f.item(path)
        rename(f.home + "/Movies/clips", f.home + "/Movies/moved")
        symlink(f.home + "/Documents/precious", f.home + "/Movies/clips")
        #expect(denial { _ = try f.safety().moveToTrash(item, control: ScanControl()) } == .symbolicLinkInPath)
        #expect(f.exists(precious))
    }

    @Test func undoesMoveWhenItemIsSwappedMidway() throws {
        let f = try Fixture()
        let path = try f.file("Downloads/a.zip")
        let engine = f.safety(trash: RacingTrash(folder: f.trash))
        #expect(denial { _ = try engine.moveToTrash(try f.item(path), control: ScanControl()) } == .trashMismatch)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "other")
    }

    @Test func refusesFolderHoldingProtectedItems() throws {
        let f = try Fixture()
        for (index, name) in ["repo/.git/HEAD", "keys/id_rsa", "data/app.sqlite", "conf/.env"].enumerated() {
            try f.file("Documents/case\(index)/" + name)
            let item = try f.item(f.home + "/Documents/case\(index)")
            #expect(denial { try f.safety().verify(item, control: ScanControl()) } == .containsProtectedItems)
        }
        // Caches legitimately contain databases and checkouts, but never credentials.
        try f.file("Library/Caches/com.example.a/Cache.db")
        #expect(denial { try f.safety().verify(try f.item(f.home + "/Library/Caches/com.example.a"), control: ScanControl()) } == nil)
        try f.file("Library/Caches/com.example.b/Cookies")
        #expect(denial { try f.safety().verify(try f.item(f.home + "/Library/Caches/com.example.b"), control: ScanControl()) } == .containsProtectedItems)
    }

    @Test func refusesUnreadableFolderAndLockedFile() throws {
        let f = try Fixture()
        try f.file("Documents/x/closed/secret")
        chmod(f.home + "/Documents/x/closed", 0)
        defer { chmod(f.home + "/Documents/x/closed", 0o700) }
        #expect(denial { try f.safety().verify(try f.item(f.home + "/Documents/x"), control: ScanControl()) } == .containsProtectedItems)
        let locked = try f.file("Documents/locked.mov")
        chflags(locked, UInt32(UF_IMMUTABLE))
        defer { chflags(locked, 0) }
        #expect(denial { try f.safety().verify(try f.item(locked), control: ScanControl()) } == .locked)
    }

    @Test func refusesCacheOfRunningApp() throws {
        let f = try Fixture()
        let path = try f.folder("Library/Caches/com.example.app")
        let item = try f.item(path, owner: "com.example.app")
        #expect(denial { try f.safety(running: ["com.example.app"]).verify(item, control: ScanControl()) } == .applicationRunning)
        #expect(denial { try f.safety().verify(item, control: ScanControl()) } == nil)
    }

    @Test func handlesUnusualNames() throws {
        let f = try Fixture()
        for name in ["-rf", "a;rm *", "due\nrighe.zip", "caffè ☕️.dmg", "$(x)`y`"] {
            let path = try f.file("Downloads/" + name)
            _ = try f.safety().moveToTrash(try f.item(path), control: ScanControl())
            #expect(!f.exists(path))
        }
    }
}

@Suite struct CleanupEngineTests {
    @Test func dryRunChangesNothing() async throws {
        let f = try Fixture()
        let path = try f.file("Downloads/a.dmg")
        let report = await CleanupEngine(safety: f.safety()).run(CleanupPlan(items: [try f.item(path)]), dryRun: true)
        #expect(report.moved.count == 1 && report.isDryRun && f.exists(path))
    }

    @Test func reportsPartialFailure() async throws {
        let f = try Fixture()
        let good = try f.item(try f.file("Downloads/good.dmg"))
        let bad = try f.item(try f.file("Documents/bad.sqlite"))
        let report = await CleanupEngine(safety: f.safety()).run(CleanupPlan(items: [good, bad]), dryRun: false)
        #expect(report.moved.map(\.originalPath) == [good.path])
        #expect(report.failures.map(\.reason) == [.database])
        #expect(f.exists(bad.path))
    }

    @Test func cancelledRunMovesNothing() async throws {
        let f = try Fixture()
        let path = try f.file("Downloads/a.dmg")
        let control = ScanControl()
        control.cancel()
        let report = await CleanupEngine(safety: f.safety()).run(CleanupPlan(items: [try f.item(path)]), dryRun: false, control: control)
        #expect(report.wasCancelled && report.moved.isEmpty && f.exists(path))
    }

    @Test func planDropsNestedItemsAndDoomedSurvivors() throws {
        let f = try Fixture()
        let inner = try f.item(try f.file("Movies/set/a.mov"))
        let outer = try f.item(f.home + "/Movies/set")
        let sibling = try f.item(try f.file("Movies/set-b.mov"))
        #expect(Set(CleanupPlan(items: [inner, outer, sibling, outer]).items.map(\.path)) == [outer.path, sibling.path])
        let copy = try f.file("Movies/copy.mov")
        let duplicate = try f.item(copy, survivor: Survivor(path: inner.path, snapshot: inner.snapshot))
        #expect(CleanupPlan(items: [outer, duplicate]).items.map(\.path) == [outer.path])
    }
}
