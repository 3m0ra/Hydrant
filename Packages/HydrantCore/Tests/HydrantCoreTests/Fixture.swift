import Darwin
import Foundation
@testable import HydrantCore

/// A disposable fake home in the temporary folder. Tests never touch real user files
/// or the real Trash.
final class Fixture: Sendable {
    let base: String
    var home: String { base + "/home" }
    var trash: String { base + "/trash" }

    init() throws {
        let raw = NSTemporaryDirectory() + "hydrant-tests-" + UUID().uuidString
        try FileManager.default.createDirectory(atPath: raw + "/home", withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: raw + "/trash", withIntermediateDirectories: true)
        base = try PathTools.canonical(raw)
    }

    deinit { try? FileManager.default.removeItem(atPath: base) }

    @discardableResult
    func file(_ relative: String, _ data: Data = Data("x".utf8), daysOld: Double = 0) throws -> String {
        let path = home + "/" + relative
        try folder((relative as NSString).deletingLastPathComponent)
        try data.write(to: URL(fileURLWithPath: path))
        if daysOld > 0 {
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSinceNow: -daysOld * 86_400)], ofItemAtPath: path)
        }
        return path
    }

    @discardableResult
    func folder(_ relative: String) throws -> String {
        let path = relative.isEmpty ? home : home + "/" + relative
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    /// A minimal app bundle. `folder` is relative to the fixture, next to the fake home.
    @discardableResult
    func app(_ name: String, id: String, in folder: String = "Applications", extra: [String] = []) throws -> String {
        let path = base + "/" + folder + "/" + name + ".app"
        try FileManager.default.createDirectory(atPath: path + "/Contents/MacOS", withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleExecutable": name, "CFBundleShortVersionString": "1.2"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: URL(fileURLWithPath: path + "/Contents/Info.plist"))
        // Header of a universal binary: arm64 and x86_64.
        var header = Data([0xCA, 0xFE, 0xBA, 0xBE, 0, 0, 0, 2, 1, 0, 0, 0x0C] + [UInt8](repeating: 0, count: 16) + [1, 0, 0, 7])
        header.append(Data(repeating: 0, count: 5000))
        try header.write(to: URL(fileURLWithPath: path + "/Contents/MacOS/" + name))
        for item in extra {
            let target = path + "/" + item
            try FileManager.default.createDirectory(atPath: (target as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: URL(fileURLWithPath: target))
        }
        return path
    }

    func age(_ relative: String, days: Double) throws {
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -days * 86_400)],
                                              ofItemAtPath: home + "/" + relative)
    }

    func policy(roots: [String]? = nil) -> SafetyPolicy {
        SafetyPolicy(home: home, authorizedRoots: roots ?? [home, base + "/Applications"], systemExceptions: [base],
                     applicationFolders: [base + "/Applications", home + "/Applications"])
    }

    func safety(running: Set<String> = [], trash: (any TrashMoving)? = nil) -> SafetyEngine {
        SafetyEngine(policy: policy(), runningApplications: FakeRunning(ids: running),
                     trash: trash ?? FakeTrash(folder: self.trash))
    }

    func item(_ path: String, owner: String? = nil, survivor: Survivor? = nil) throws -> CleanupItem {
        let snapshot = try FileSnapshot(path: path)
        return CleanupItem(path: path, snapshot: snapshot, estimatedBytes: snapshot.allocatedSize, risk: .low,
                           reason: "", consequence: "", ownerBundleID: owner, survivor: survivor)
    }

    func scan(_ options: ScanOptions = ScanOptions(gentle: false)) throws -> ScanTree {
        try TreeScanner.scanSynchronously(root: home, options: options, control: ScanControl(), progress: { _ in })
    }

    func exists(_ path: String) -> Bool { (try? FileSnapshot(path: path)) != nil }
}

struct FakeRunning: RunningApplicationsProviding {
    let ids: Set<String>
    func isRunning(bundleIdentifier: String) -> Bool { ids.contains(bundleIdentifier) }
}

struct FakeTrash: TrashMoving {
    let folder: String
    func moveToTrash(_ url: URL) throws -> URL {
        let destination = URL(fileURLWithPath: folder).appending(path: UUID().uuidString)
        guard rename(url.path, destination.path) == 0 else { throw POSIXFailure(errno) }
        return destination
    }
}

/// Swaps the item just before the move, as a hostile process might.
struct RacingTrash: TrashMoving {
    let folder: String
    func moveToTrash(_ url: URL) throws -> URL {
        rename(url.path, url.path + ".original")
        try Data("other".utf8).write(to: url)
        return try FakeTrash(folder: folder).moveToTrash(url)
    }
}

func denial(_ body: () throws -> Void) -> SafetyDenial? {
    do { try body(); return nil } catch { return error as? SafetyDenial }
}
