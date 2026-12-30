import Foundation

/// A folder kept in sync by a cloud service. For information only.
public struct CloudFolder: Identifiable, Sendable, Hashable {
    public var id: String { path }
    public let path: String
    public let name: String
    /// Takes up space on this Mac.
    public let localBytes: Int64
    /// Size of files whose content is only online.
    public let onlineBytes: Int64
    public let localFiles: Int
    public let onlineFiles: Int
    public let isReadable: Bool
}

/// A backup of an iPhone or iPad made on this Mac. Its content is never read.
public struct DeviceBackup: Identifiable, Sendable, Hashable {
    public var id: String { path }
    public let path: String
    public let modified: Date
    public let bytes: Int64
}

public enum StorageLocations {
    public enum Backups: Sendable, Hashable { case none, unreadable, found([DeviceBackup]) }

    static let backupFolder = "Library/Application Support/MobileSync/Backup"

    public static func backups(policy: SafetyPolicy, control: ScanControl = ScanControl()) async throws -> Backups {
        try await runBlocking(control: control) {
            let folder = policy.home + "/" + backupFolder
            guard isReachable(folder, policy) else { return .unreadable }
            let names: [String]
            do { names = try list(folder) } catch { return (error as? POSIXFailure)?.code == ENOENT ? .none : .unreadable }
            let found = try names.sorted().compactMap { name -> DeviceBackup? in
                let path = folder + "/" + name
                guard !name.hasPrefix("."), let snapshot = try? FileSnapshot(path: path), snapshot.kind == .directory,
                      let tree = try measure(path, control) else { return nil }
                return DeviceBackup(path: path, modified: snapshot.modificationDate, bytes: tree.summary.allocatedBytes)
            }
            return found.isEmpty ? .none : .found(found)
        }
    }

    /// Reads names and sizes only, so nothing gets downloaded.
    public static func cloudFolders(policy: SafetyPolicy, control: ScanControl = ScanControl()) async throws -> [CloudFolder] {
        try await runBlocking(control: control) {
            let home = policy.home
            var places = [(home + "/Library/Mobile Documents", "iCloud Drive")]
            places += ((try? list(home + "/Library/CloudStorage")) ?? []).filter { !$0.hasPrefix(".") }.sorted()
                // Folders are called `Provider-account`: the account stays out of the interface.
                .map { (home + "/Library/CloudStorage/" + $0, readable($0.split(separator: "-").first.map(String.init) ?? $0)) }
            // Used by these services before macOS had a common place for them.
            places += ["Dropbox", "Google Drive", "OneDrive"].map { (home + "/" + $0, $0) }
            var folders: [CloudFolder] = []
            for (path, name) in places {
                try control.checkpoint()
                guard isReachable(path, policy), let snapshot = try? FileSnapshot(path: path), snapshot.kind == .directory else { continue }
                guard let tree = try measure(path, control) else {
                    folders.append(CloudFolder(path: path, name: name, localBytes: 0, onlineBytes: 0, localFiles: 0, onlineFiles: 0, isReadable: false))
                    continue
                }
                var online: (files: Int, bytes: Int64) = (0, 0)
                for node in tree.nodes where node.flags.contains(.cloudOnly) && !node.flags.contains(.directory) {
                    online.files += 1
                    online.bytes += node.logical
                }
                folders.append(CloudFolder(
                    path: path, name: name, localBytes: tree.summary.allocatedBytes, onlineBytes: online.bytes,
                    localFiles: tree.summary.files - online.files, onlineFiles: online.files, isReadable: true))
            }
            return folders
        }
    }

    private static func readable(_ provider: String) -> String {
        ["GoogleDrive": "Google Drive", "iCloudDrive": "iCloud Drive"][provider] ?? provider
    }

    private static func isReachable(_ path: String, _ policy: SafetyPolicy) -> Bool {
        policy.authorizedRoots.contains { path == $0 || path.hasPrefix($0 == "/" ? "/" : $0 + "/") }
    }

    private static func list(_ folder: String) throws -> [String] {
        guard let stream = opendir(folder) else { throw POSIXFailure(errno) }
        closedir(stream)
        return try FileManager.default.contentsOfDirectory(atPath: folder)
    }

    private static func measure(_ path: String, _ control: ScanControl) throws -> ScanTree? {
        do { return try TreeScanner.scanSynchronously(root: path, options: ScanOptions(), control: control, progress: { _ in }) }
        catch is POSIXFailure { return nil }
    }
}
