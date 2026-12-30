import Foundation

/// The copy that must stay when a duplicate is removed.
public struct Survivor: Sendable, Hashable {
    public let path: String
    public let snapshot: FileSnapshot
    public init(path: String, snapshot: FileSnapshot) { self.path = path; self.snapshot = snapshot }
}

public struct CleanupItem: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let path: String
    public let snapshot: FileSnapshot
    /// Upper bound of what emptying the Trash would free.
    public let estimatedBytes: Int64
    public let risk: RiskLevel
    /// Localisation keys, resolved by the interface.
    public let reason: String
    public let consequence: String
    public let ownerBundleID: String?
    public let survivor: Survivor?
    public let purpose: CleanupPurpose

    public init(path: String, snapshot: FileSnapshot, estimatedBytes: Int64, risk: RiskLevel,
                reason: String, consequence: String, ownerBundleID: String? = nil, survivor: Survivor? = nil,
                purpose: CleanupPurpose = .general) {
        id = UUID()
        self.path = path
        self.snapshot = snapshot
        self.estimatedBytes = estimatedBytes
        self.risk = risk
        self.reason = reason
        self.consequence = consequence
        self.ownerBundleID = ownerBundleID
        self.survivor = survivor
        self.purpose = purpose
    }

    public var url: URL { URL(fileURLWithPath: path, isDirectory: snapshot.kind == .directory) }
    public var name: String { (path as NSString).lastPathComponent }
}

public struct CleanupPlan: Identifiable, Sendable {
    public let id = UUID()
    public let createdAt = Date()
    public let items: [CleanupItem]

    /// Drops items nested in other items, so nothing is counted or moved twice, and
    /// duplicates whose surviving copy would be removed by this same plan.
    public init(items: [CleanupItem]) {
        var kept: [CleanupItem] = []
        var folders: [String] = []
        for item in items.sorted(by: { PathTools.key($0.path) + "/" < PathTools.key($1.path) + "/" }) {
            let key = PathTools.key(item.path)
            if folders.contains(where: { PathTools.isInsideOrEqual(key, $0) }) { continue }
            folders.append(key)
            kept.append(item)
        }
        self.items = kept.filter { item in
            guard let survivor = item.survivor else { return true }
            let key = PathTools.key(survivor.path)
            return !folders.contains { PathTools.isInsideOrEqual(key, $0) }
        }
    }

    public var estimatedBytes: Int64 { items.reduce(0) { $0 + $1.estimatedBytes } }
    public var highestRisk: RiskLevel { items.map(\.risk).max() ?? .low }
}

public struct RestoreRecord: Sendable, Codable, Hashable, Identifiable {
    public let id: UUID
    public let originalPath: String
    public let trashedPath: String?
    public let snapshot: FileSnapshot
    public let bytes: Int64
    /// Missing in histories written before apps were supported.
    public let purpose: CleanupPurpose?

    init(item: CleanupItem, trashedPath: String?) {
        id = item.id
        originalPath = item.path
        self.trashedPath = trashedPath
        snapshot = item.snapshot
        bytes = item.estimatedBytes
        purpose = item.purpose
    }
}

public struct CleanupReport: Sendable {
    public struct Failure: Sendable, Identifiable {
        public let id: UUID
        public let path: String
        public let reason: SafetyDenial
    }

    public let isDryRun: Bool
    public let selectedBytes: Int64
    /// Items moved, or that a real run would move.
    public internal(set) var moved: [RestoreRecord] = []
    public internal(set) var failures: [Failure] = []
    public internal(set) var wasCancelled = false

    /// Items in the Trash still take up space, so nothing is reported as freed.
    public var movedBytes: Int64 { moved.reduce(0) { $0 + $1.bytes } }
}

/// Runs a plan one item at a time through the Safety Engine.
public actor CleanupEngine {
    private let safety: SafetyEngine

    public init(policy: SafetyPolicy, runningApplications: any RunningApplicationsProviding) {
        safety = SafetyEngine(policy: policy, runningApplications: runningApplications, trash: SystemTrash())
    }

    init(safety: SafetyEngine) { self.safety = safety }

    public func run(
        _ plan: CleanupPlan,
        dryRun: Bool,
        control: ScanControl = ScanControl(),
        progress: @escaping @Sendable (Int) -> Void = { _ in }
    ) async -> CleanupReport {
        let safety = safety
        let work: @Sendable () throws -> CleanupReport = {
            var report = CleanupReport(isDryRun: dryRun, selectedBytes: plan.estimatedBytes)
            // Apps go first: if one stays, its settings and data must stay too.
            let apps = plan.items.filter { if case .application = $0.purpose { true } else { false } }
            let others = plan.items.filter { if case .application = $0.purpose { false } else { true } }
            var keptApps = Set<String>()
            for (index, item) in (apps + others).enumerated() {
                do {
                    try control.checkpoint()
                    if case .applicationData(let id) = item.purpose, keptApps.contains(id.lowercased()) {
                        throw SafetyDenial.applicationStillInstalled
                    }
                    if dryRun {
                        try safety.verify(item, control: control)
                        report.moved.append(RestoreRecord(item: item, trashedPath: nil))
                    } else {
                        report.moved.append(try safety.moveToTrash(item, control: control))
                    }
                } catch is CancellationError {
                    report.wasCancelled = true
                    break
                } catch {
                    if case .application(let id) = item.purpose { keptApps.insert(id.lowercased()) }
                    report.failures.append(.init(id: item.id, path: item.path, reason: SafetyEngine.translate(error)))
                }
                progress(index + 1)
            }
            return report
        }
        return (try? await runBlocking(control: control, work))
            ?? CleanupReport(isDryRun: dryRun, selectedBytes: plan.estimatedBytes)
    }

    public func restore(_ record: RestoreRecord) throws { try safety.restore(record) }
}
