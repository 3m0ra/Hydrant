#if DEBUG
import SwiftUI

/// Invented situations, for previews and screenshots only. Release builds do not contain them.
enum WaterlineScenario: String, CaseIterable, Identifiable {
    case firstLaunch, crystalline, fair, heavy, fullButClean, emptyButMessy, scanning, simulation, cleaning, deepOcean
    case empty, almostEmpty, half, almostFull, full, unknownCapacity, longName

    var id: String { rawValue }
    var isDark: Bool { self == .deepOcean }

    private static let gigabyte: Int64 = 1_000_000_000

    private static func residue(recognized: Double, undecided: Double = 0) -> ResidueSummary {
        func group(_ kind: ResidueKind, _ gigabytes: Double, _ count: Int, decision: Bool = false) -> ResidueGroup {
            ResidueGroup(id: .init(kind: kind, needsDecision: decision), bytes: Int64(gigabytes * Double(gigabyte)), count: count)
        }
        return ResidueSummary(groups: [
            group(.developer, recognized * 0.4, 14), group(.duplicates, recognized * 0.3, 128), group(.cache, recognized * 0.2, 46),
            group(.logs, recognized * 0.06, 310), group(.leftovers, recognized * 0.04, 9),
            group(.installers, undecided * 0.3, 7, decision: true), group(.aiModels, undecided * 0.5, 3, decision: true),
            group(.media, undecided * 0.2, 22, decision: true),
        ], scannedBytes: 100 * gigabyte)
    }

    var state: OverviewState {
        var state = OverviewState()
        func disk(_ share: Double, name: String = "Macintosh HD") {
            let total = 512 * Self.gigabyte
            state.disk = .init(id: "/", name: name, total: total, available: total - Int64(Double(total) * share))
        }
        state.hasFolders = true
        state.folderCount = 2
        state.lastScan = Date(timeIntervalSinceNow: -7_200)
        disk(0.68)
        switch self {
        case .firstLaunch: state.hasFolders = false; state.lastScan = nil
        case .crystalline: disk(0.35); state.residue = Self.residue(recognized: 0.4)
        case .fair: disk(0.65); state.residue = Self.residue(recognized: 5, undecided: 4)
        case .heavy: disk(0.9); state.residue = Self.residue(recognized: 24, undecided: 12)
        case .fullButClean: disk(0.95); state.residue = Self.residue(recognized: 0)
        case .emptyButMessy: disk(0.25); state.residue = Self.residue(recognized: 11, undecided: 3)
        case .scanning: state.lastScan = nil; state.work = .measuring(items: 24_381); state.residue = Self.residue(recognized: 2)
        case .simulation:
            state.residue = Self.residue(recognized: 24, undecided: 6)
            state.selectedGroups = [.init(kind: .developer, needsDecision: false), .init(kind: .cache, needsDecision: false)]
            state.selectedBytes = 24 * Self.gigabyte
            state.forecast = 0.63
        case .cleaning: state.residue = Self.residue(recognized: 10); state.work = .cleaning
        case .deepOcean: state.residue = Self.residue(recognized: 2, undecided: 3)
        case .empty: disk(0); state.residue = Self.residue(recognized: 0)
        case .almostEmpty: disk(0.01); state.residue = Self.residue(recognized: 2)
        case .half: disk(0.5); state.residue = Self.residue(recognized: 2)
        case .almostFull: disk(0.99); state.residue = Self.residue(recognized: 9)
        case .full: disk(1); state.residue = Self.residue(recognized: 0)
        case .unknownCapacity: state.disk = nil; state.residue = Self.residue(recognized: 5)
        case .longName: disk(0.72, name: "Archive of the photographs of the whole family, second copy"); state.residue = Self.residue(recognized: 3)
        }
        return state
    }
}

struct WaterlinePreviews: PreviewProvider {
    static var previews: some View {
        ForEach(WaterlineScenario.allCases) { scenario in
            OverviewContent(state: scenario.state) { _ in }
                .frame(width: 864, height: 720)
                .preferredColorScheme(scenario.isDark ? .dark : .light)
                .previewDisplayName(scenario.rawValue)
        }
        OverviewContent(state: WaterlineScenario.heavy.state) { _ in }
            .frame(width: 620, height: 508)
            .environment(\.locale, Locale(identifier: "it"))
            .previewDisplayName("smallest window, Italian")
    }
}
#endif
