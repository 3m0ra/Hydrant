import Foundation
import HydrantCore

/// Everything the overview shows, as plain values. Built from the model, or invented for previews.
struct OverviewState: Equatable {
    struct Disk: Equatable, Identifiable {
        let id: String
        var name: String
        var total: Int64
        var available: Int64
        var used: Int64 { max(0, total - available) }
        var level: Double? { WaterLevel.fraction(used: used, total: total) }
    }

    enum Work: Equatable {
        case none
        /// The number of files is not known beforehand, so there is no percentage.
        case measuring(items: Int)
        case examining(done: Int, total: Int)
        case cleaning
        var isScanning: Bool {
            switch self {
            case .measuring, .examining: true
            case .none, .cleaning: false
            }
        }
    }

    /// The single main button of the screen.
    enum Action: Equatable { case chooseFolders, scan, stop, review, scanAgain, none }

    var disk: Disk?
    var disks: [Disk] = []
    var hasFolders = false
    var folderCount = 0
    var missingFolders = 0
    var lastScan: Date?
    var wasInterrupted = false
    var residue = ResidueSummary()
    var work = Work.none
    var isPaused = false
    var isBusy = false
    var forecast: Double?
    var selectedBytes: Int64 = 0
    var selectedGroups: Set<ResidueGroup.ID> = []

    var hasScanned: Bool { lastScan != nil }

    var action: Action {
        if work.isScanning { return .stop }
        if work == .cleaning { return .none }
        if !hasFolders { return .chooseFolders }
        if !hasScanned { return .scan }
        return residue.groups.isEmpty ? .scanAgain : .review
    }

    var scene: WaterScene {
        WaterScene(level: disk?.level, residue: residue, forecast: visibleForecast, highlighted: selectedGroups,
                   activity: work.isScanning ? .scanning : work == .cleaning ? .cleaning : .calm)
    }

    /// A line closer to the surface than half a percent would only look like a mistake.
    var visibleForecast: Double? {
        guard let forecast, let level = disk?.level, level - forecast >= 0.005 else { return nil }
        return forecast
    }
}

@MainActor extension OverviewState {
    init(model: AppModel) {
        self.init()
        func disk(_ volume: VolumeInfo) -> Disk { Disk(id: volume.id, name: volume.name, total: volume.total, available: volume.available) }
        self.disk = model.shownVolume.map(disk)
        disks = model.volumes.map(disk)
        hasFolders = !model.access.grants.isEmpty
        folderCount = model.trees.isEmpty ? model.access.distinctPaths.count : model.trees.count
        missingFolders = model.missingFolders.count + model.access.unresolved
        lastScan = model.lastScan
        wasInterrupted = model.wasInterrupted
        residue = model.residue
        isPaused = model.isPaused
        isBusy = model.isBusy
        work = switch model.scan {
        case .measuring(let progress): .measuring(items: progress.items)
        case .examining(let done, let total): .examining(done: done, total: total)
        case .idle: model.isCleaning ? .cleaning : .none
        }
        let selected = model.selectedFindings
        selectedGroups = Set(selected.map { .init(kind: .init(finding: $0), needsDecision: $0.risk != .low) })
        if !selected.isEmpty, model.shownVolume == model.volume {
            selectedBytes = model.selectedItems.reduce(0) { $0 + $1.estimatedBytes }
            forecast = model.forecast(for: model.selectedItems)
        }
    }
}
