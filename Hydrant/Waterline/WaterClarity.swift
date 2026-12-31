import Foundation

/// How much of what was scanned is recognised residue. A picture of the cleaning potential:
/// it says nothing about the health, safety or speed of the Mac.
enum WaterClarity: Int, CaseIterable, Sendable {
    case unknown, crystalline, good, fair, cloudy, heavy

    /// Lower bounds of the levels after `crystalline`, as shares of the scanned bytes.
    /// Design choices, not measurements.
    static let thresholds = [0.01, 0.03, 0.07, 0.15]

    init(reclaimable: Int64, scanned: Int64) {
        guard let share = Self.share(reclaimable: reclaimable, scanned: scanned) else { self = .unknown; return }
        self = Self(rawValue: 1 + Self.thresholds.count { share >= $0 }) ?? .heavy
    }

    /// Nil without a scan: there is nothing to compare with.
    static func share(reclaimable: Int64, scanned: Int64) -> Double? {
        guard scanned > 0 else { return nil }
        return min(1, Double(max(0, reclaimable)) / Double(scanned))
    }

    /// Position of a share inside its own level, from 0 to 1.
    func progress(of share: Double) -> Double {
        guard self != .unknown else { return 0 }
        let bounds = [0] + Self.thresholds + [0.4]
        let (low, high) = (bounds[rawValue - 1], bounds[rawValue])
        return min(1, max(0, (share - low) / (high - low)))
    }

    /// How many objects may float in the water.
    var objectRange: ClosedRange<Int> {
        switch self {
        case .unknown: 0...0
        case .crystalline: 0...3
        case .good: 3...6
        case .fair: 6...10
        case .cloudy: 10...15
        case .heavy: 15...22
        }
    }
}

/// The used share of a volume, which is the height of the water. Never invented:
/// without a capacity there is no level.
enum WaterLevel {
    static func fraction(used: Int64, total: Int64) -> Double? {
        guard total > 0 else { return nil }
        return min(1, max(0, Double(used) / Double(total)))
    }

    /// Level once `bytes` are really gone. Nil when it would be a guess.
    static func forecast(used: Int64, total: Int64, freeing bytes: Int64) -> Double? {
        guard bytes > 0, bytes <= used else { return nil }
        return fraction(used: used - bytes, total: total)
    }

    /// Whole percentage. A disk is called full, or empty, only when it is.
    static func percentage(_ fraction: Double) -> Int {
        let rounded = Int((fraction * 100).rounded())
        if fraction < 1, rounded == 100 { return 99 }
        if fraction > 0, rounded == 0 { return 1 }
        return rounded
    }
}
