import AppKit
import HydrantCore
import Observation
import UserNotifications

/// State shared by all sections. Results live in memory only.
@MainActor @Observable
final class AppModel {
    enum ScanState: Equatable {
        case idle
        case measuring(ScanProgress)
        case examining(done: Int, total: Int)
        var isRunning: Bool { self != .idle }
    }

    let settings = AppSettings()
    let access: FolderAccess
    let history: HistoryStore

    var destination: Destination? = .overview
    var pendingPlan: CleanupPlan?
    var isShowingError = false
    private(set) var errorMessage: String?

    private(set) var volume: VolumeInfo?
    private(set) var scan: ScanState = .idle
    private(set) var isPaused = false
    private(set) var trees: [ScanTree] = []
    private(set) var findings: [Finding] = []
    private(set) var categoryTotals: [StorageCategory: Int64] = [:]
    private(set) var lastScan: Date?
    private(set) var historyEntries: [HistoryEntry] = []
    private(set) var duplicates: [DuplicateGroup]?
    private(set) var duplicateProgress: DuplicateProgress?

    /// Replaced by synthetic folders when screenshots are made.
    var appFolders = ["/Applications"]
    var backgroundFolders = BackgroundItems.folders(home: PathTools.realHome)
    private(set) var apps: [InstalledApp]?
    private(set) var leftovers: [Leftover]?
    private(set) var isLoadingApps = false
    private(set) var isFindingLeftovers = false

    private var control: ScanControl?
    private var hasWarned = false

    init() {
        access = FolderAccess(isPrivate: settings.privateMode)
        history = HistoryStore(file: HistoryStore.defaultFile, isPrivate: settings.privateMode)
    }

    var hasScanned: Bool { lastScan != nil }
    var isBusy: Bool { scan.isRunning || duplicateProgress != nil }
    var policy: SafetyPolicy { SafetyPolicy(authorizedRoots: access.paths) }

    func start() async {
        refreshVolume()
        if settings.historyDays > 0 {
            try? await history.removeEntries(olderThan: Date(timeIntervalSinceNow: -Double(settings.historyDays) * 86_400))
        }
        historyEntries = await history.entries()
    }

    // MARK: - Menu bar

    /// Runs only while the menu bar item is on.
    func watchFreeSpace() async {
        while !Task.isCancelled {
            refreshVolume()
            await warnIfNeeded()
            try? await Task.sleep(for: .seconds(900), tolerance: .seconds(120))
        }
    }

    func enableLowSpaceWarning() async {
        do {
            settings.warnLowSpace = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            if settings.warnLowSpace { await warnIfNeeded() }
        } catch { show(error: error) }
    }

    /// Once each time the space drops below the limit, not every time it is checked.
    private func warnIfNeeded() async {
        guard settings.showMenuBar, settings.warnLowSpace, let volume else { return }
        guard volume.available < Int64(settings.lowSpaceGB) * 1_000_000_000 else { hasWarned = false; return }
        guard !hasWarned else { return }
        hasWarned = true
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Free space is low")
        content.body = String(localized: "\(volume.available.sizeText) left on \(volume.name).")
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "lowSpace", content: content, trigger: nil))
    }

    func refreshVolume() { volume = VolumeInfo.current(for: PathTools.realHome) }

    func show(error: any Error) {
        errorMessage = (error as? SafetyDenial)?.message ?? error.localizedDescription
        isShowingError = true
    }

    // MARK: - Scanning

    func analyze() {
        guard !isBusy else { return }
        if access.paths.isEmpty {
            access.requestFolder()
            guard !access.paths.isEmpty else { return }
        }
        let control = ScanControl()
        self.control = control
        isPaused = false
        scan = .measuring(ScanProgress())
        duplicates = nil
        let roots = access.distinctPaths
        let excluded = Set(settings.excludedPaths)
        let options = ScanOptions(
            excludedPaths: excluded.union(SafetyPolicy.privateFolders(home: PathTools.realHome)),
            gentle: settings.alwaysGentle || ProcessInfo.processInfo.isLowPowerModeEnabled)
        let excludedApps = Set(settings.excludedApps.map { $0.lowercased() })
        let policy = policy

        Task {
            defer { scan = .idle; self.control = nil; refreshVolume() }
            do {
                var measured: [ScanTree] = []
                var before = ScanProgress()
                for root in roots {
                    let base = before
                    let tree = try await TreeScanner.scan(root: root, options: options, control: control) { progress in
                        Task { @MainActor in
                            guard case .measuring = self.scan, self.control === control else { return }
                            self.scan = .measuring(ScanProgress(
                                items: base.items + progress.items,
                                allocatedBytes: base.allocatedBytes + progress.allocatedBytes))
                        }
                    }
                    before.items += tree.count
                    before.allocatedBytes += tree.summary.allocatedBytes
                    measured.append(tree)
                }
                scan = .examining(done: 0, total: 1)
                var found = try await CleanupScanner(policy: policy).scan(excluding: excluded, control: control) { done, total in
                    Task { @MainActor in
                        guard case .examining = self.scan, self.control === control else { return }
                        self.scan = .examining(done: done, total: total)
                    }
                }
                for tree in measured { found += try await ProjectArtifacts.find(in: tree, policy: policy, control: control) }
                found.removeAll { excludedApps.contains($0.ownerBundleID?.lowercased() ?? "") }
                let finished = measured
                let totals = await Task.detached {
                    finished.reduce(into: [StorageCategory: Int64]()) { result, tree in
                        result.merge(tree.categoryTotals(home: PathTools.realHome), uniquingKeysWith: +)
                    }
                }.value
                trees = measured
                findings = found
                categoryTotals = totals
                lastScan = Date()
            } catch is CancellationError {
                // The previous results stay as they were.
            } catch {
                show(error: error)
            }
        }
    }

    func findDuplicates() {
        guard !isBusy, !trees.isEmpty else { return }
        let control = ScanControl()
        self.control = control
        isPaused = false
        duplicateProgress = DuplicateProgress(comparedBytes: 0, totalBytes: 0)
        let trees = trees
        let minimum = Int64(settings.minimumDuplicateMB) * 1_000_000
        Task {
            defer { duplicateProgress = nil; self.control = nil }
            do {
                var groups: [DuplicateGroup] = []
                for tree in trees {
                    groups += try await DuplicateFinder.find(in: tree, minimumSize: minimum, control: control) { progress in
                        Task { @MainActor in
                            guard self.control === control else { return }
                            self.duplicateProgress = progress
                        }
                    }
                }
                duplicates = groups
            } catch is CancellationError {
            } catch {
                show(error: error)
            }
        }
    }

    func togglePause() {
        guard let control else { return }
        isPaused ? control.resume() : control.pause()
        isPaused.toggle()
    }

    func cancel() { control?.cancel() }

    // MARK: - Applications

    /// Apps are readable without any permission; removing them is not.
    func loadApps() async {
        guard !isLoadingApps else { return }
        isLoadingApps = true
        defer { isLoadingApps = false }
        var folders = appFolders
        if access.includesHome { folders.append(PathTools.realHome + "/Applications") }
        do { apps = try await AppCatalog.scan(folders: folders) } catch is CancellationError {} catch { show(error: error) }
    }

    func data(of app: InstalledApp) async -> [AppDataItem] {
        do { return try await AppDataFinder(policy: policy).data(of: app) } catch is CancellationError {} catch { show(error: error) }
        return []
    }

    func findLeftovers() async {
        guard !isFindingLeftovers, access.includesHome else { return }
        isFindingLeftovers = true
        defer { isFindingLeftovers = false }
        do {
            var known = try await AppCatalog.identifiers(folders: appFolders + ["/System/Applications", PathTools.realHome + "/Applications"])
            // Helpers and command line tools count as installed too, unless their program is gone.
            known.formUnion(BackgroundItems.find(in: backgroundFolders).filter { !$0.programIsMissing }.map(\.label))
            known.formUnion(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
            known.formUnion(settings.excludedApps)
            leftovers = try await AppDataFinder(policy: policy).leftovers(installed: known) { id in
                NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil
            }
        } catch is CancellationError {} catch { show(error: error) }
    }

    // MARK: - Cleanup

    func review(_ items: [CleanupItem]) {
        let plan = CleanupPlan(items: items)
        if !plan.items.isEmpty { pendingPlan = plan }
    }

    /// Item for something the user picked by hand in the disk map or among large files.
    func manualItem(tree: ScanTree, index: ScanTree.Index) -> CleanupItem? {
        let path = tree.path(index)
        guard policy.denial(for: path) == nil, let snapshot = try? FileSnapshot(path: path) else { return nil }
        return CleanupItem(path: path, snapshot: snapshot, estimatedBytes: tree.allocatedSize(index),
                           risk: .review, reason: "reason.manual", consequence: "consequence.manual")
    }

    func run(_ plan: CleanupPlan, dryRun: Bool, control: ScanControl, progress: @escaping @Sendable (Int) -> Void) async -> CleanupReport {
        let engine = CleanupEngine(policy: policy, runningApplications: RunningApplications())
        let report = await engine.run(plan, dryRun: dryRun, control: control, progress: progress)
        if !dryRun, !report.moved.isEmpty {
            let moved = Set(report.moved.map(\.originalPath))
            findings.removeAll { moved.contains($0.path) }
            apps?.removeAll { moved.contains($0.path) }
            leftovers?.removeAll { $0.items.contains { moved.contains($0.path) } }
            duplicates = duplicates?.filter { group in !group.files.contains { moved.contains($0.path) } }
            do {
                try await history.add(HistoryEntry(report: report, keepPaths: !settings.privateMode))
            } catch { show(error: error) }
            historyEntries = await history.entries()
            refreshVolume()
        }
        return report
    }

    func restore(_ record: RestoreRecord) async {
        do {
            try await CleanupEngine(policy: policy, runningApplications: RunningApplications()).restore(record)
            try await history.markRestored(record)
            historyEntries = await history.entries()
            apps = nil
            leftovers = nil
        } catch { show(error: error) }
    }

    func clearHistory() async {
        do { try await history.clear() } catch { show(error: error) }
        historyEntries = await history.entries()
    }

    func setPrivateMode(_ value: Bool) async {
        settings.privateMode = value
        access.setPrivate(value)
        do { try await history.setPrivate(value) } catch { show(error: error) }
    }
}
