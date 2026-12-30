import Darwin
import Foundation
import Testing
@testable import HydrantCore

@Suite struct ScannerTests {
    @Test func totalsMatchFiles() throws {
        let f = try Fixture()
        try f.file("a/one.bin", Data(count: 10_000))
        try f.file("a/b/two.bin", Data(count: 20_000))
        try f.file("three.bin", Data(count: 5))
        let tree = try f.scan()
        #expect(tree.summary.files == 3 && tree.summary.directories == 3)
        #expect(tree.logicalSize(ScanTree.root) == 30_005)
        #expect(tree.allocatedSize(ScanTree.root) == tree.summary.allocatedBytes)
        let a = try #require(tree.children(ScanTree.root).first { tree.name($0) == "a" })
        #expect(tree.logicalSize(a) == 30_000 && tree.path(a) == f.home + "/a")
        let two = try #require(tree.nodes.indices.first { tree.name(Int32($0)) == "two.bin" })
        #expect(tree.path(Int32(two)) == f.home + "/a/b/two.bin")
        #expect(tree.ancestry(Int32(two)).count == 4)
    }

    @Test func hardLinksCountOnce() throws {
        let f = try Fixture()
        let path = try f.file("a.bin", Data(count: 50_000))
        link(path, f.home + "/b.bin")
        #expect(try f.scan().logicalSize(ScanTree.root) == 50_000)
    }

    @Test func symlinksAreNotFollowed() throws {
        let f = try Fixture()
        try f.file("real/a.bin", Data(count: 50_000))
        symlink(f.home + "/real", f.home + "/link")
        symlink(f.home, f.home + "/real/loop")
        let tree = try f.scan()
        #expect(tree.summary.files == 1 && tree.summary.symlinks == 2)
    }

    @Test func sparseFilesReportAllocatedSize() throws {
        let f = try Fixture()
        truncate(try f.file("sparse.img"), 100_000_000)
        let tree = try f.scan()
        #expect(tree.logicalSize(0) == 100_000_000 && tree.allocatedSize(0) < 1_000_000)
    }

    @Test func unreadableFoldersKeepTotalsRight() throws {
        let f = try Fixture()
        try f.file("closed/x")
        try f.file("z/open.bin", Data(count: 4_000))
        try f.file("a/open.bin", Data(count: 4_000))
        chmod(f.home + "/closed", 0)
        defer { chmod(f.home + "/closed", 0o700) }
        let tree = try f.scan()
        #expect(tree.summary.inaccessible == 1 && tree.logicalSize(0) == 8_000)
        #expect(tree.children(0).count == 3)
    }

    @Test func excludedFoldersAreNotEntered() throws {
        let f = try Fixture()
        try f.file("skip/a.bin", Data(count: 4_000))
        try f.file("keep/a.bin", Data(count: 4_000))
        let tree = try f.scan(ScanOptions(excludedPaths: [f.home + "/skip"], gentle: false))
        #expect(tree.summary.files == 1 && tree.summary.skipped == 1 && tree.logicalSize(0) == 4_000)
    }

    @Test func cancelAndPause() async throws {
        let f = try Fixture()
        for i in 0..<600 { try f.file("many/\(i)") }
        let control = ScanControl()
        control.pause()
        let home = f.home
        let task = Task { try await TreeScanner.scan(root: home, control: control) }
        try await Task.sleep(for: .milliseconds(50))
        control.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        let resumed = ScanControl()
        resumed.pause()
        let second = Task { try await TreeScanner.scan(root: home, control: resumed) }
        resumed.resume()
        #expect(try await second.value.summary.files == 600)
    }

    @Test func missingRootThrows() {
        #expect(throws: POSIXFailure.self) {
            try TreeScanner.scanSynchronously(root: "/nonexistent-hydrant", options: ScanOptions(), control: ScanControl(), progress: { _ in })
        }
    }

    @Test func classification() throws {
        let f = try Fixture()
        try f.file("Movies/a.mov", Data(count: 40_000))
        try f.file("Library/Caches/x/a.mov", Data(count: 80_000))
        try f.file("dev/node_modules/p/i.js", Data(count: 4_000))
        let tree = try f.scan()
        let totals = tree.categoryTotals(home: f.home)
        #expect(totals[.video]! >= 40_000 && totals[.video]! < 80_000)
        #expect(totals[.caches]! >= 80_000 && totals[.development] != nil)
    }

    @Test func largeFilesSkipPackages() throws {
        let f = try Fixture()
        try f.file("big.mov", Data(count: 3_000_000))
        try f.file("small.mov", Data(count: 10))
        try f.file("Some.app/Contents/big.bin", Data(count: 3_000_000))
        let tree = try f.scan()
        #expect(tree.largeFiles(.init(minimumBytes: 1_000_000)).map(tree.name) == ["big.mov"])
        #expect(tree.largeFiles(.init(minimumBytes: 1_000_000, kind: .audio)).isEmpty)
        #expect(tree.largeFiles(.init(minimumBytes: 1, modifiedBefore: .distantPast)).isEmpty)
    }
}

@Suite struct DuplicateTests {
    func find(_ f: Fixture) throws -> [DuplicateGroup] {
        try DuplicateFinder.findSynchronously(in: try f.scan(), minimumSize: 1, control: ScanControl(), progress: { _ in })
    }

    @Test func findsOnlyExactCopies() throws {
        let f = try Fixture()
        var data = Data((0..<100_000).map { UInt8(truncatingIfNeeded: $0) })
        try f.file("a.bin", data)
        try f.file("sub/b.bin", data)
        data[50_000] ^= 1 // same size and same ends, different middle
        try f.file("near.bin", data)
        let groups = try find(f)
        #expect(groups.count == 1)
        #expect(Set(groups[0].files.map(\.path)) == [f.home + "/a.bin", f.home + "/sub/b.bin"])
    }

    @Test func ignoresHardLinksSymlinksAndPackages() throws {
        let f = try Fixture()
        let data = Data(repeating: 3, count: 30_000)
        let path = try f.file("a.bin", data)
        link(path, f.home + "/hard.bin")
        symlink(path, f.home + "/soft.bin")
        try f.file("My.photoslibrary/a.bin", data)
        #expect(try find(f).isEmpty)
    }

    @Test func clonesPromiseNoSpace() throws {
        let f = try Fixture()
        let path = try f.file("a.bin", Data(repeating: 3, count: 300_000))
        try #require(clonefile(path, f.home + "/clone.bin", 0) == 0)
        let group = try #require(try find(f).first)
        #expect(group.sharesStorage && group.recoverableBytes == 0)
    }

    @Test func alwaysKeepsOneCopy() throws {
        let f = try Fixture()
        let data = Data(repeating: 3, count: 30_000)
        let a = try f.file("a.bin", data), b = try f.file("b.bin", data)
        let group = try #require(try find(f).first)
        #expect(DuplicateFinder.cleanupItems(group: group, removing: [a, b]) == nil)
        let item = try #require(DuplicateFinder.cleanupItems(group: group, removing: [b])?.first)
        #expect(denial { try f.safety().verify(item, control: ScanControl()) } == nil)
        // The kept copy changes after the search: removal must stop.
        try Data(repeating: 4, count: 30_000).write(to: URL(fileURLWithPath: a))
        #expect(denial { try f.safety().verify(item, control: ScanControl()) } == .survivorDiffers)
        unlink(a)
        #expect(denial { try f.safety().verify(item, control: ScanControl()) } == .survivorMissing)
    }
}

@Suite struct CatalogTests {
    @Test func findsRegenerableItemsAndRespectsAge() async throws {
        let f = try Fixture()
        try f.file("Library/Caches/com.example.app/x", Data(count: 9_000))
        try f.file("Library/Caches/com.apple.thing/x", Data(count: 9_000))
        try f.file("Library/Caches/Google/Chrome/Default/Cache/x", Data(count: 9_000))
        try f.file("Library/Caches/Google/Chrome/Default/Other/x", Data(count: 9_000))
        try f.file("Downloads/old.dmg", daysOld: 60)
        try f.file("Downloads/new.dmg")
        try f.file("Library/Developer/Xcode/DerivedData/App-x/a.o", Data(count: 9_000))
        try f.file(".ollama/models/blob", Data(count: 9_000))
        let findings = try await CleanupScanner(policy: f.policy()).scan()
        #expect(Set(findings.map { String($0.path.dropFirst(f.home.count + 1)) }) == [
            "Library/Caches/com.example.app", "Library/Caches/Google/Chrome/Default/Cache", "Downloads/old.dmg",
            "Library/Developer/Xcode/DerivedData/App-x", ".ollama/models",
        ])
        #expect(findings.first { $0.ruleID == "ollama" }?.cleanupItem == nil)
        #expect(findings.first { $0.ruleID == "appCache" }?.ownerBundleID == "com.example.app")
    }

    @Test func staysInsideGrantedFolders() async throws {
        let f = try Fixture()
        try f.file("Library/Caches/com.example.app/x")
        try f.file("Downloads/old.dmg", daysOld: 60)
        let findings = try await CleanupScanner(policy: f.policy(roots: [f.home + "/Downloads"])).scan()
        #expect(findings.map(\.name) == ["old.dmg"])
        #expect(try await CleanupScanner(policy: f.policy()).scan(excluding: [f.home + "/Downloads"]).map(\.name) == ["com.example.app"])
    }
}

@Suite struct HistoryTests {
    @Test func persistsAndErases() async throws {
        let f = try Fixture()
        let file = URL(fileURLWithPath: f.base + "/history.json")
        let path = try f.file("Downloads/a.dmg")
        let report = await CleanupEngine(safety: f.safety()).run(CleanupPlan(items: [try f.item(path)]), dryRun: false)
        let store = HistoryStore(file: file, isPrivate: false)
        try await store.add(HistoryEntry(report: report, keepPaths: true))
        #expect(await HistoryStore(file: file, isPrivate: false).entries().first?.records.count == 1)
        try await store.setPrivate(true)
        #expect(!f.exists(file.path))
        try await store.add(HistoryEntry(report: report, keepPaths: false))
        #expect(!f.exists(file.path))
        #expect(await store.entries().count == 2)
        try await store.clear()
        #expect(await store.entries().isEmpty)
    }
}
