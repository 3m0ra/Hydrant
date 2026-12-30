import Foundation

public struct VolumeInfo: Sendable, Equatable {
    public let name: String
    public let total: Int64
    /// Free right now.
    public let available: Int64
    /// Free once macOS discards what it considers purgeable. An estimate made by macOS.
    public let availableForImportantUsage: Int64

    public var used: Int64 { max(0, total - available) }
    public var purgeable: Int64 { max(0, availableForImportantUsage - available) }
    public var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    public static func current(for path: String = "/") -> VolumeInfo? {
        let keys: Set<URLResourceKey> = [
            .volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]
        guard let values = try? URL(fileURLWithPath: path).resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacity else { return nil }
        return VolumeInfo(
            name: values.volumeLocalizedName ?? "", total: Int64(total), available: Int64(available),
            availableForImportantUsage: values.volumeAvailableCapacityForImportantUsage ?? Int64(available))
    }
}
