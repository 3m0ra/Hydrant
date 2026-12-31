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
    /// The review runs its simulation as soon as it opens.
    private(set) var simulatesFirst = false
    /// Suggestions ticked in any cleanup section.
    var selection = Set<Finding.ID>() { didSet { updateSelectedItems() } }
    /// The ticked suggestions without anything nested. Worked out once per change, not per redraw.
    private(set) var selectedItems: [CleanupItem] = []
    var isShowingError = false
    private(set) var errorMessage: String?

    /// The disk of the home folder.
    private(set) var volume: VolumeInfo?
    /// Other disks with granted folders. Volumes that share their space appear once.
    private(set) var otherVolumes: [VolumeInfo] = []
    private var shownContainer: String?
    /// Granted folders that cannot be read now: moved, disconnected or no longer allowed.
    private(set) var missingFolders: [String] = []
    private(set) var scan: ScanState = .idle
    private(set) var isPaused = false
    private(set) var trees: [ScanTree] = []
    private(set) var findings: [Finding] = []
    private(set) var categoryTotals: [StorageCategory: Int64] = [:]
    private(set) var lastScan: Date?
    private(set) var historyEntries: [HistoryEntry] = []
    private(set) var duplicates: [DuplicateGroup]?
    private(set) var duplicateProgress: DuplicateProgress?
    /// What can be removed on each disk, by container.
    private(set) var residues: [String: ResidueSummary] = [:]
    /// Partial results of the scan in progress. The finished ones stay untouched until it ends.
    private var partialResidues: [String: ResidueSummary]?
    private(set) var wasInterrupted = false
    private(set) var isCleaning = false
    /// Simulations of this session. They moved nothing, so they are never saved.
    private(set) var simulations: [SimulationNote] = []

    /// Replaced by synthetic folders when screenshots are made.
    var appFolders = ["/Applications"]
    var backgroundFolders = BackgroundItems.folders(home: PathTools.realHome)
    private(set) var apps: [InstalledApp]?
    private(set) var leftovers: [Leftover]?
    private(set) var isLoadingApps = false
    private(set) var isFindingLeftovers = false

    private var roots: [ScannedRoot] = []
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

    /// Asks macOS again. The level of the water follows this and nothing else.
    func refreshVolume() {
        let current = VolumeInfo.current(for: PathTools.realHome)
        if current != volume { volume = current }
        let paths = access.paths
        Task {
            // Other disks may be slow or gone, so they are asked away from the interface.
            let (found, missing) = await Task.detached {
                (paths.compactMap { VolumeInfo.current(for: $0) }, paths.filter { !FileManager.default.isReadableFile(atPath: $0) })
            }.value
            var seen = Set([current?.container ?? ""])
            let others = found.filter { seen.insert($0.container).inserted }
            if others != otherVolumes { otherVolumes = others }
            if missing != missingFolders { missingFolders = missing }
        }
    }

    var volumes: [VolumeInfo] { [volume].compactMap { $0 } + otherVolumes }
    var shownVolume: VolumeInfo? { volumes.first { $0.container == shownContainer } ?? volumes.first }
    func show(volume: VolumeInfo.ID) { shownContainer = volumes.first { $0.id == volume }?.container }

    /// Results for the disk on show. Empty, not clean, when nothing of it was scanned.
    var residue: ResidueSummary { shownVolume.flatMap { (partialResidues ?? residues)[$0.container] } ?? ResidueSummary() }
    var selectedFindings: [Finding] { findings.filter { selection.contains($0.id) } }

    private func updateSelectedItems() {
        selectedItems = selection.isEmpty ? [] : CleanupPlan(items: selectedFindings.compactMap(\.cleanupItem)).items
    }

    private func summarize(_ findings: [Finding], roots: [ScannedRoot], complete: Bool = true) async -> [String: ResidueSummary] {
        let (leftovers, duplicates) = complete ? (self.leftovers ?? [], self.duplicates ?? []) : ([], [])
        return await Task.detached {
            ResidueSummary.byContainer(findings: findings, leftovers: leftovers, duplicates: duplicates, roots: roots)
        }.value
    }

    private func updateResidues() async { residues = await summarize(findings, roots: roots) }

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
        wasInterrupted = false
        // A disconnected folder must not stop the others. The overview says which ones are missing.
        let present = access.distinctPaths.filter { FileManager.default.isReadableFile(atPath: $0) }
        let roots = present.isEmpty ? access.distinctPaths : present
        let excluded = Set(settings.excludedPaths)
        let options = ScanOptions(
            excludedPaths: excluded.union(SafetyPolicy.privateFolders(home: PathTools.realHome)),
            gentle: settings.alwaysGentle || ProcessInfo.processInfo.isLowPowerModeEnabled)
        let excludedApps = Set(settings.excludedApps.map { $0.lowercased() })
        let policy = policy

        Task {
            defer { scan = .idle; partialResidues = nil; self.control = nil; refreshVolume() }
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
                let measuredRoots = measured.map { tree in
                    ScannedRoot(path: tree.rootPath, container: VolumeInfo.current(for: tree.rootPath)?.container ?? "", bytes: tree.summary.allocatedBytes)
                }
                let total = CleanupRule.all.count
                scan = .examining(done: 0, total: total)
                var found: [Finding] = []
                var examined = 0
                @MainActor func keep(_ more: [Finding]) async {
                    found += more.filter { !excludedApps.contains($0.ownerBundleID?.lowercased() ?? "") }
                    partialResidues = await summarize(found, roots: measuredRoots, complete: false)
                }
                // One section at a time, so that results show up while the rest is examined.
                for section in CleanupSection.allCases {
                    let rules = CleanupRule.all.filter { $0.section == section }
                    let base = examined
                    await keep(try await CleanupScanner(policy: policy, rules: rules).scan(excluding: excluded, control: control) { done, _ in
                        Task { @MainActor in
                            guard case .examining(let shown, _) = self.scan, self.control === control, base + done >= shown else { return }
                            self.scan = .examining(done: base + done, total: total)
                        }
                    })
                    examined += rules.count
                }
                for tree in measured { await keep(try await ProjectArtifacts.find(in: tree, policy: policy, control: control)) }
                found.sort { $0.allocatedBytes > $1.allocatedBytes }
                let finished = measured
                let totals = await Task.detached {
                    finished.reduce(into: [StorageCategory: Int64]()) { result, tree in
                        result.merge(tree.categoryTotals(home: PathTools.realHome), uniquingKeysWith: +)
                    }
                }.value
                duplicates = nil
                let summaries = await summarize(found, roots: measuredRoots)
                trees = measured
                findings = found
                selection.formIntersection(found.map(\.id))
                self.roots = measuredRoots
                residues = summaries
                categoryTotals = totals
                lastScan = Date()
            } catch is CancellationError {
                // The previous results stay as they were.
                wasInterrupted = true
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
                await updateResidues()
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
            await updateResidues()
        } catch is CancellationError {} catch { show(error: error) }
    }

    // MARK: - Cleanup

    func review(_ items: [CleanupItem], simulating: Bool = false) {
        let plan = CleanupPlan(items: items)
        guard !plan.items.isEmpty else { return }
        simulatesFirst = simulating
        pendingPlan = plan
    }

    /// Level of the home disk once these items are gone and the Trash is empty.
    /// Nil when some of them live elsewhere, because then the figure would be wrong.
    /// Expects items without nesting, as every plan and `selectedItems` have.
    func forecast(for items: [CleanupItem]) -> Double? {
        guard let volume, !items.isEmpty, let device = try? FileSnapshot(path: volume.path).device,
              items.allSatisfy({ $0.snapshot.device == device }) else { return nil }
        return WaterLevel.forecast(used: volume.used, total: volume.total, freeing: items.reduce(0) { $0 + $1.estimatedBytes })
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
        isCleaning = !dryRun
        defer { isCleaning = false }
        let report = await engine.run(plan, dryRun: dryRun, control: control, progress: progress)
        if dryRun, !report.wasCancelled { simulations.insert(SimulationNote(report: report), at: 0) }
        if !dryRun, !report.moved.isEmpty {
            let moved = Set(report.moved.map(\.originalPath))
            findings.removeAll { moved.contains($0.path) }
            selection.subtract(moved)
            apps?.removeAll { moved.contains($0.path) }
            leftovers?.removeAll { $0.items.contains { moved.contains($0.path) } }
            duplicates = duplicates?.filter { group in !group.files.contains { moved.contains($0.path) } }
            await updateResidues()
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

/// What a simulation said. Kept in memory only.
struct SimulationNote: Identifiable {
    let id = UUID()
    let date = Date()
    let count: Int
    let refused: Int
    let bytes: Int64

    init(report: CleanupReport) {
        count = report.moved.count
        refused = report.failures.count
        bytes = report.movedBytes
    }
}
