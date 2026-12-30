import Darwin
import Foundation

public struct VolumeInfo: Sendable, Equatable, Identifiable {
    public let path: String
    public let name: String
    public let total: Int64
    /// Free right now.
    public let available: Int64
    /// Free once macOS discards what it considers purgeable. An estimate made by macOS.
    public let availableForImportantUsage: Int64
    /// `apfs`, `hfs`, `exfat`…
    public let format: String
    /// Volumes with the same value share the same free space.
    public let container: String
    public let isInternal: Bool

    public var id: String { path }
    public var used: Int64 { max(0, total - available) }
    public var purgeable: Int64 { max(0, availableForImportantUsage - available) }
    public var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    public static func current(for path: String = "/") -> VolumeInfo? {
        let keys: Set<URLResourceKey> = [
            .volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey, .volumeIsInternalKey,
        ]
        var status = statfs()
        guard statfs(path, &status) == 0,
              let values = try? URL(fileURLWithPath: path).resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacity, total > 0 else { return nil }
        let device = text(status.f_mntfromname)
        return VolumeInfo(
            path: path, name: values.volumeLocalizedName ?? "", total: Int64(total), available: Int64(available),
            // Reported as zero where the system has no estimate, for example on external disks.
            availableForImportantUsage: max(values.volumeAvailableCapacityForImportantUsage ?? 0, Int64(available)),
            format: text(status.f_fstypename), container: container(ofDevice: device), isInternal: values.volumeIsInternal ?? false)
    }

    /// One entry per APFS container, since its volumes draw from the same space.
    public static func mounted() -> [VolumeInfo] {
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: .skipHiddenVolumes) ?? []
        return distinct(urls.compactMap { current(for: $0.path) })
    }

    static func distinct(_ volumes: [VolumeInfo]) -> [VolumeInfo] {
        var seen = Set<String>()
        return volumes.filter { seen.insert($0.container).inserted }
    }

    /// `/dev/disk3s1s1` and `/dev/disk3s5` are both in `/dev/disk3`.
    static func container(ofDevice device: String) -> String {
        guard let match = device.prefixMatch(of: /\/dev\/disk\d+/) else { return device }
        return String(match.output)
    }

    private static func text<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}
