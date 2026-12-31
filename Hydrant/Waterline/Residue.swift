import Foundation
import HydrantCore

/// What the engine found, grouped the way a person would call it.
enum ResidueKind: Int, CaseIterable, Sendable {
    case cache, logs, duplicates, installers, leftovers, developer, aiModels, media

    init(finding: Finding) {
        switch finding.section {
        case .developer: self = .developer
        case .ai: self = .aiModels
        case .media: self = .media
        case .system:
            switch finding.ruleID {
            case "logs", "crashReports": self = .logs
            case "installers", "oldArchives", "partialDownloads": self = .installers
            default: self = .cache
            }
        }
    }
}

struct ResidueGroup: Identifiable, Equatable, Sendable {
    struct ID: Hashable, Sendable {
        let kind: ResidueKind
        /// The engine cannot say that these are useless: only the user can.
        let needsDecision: Bool
    }
    let id: ID
    var bytes: Int64
    var count: Int
}

/// Everything removable in one scanned scope, with each byte counted once.
struct ResidueSummary: Equatable, Sendable {
    private(set) var groups: [ResidueGroup] = []
    private(set) var scannedBytes: Int64 = 0

    /// Items the engine calls low risk, plus the copies beyond the first of identical files.
    var recognizedBytes: Int64 { total(needsDecision: false) }
    /// Items to look at one by one. They never affect the clarity.
    var undecidedBytes: Int64 { total(needsDecision: true) }
    var clarity: WaterClarity { WaterClarity(reclaimable: recognizedBytes, scanned: scannedBytes) }
    var share: Double? { WaterClarity.share(reclaimable: recognizedBytes, scanned: scannedBytes) }

    private func total(needsDecision: Bool) -> Int64 {
        groups.filter { $0.id.needsDecision == needsDecision }.reduce(0) { $0 + $1.bytes }
    }

    init(groups: [ResidueGroup] = [], scannedBytes: Int64 = 0) {
        self.groups = groups.filter { $0.bytes > 0 }.sorted { ($0.bytes, $1.id.kind.rawValue) > ($1.bytes, $0.id.kind.rawValue) }
        self.scannedBytes = max(0, scannedBytes)
    }

    /// Protected and informative items never get here: the engine gives them no cleanup item.
    init(findings: [Finding], leftovers: [Leftover] = [], duplicates: [DuplicateGroup] = [], scannedBytes: Int64) {
        struct Entry { let key: String; let id: ResidueGroup.ID; let bytes: Int64 }
        var entries: [Entry] = []
        for finding in findings {
            guard let item = finding.cleanupItem else { continue }
            entries.append(Entry(key: Self.key(finding.path), id: .init(kind: .init(finding: finding), needsDecision: item.risk != .low), bytes: item.estimatedBytes))
        }
        for item in leftovers.flatMap(\.items).compactMap(\.cleanupItem) {
            entries.append(Entry(key: Self.key(item.path), id: .init(kind: .leftovers, needsDecision: item.risk != .low), bytes: item.estimatedBytes))
        }
        // A folder comes right before its contents; on a tie the more cautious entry wins.
        entries.sort { $0.key == $1.key ? $0.id.needsDecision && !$1.id.needsDecision : $0.key < $1.key }

        var totals: [ResidueGroup.ID: ResidueGroup] = [:]
        func add(_ id: ResidueGroup.ID, _ bytes: Int64, _ count: Int) {
            var group = totals[id] ?? ResidueGroup(id: id, bytes: 0, count: 0)
            group.bytes += bytes
            group.count += count
            totals[id] = group
        }
        var claimed = Set<String>()
        var last: String?
        for entry in entries {
            if let last, entry.key.hasPrefix(last) { continue }
            last = entry.key
            claimed.insert(entry.key)
            add(entry.id, entry.bytes, 1)
        }

        for group in duplicates {
            // Copies inside something already counted are left out, and one copy always stays.
            var clones = Set<UInt64>()
            let independent = group.files.filter { file in
                !Self.isInside(claimed, file.path) && (file.cloneID.map { clones.insert($0).inserted } ?? true)
            }
            let extra = independent.dropFirst()
            if !extra.isEmpty { add(.init(kind: .duplicates, needsDecision: false), extra.reduce(0) { $0 + $1.snapshot.allocatedSize }, extra.count) }
        }
        self.init(groups: Array(totals.values), scannedBytes: scannedBytes)
    }

    /// Compared the way a case-insensitive volume does. The final slash keeps `Cache` and `Cache2` apart.
    private static func key(_ path: String) -> String { path.precomposedStringWithCanonicalMapping.lowercased() + "/" }

    private static func isInside(_ claimed: Set<String>, _ path: String) -> Bool {
        guard !claimed.isEmpty else { return false }
        var prefix = ""
        for part in key(path).split(separator: "/", omittingEmptySubsequences: false).dropLast() {
            prefix += part + "/"
            if claimed.contains(prefix) { return true }
        }
        return false
    }
}

/// A folder that was scanned, and the disk it lives on.
struct ScannedRoot: Sendable {
    let path: String
    let container: String
    let bytes: Int64
}

extension ResidueSummary {
    /// One summary per disk, so that a full external drive does not colour the internal one.
    static func byContainer(findings: [Finding], leftovers: [Leftover], duplicates: [DuplicateGroup], roots: [ScannedRoot]) -> [String: ResidueSummary] {
        var result: [String: ResidueSummary] = [:]
        for (container, roots) in Dictionary(grouping: roots, by: \.container) {
            let covers = { (path: String) in roots.contains { path == $0.path || path.hasPrefix($0.path == "/" ? "/" : $0.path + "/") } }
            result[container] = ResidueSummary(
                findings: findings.filter { covers($0.path) },
                leftovers: leftovers.filter { $0.items.contains { covers($0.path) } },
                duplicates: duplicates.filter { $0.files.contains { covers($0.path) } },
                scannedBytes: roots.reduce(0) { $0 + $1.bytes })
        }
        return result
    }
}
