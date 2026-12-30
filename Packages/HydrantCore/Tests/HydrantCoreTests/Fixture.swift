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

    func policy(roots: [String]? = nil) -> SafetyPolicy {
        SafetyPolicy(home: home, authorizedRoots: roots ?? [home], systemExceptions: [base])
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
