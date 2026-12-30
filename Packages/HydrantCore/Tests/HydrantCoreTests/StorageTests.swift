import Foundation
import Testing
@testable import HydrantCore

@Suite struct ProjectArtifactTests {
    @Test func findsOnlyProvenArtifactsOfIdleProjects() async throws {
        let f = try Fixture()
        func project(_ name: String, _ marker: String, _ artifact: String, sourceAge: Double = 90) throws {
            try f.file("dev/\(name)/\(marker)", daysOld: 90)
            try f.file("dev/\(name)/src/deep/main", daysOld: sourceAge)
            try f.file("dev/\(name)/\(artifact)", Data(repeating: 1, count: 9000), daysOld: 90)
            try f.age("dev/\(name)/" + artifact.split(separator: "/")[0], days: 90)
        }
        try project("idle", "package-lock.json", "node_modules/a/node_modules/b/index.js")
        try project("active", "yarn.lock", "node_modules/a/index.js", sourceAge: 1)
        try project("unproven", "readme.txt", "node_modules/a/index.js")
        try project("swift", "Package.swift", ".build/debug/x")
        try project("folder", "Cargo.toml", "target/mine.txt")
        try project("rust", "Cargo.toml", "target/CACHEDIR.TAG")
        try project("python", "requirements.txt", "venv/pyvenv.cfg")
        let found = try await ProjectArtifacts.find(in: try f.scan(), policy: f.policy())
        #expect(Set(found.map { $0.path.replacingOccurrences(of: f.home + "/dev/", with: "") })
            == ["idle/node_modules", "swift/.build", "rust/target", "python/venv"])
        #expect(found.allSatisfy { $0.risk == .review && $0.cleanupItem != nil })
    }
}

@Suite struct StorageTests {
    @Test func sunburstSharesAddUp() throws {
        let f = try Fixture()
        try f.file("a/one", Data(repeating: 1, count: 400_000))
        try f.file("a/two", Data(repeating: 1, count: 200_000))
        try f.file("b", Data(repeating: 1, count: 200_000))
        let tree = try f.scan()
        let arcs = Sunburst.layout(tree, folder: ScanTree.root)
        #expect(arcs.filter { $0.ring == 0 }.map { tree.name($0.index) } == ["a", "b"])
        #expect(abs(arcs.filter { $0.ring == 0 }.reduce(0) { $0 + $1.end - $1.start } - 1) < 0.01)
        let a = try #require(arcs.first { tree.name($0.index) == "a" })
        #expect(arcs.filter { $0.ring == 1 }.allSatisfy { $0.start >= a.start && $0.end <= a.end + 1e-9 })
        #expect(Sunburst.fraction(x: 0, y: -1) == 0 && Sunburst.fraction(x: 1, y: 0) == 0.25 && Sunburst.fraction(x: -1, y: 0) == 0.75)
    }

    @Test func filtersInsideOneFolder() throws {
        let f = try Fixture()
        try f.file("a/deep/film.mov", Data(repeating: 1, count: 50_000))
        try f.file("b/film.mov", Data(repeating: 1, count: 50_000))
        let tree = try f.scan()
        let folder = try #require(tree.children(ScanTree.root).first { tree.name($0) == "a" })
        let filter = LargeFileFilter(minimumBytes: 1, kind: .video)
        #expect(tree.largeFiles(filter).count == 2)
        #expect(tree.largeFiles(filter, in: folder).map(tree.path) == [f.home + "/a/deep/film.mov"])
    }

    @Test func volumesOfOneContainerCountOnce() {
        #expect(VolumeInfo.container(ofDevice: "/dev/disk3s1s1") == VolumeInfo.container(ofDevice: "/dev/disk3s5"))
        #expect(VolumeInfo.container(ofDevice: "/dev/disk3s1") != VolumeInfo.container(ofDevice: "/dev/disk31s1"))
        #expect(VolumeInfo.container(ofDevice: "//server/share") == "//server/share")
        func volume(_ path: String, _ container: String) -> VolumeInfo {
            VolumeInfo(path: path, name: path, total: 10, available: 4, availableForImportantUsage: 5, format: "apfs", container: container, isInternal: true)
        }
        #expect(VolumeInfo.distinct([volume("/", "a"), volume("/data", "a"), volume("/usb", "b")]).map(\.path) == ["/", "/usb"])
    }

    @Test func listsCloudFoldersAndBackups() async throws {
        let f = try Fixture()
        #expect(try await StorageLocations.backups(policy: f.policy()) == .none)
        #expect(try await StorageLocations.backups(policy: f.policy(roots: [f.home + "/Downloads"])) == .unreadable)
        try f.file("Library/CloudStorage/OneDrive-Someone/a.txt")
        try f.file("Library/Application Support/MobileSync/Backup/0000/Manifest.plist")
        let cloud = try await StorageLocations.cloudFolders(policy: f.policy())
        #expect(cloud.map(\.name) == ["OneDrive"] && cloud[0].localFiles == 1 && cloud[0].onlineFiles == 0)
        guard case .found(let backups) = try await StorageLocations.backups(policy: f.policy()) else { Issue.record("no backup"); return }
        #expect(backups.count == 1 && backups[0].bytes > 0)
        chmod(f.home + "/" + StorageLocations.backupFolder, 0)
        defer { chmod(f.home + "/" + StorageLocations.backupFolder, 0o700) }
        #expect(try await StorageLocations.backups(policy: f.policy()) == .unreadable)
    }
}
