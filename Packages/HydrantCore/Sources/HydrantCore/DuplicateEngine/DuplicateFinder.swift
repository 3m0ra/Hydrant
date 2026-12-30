import CryptoKit
import Foundation

public struct DuplicateFile: Sendable, Hashable, Identifiable {
    public let path: String
    public let snapshot: FileSnapshot
    /// Files with the same clone id already share storage.
    public let cloneID: UInt64?
    public var id: String { path }
}

public struct DuplicateGroup: Sendable, Identifiable {
    public let files: [DuplicateFile]
    public var id: String { files[0].path }
    public var fileSize: Int64 { files[0].snapshot.logicalSize }

    /// Space that keeping one copy could free. Clones share blocks, so they count once.
    public var recoverableBytes: Int64 {
        var seen = Set<UInt64>()
        let independent = files.filter { file in file.cloneID.map { seen.insert($0).inserted } ?? true }
        return independent.dropFirst().reduce(0) { $0 + $1.snapshot.allocatedSize }
    }
    public var sharesStorage: Bool {
        let ids = files.compactMap(\.cloneID)
        return Set(ids).count < ids.count
    }
}

public struct DuplicateProgress: Sendable {
    public var comparedBytes: Int64
    public var totalBytes: Int64
    public init(comparedBytes: Int64, totalBytes: Int64) {
        self.comparedBytes = comparedBytes
        self.totalBytes = totalBytes
    }
}

/// Finds exact duplicates: size, then edges, then full SHA-256, then byte by byte.
/// Digests live only in memory for the duration of the search.
public enum DuplicateFinder {
    static let edgeSize = 16 * 1024

    public static func find(
        in tree: ScanTree,
        minimumSize: Int64,
        control: ScanControl = ScanControl(),
        progress: @escaping @Sendable (DuplicateProgress) -> Void = { _ in }
    ) async throws -> [DuplicateGroup] {
        try await runBlocking(control: control) {
            try findSynchronously(in: tree, minimumSize: minimumSize, control: control, progress: progress)
        }
    }

    static func findSynchronously(
        in tree: ScanTree, minimumSize: Int64, control: ScanControl, progress: (DuplicateProgress) -> Void
    ) throws -> [DuplicateGroup] {
        let ignored: ScanTree.Flags = [.directory, .symlink, .cloudOnly, .repeatedHardLink, .inaccessible, .insidePackage]
        var bySize: [Int64: [ScanTree.Index]] = [:]
        for (index, node) in tree.nodes.enumerated()
        where node.flags.isDisjoint(with: ignored) && node.logical >= max(1, minimumSize) {
            bySize[node.logical, default: []].append(ScanTree.Index(index))
        }

        // Narrow down with the two ends of each file before reading everything.
        var candidates: [[DuplicateFile]] = []
        for (_, indices) in bySize where indices.count > 1 {
            var byEdges: [SHA256.Digest: [DuplicateFile]] = [:]
            for index in indices {
                try control.checkpoint()
                let path = tree.path(index)
                guard let snapshot = try? FileSnapshot(path: path), snapshot.kind == .file, !snapshot.isDataless,
                      snapshot.inode == tree.nodes[Int(index)].inode,
                      snapshot.logicalSize == tree.nodes[Int(index)].logical,
                      let digest = try readable({ try FileComparator.digest(path, edge: edgeSize, control: control) })
                else { continue }
                byEdges[digest, default: []].append(
                    DuplicateFile(path: path, snapshot: snapshot, cloneID: CloneInspector.cloneID(of: path)))
            }
            candidates.append(contentsOf: byEdges.values.filter { $0.count > 1 })
        }

        let total = candidates.joined().reduce(Int64(0)) { $0 + $1.snapshot.logicalSize }
        var compared: Int64 = 0
        progress(DuplicateProgress(comparedBytes: 0, totalBytes: total))

        var groups: [DuplicateGroup] = []
        for candidate in candidates {
            var byDigest: [SHA256.Digest: [DuplicateFile]] = [:]
            for file in candidate {
                let digest = try readable {
                    try FileComparator.digest(file.path, control: control) { count in
                        compared += Int64(count)
                        progress(DuplicateProgress(comparedBytes: compared, totalBytes: total))
                    }
                }
                // Discard files that changed while they were being read.
                guard let digest, let after = try? FileSnapshot(path: file.path),
                      after.isUnchanged(since: file.snapshot) else { continue }
                byDigest[digest, default: []].append(file)
            }
            for files in byDigest.values where files.count > 1 {
                let ordered = files.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
                let reference = ordered[0]
                var verified = [reference]
                for other in ordered.dropFirst()
                where try readable({ try FileComparator.areIdentical(reference.path, other.path, control: control) }) == true {
                    verified.append(other)
                }
                if verified.count > 1 { groups.append(DuplicateGroup(files: verified)) }
            }
        }
        return groups.sorted { ($0.recoverableBytes, $0.fileSize) > ($1.recoverableBytes, $1.fileSize) }
    }

    /// Unreadable files are skipped; cancellation still propagates.
    private static func readable<T>(_ body: () throws -> T) throws -> T? {
        do { return try body() } catch is POSIXFailure { return nil }
    }

    /// Builds removal items. Refuses a selection that covers every copy of a group.
    public static func cleanupItems(group: DuplicateGroup, removing selection: Set<String>) -> [CleanupItem]? {
        guard let survivor = group.files.first(where: { !selection.contains($0.path) }) else { return nil }
        return group.files.filter { selection.contains($0.path) }.map { file in
            let shared = file.cloneID != nil && group.files.contains { $0 != file && $0.cloneID == file.cloneID }
            return CleanupItem(
                path: file.path, snapshot: file.snapshot, estimatedBytes: shared ? 0 : file.snapshot.allocatedSize,
                risk: .review, reason: "reason.duplicate", consequence: "consequence.duplicate",
                survivor: Survivor(path: survivor.path, snapshot: survivor.snapshot))
        }
    }
}
