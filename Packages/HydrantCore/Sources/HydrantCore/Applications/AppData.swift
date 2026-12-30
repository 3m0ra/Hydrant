import Foundation

/// Something on disk linked to an app.
public struct AppDataItem: Identifiable, Sendable, Hashable {
    public enum Link: Sendable, Hashable {
        /// Named exactly after the bundle identifier.
        case exclusive(AppDataPlace.Kind)
        /// Used by several apps. Never removed.
        case shared
        /// Only the name is similar, which proves nothing. Never removed.
        case uncertain
    }

    public var id: String { path }
    public let path: String
    public let link: Link
    public let snapshot: FileSnapshot
    public let bytes: Int64
    /// Nil when Hydrant must not touch it; `denial` may say why.
    public let cleanupItem: CleanupItem?
    public let denial: SafetyDenial?
}

/// Items whose app is no longer installed.
public struct Leftover: Identifiable, Sendable, Hashable {
    public var id: String { bundleID }
    public let bundleID: String
    public let items: [AppDataItem]
    public var bytes: Int64 { items.reduce(0) { $0 + $1.bytes } }
}

/// Finds the data of installed apps, and what removed apps left behind.
public struct AppDataFinder: Sendable {
    private let policy: SafetyPolicy
    private let safety: SafetyEngine

    public init(policy: SafetyPolicy) {
        self.policy = policy
        // Used for checks only. Whether the app is open matters later, when something moves.
        safety = SafetyEngine(policy: policy, runningApplications: NothingRunning(), trash: SystemTrash())
    }

    public func data(of app: InstalledApp, control: ScanControl = ScanControl()) async throws -> [AppDataItem] {
        guard let bundleID = app.bundleID, BundleID.isValid(bundleID), !app.isSystem else { return [] }
        return try await runBlocking(control: control) {
            var found: [AppDataItem] = []
            for place in AppDataPlace.all {
                let folder = policy.home + "/" + place.folder
                for name in contents(of: folder) where place.bundleID(fromName: name)?.lowercased() == bundleID.lowercased() {
                    try exclusive(folder + "/" + name, place, bundleID, control).map { found.append($0) }
                }
            }
            for group in app.groups {
                try informative(policy.home + "/Library/Group Containers/" + group, .shared, control).map { found.append($0) }
            }
            for folder in ["Application Support", "Caches", "Logs"] {
                let parent = policy.home + "/Library/" + folder
                if let name = contents(of: parent).first(where: { $0.lowercased() == app.name.lowercased() }) {
                    try informative(parent + "/" + name, .uncertain, control).map { found.append($0) }
                }
            }
            return found
        }
    }

    /// `installed` lists every identifier known to be in use, apps and background items alike.
    /// Anything from the same developer as one of them is left out: it may be a component.
    public func leftovers(installed: Set<String>, isInstalled: @escaping @Sendable (String) -> Bool, minimumAgeDays: Int = 30,
                          now: Date = Date(), control: ScanControl = ScanControl()) async throws -> [Leftover] {
        // Without a list of installed apps everything would look like a leftover.
        guard !installed.isEmpty else { return [] }
        let vendors = Set(installed.map(BundleID.vendor))
        return try await runBlocking(control: control) {
            var candidates: [String: [(path: String, place: AppDataPlace)]] = [:]
            for place in AppDataPlace.all {
                let folder = policy.home + "/" + place.folder
                for name in contents(of: folder) {
                    guard let id = place.bundleID(fromName: name), id.split(separator: ".").count >= 3, !BundleID.isSystem(id),
                          !vendors.contains(BundleID.vendor(id)) else { continue }
                    candidates[id.lowercased(), default: []].append((folder + "/" + name, place))
                }
            }
            var result: [Leftover] = []
            for (key, places) in candidates {
                try control.checkpoint()
                guard let id = places.first.flatMap({ $0.place.bundleID(fromName: ($0.path as NSString).lastPathComponent) }),
                      !isInstalled(id) else { continue }
                // One recent change is enough to think that something still uses it.
                let dates = places.compactMap { try? FileSnapshot(path: $0.path).modificationDate }
                guard let latest = dates.max(), now.timeIntervalSince(latest) >= Double(minimumAgeDays) * 86_400 else { continue }
                let items = try places.compactMap { try exclusive($0.path, $0.place, key, control) }
                if !items.isEmpty { result.append(Leftover(bundleID: id, items: items)) }
            }
            return result.sorted { $0.bytes > $1.bytes }
        }
    }

    private func exclusive(_ path: String, _ place: AppDataPlace, _ bundleID: String, _ control: ScanControl) throws -> AppDataItem? {
        guard let (snapshot, bytes) = try measure(path, control) else { return nil }
        let item = CleanupItem(path: path, snapshot: snapshot, estimatedBytes: bytes, risk: place.kind.risk,
                               reason: "reason.appData", consequence: "appData.\(place.kind.rawValue).consequence",
                               ownerBundleID: bundleID, purpose: .applicationData(bundleID: bundleID))
        var denial: SafetyDenial?
        do { try safety.verify(item, control: control) } catch let error as CancellationError { throw error } catch {
            denial = SafetyEngine.translate(error)
        }
        return AppDataItem(path: path, link: .exclusive(place.kind), snapshot: snapshot, bytes: bytes,
                           cleanupItem: denial == nil ? item : nil, denial: denial)
    }

    private func informative(_ path: String, _ link: AppDataItem.Link, _ control: ScanControl) throws -> AppDataItem? {
        guard let (snapshot, bytes) = try measure(path, control) else { return nil }
        return AppDataItem(path: path, link: link, snapshot: snapshot, bytes: bytes, cleanupItem: nil, denial: nil)
    }

    private func measure(_ path: String, _ control: ScanControl) throws -> (FileSnapshot, Int64)? {
        guard isReachable(path), let snapshot = try? FileSnapshot(path: path) else { return nil }
        guard snapshot.kind == .directory else { return (snapshot, snapshot.allocatedSize) }
        do {
            return (snapshot, try TreeScanner.scanSynchronously(root: path, options: ScanOptions(), control: control, progress: { _ in })
                .summary.allocatedBytes)
        } catch is POSIXFailure { return (snapshot, snapshot.allocatedSize) }
    }

    private func isReachable(_ path: String) -> Bool {
        policy.authorizedRoots.contains { path == $0 || path.hasPrefix($0 == "/" ? "/" : $0 + "/") }
    }

    private func contents(of folder: String) -> [String] {
        guard isReachable(folder) else { return [] }
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted()
    }
}

private struct NothingRunning: RunningApplicationsProviding {
    func isRunning(bundleIdentifier: String) -> Bool { false }
}

extension AppDataPlace.Kind {
    var risk: RiskLevel {
        switch self {
        case .cache, .logs, .state: .low
        case .settings: .review
        case .data: .expert
        }
    }
}
