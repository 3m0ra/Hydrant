import Foundation

public struct HistoryEntry: Codable, Sendable, Identifiable, Hashable {
    public let id: UUID
    public let date: Date
    public let movedCount: Int
    public let failedCount: Int
    public let movedBytes: Int64
    /// Needed to put items back. Empty when the user prefers not to keep paths.
    public var records: [RestoreRecord]

    public init(report: CleanupReport, keepPaths: Bool) {
        id = UUID()
        date = Date()
        movedCount = report.moved.count
        failedCount = report.failures.count
        movedBytes = report.movedBytes
        records = keepPaths ? report.moved : []
    }
}

/// Local history in a single JSON file. In private mode it only lives in memory.
public actor HistoryStore {
    private let file: URL
    private var isPrivate: Bool
    private var cache: [HistoryEntry]?

    public init(file: URL, isPrivate: Bool) {
        self.file = file
        self.isPrivate = isPrivate
    }

    public static var defaultFile: URL {
        URL.applicationSupportDirectory.appending(path: "Hydrant/history.json")
    }

    public func entries() -> [HistoryEntry] {
        if let cache { return cache }
        guard !isPrivate, let data = try? Data(contentsOf: file) else { cache = []; return [] }
        let loaded = (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
        cache = loaded
        return loaded
    }

    public func add(_ entry: HistoryEntry) throws {
        cache = [entry] + entries()
        try save()
    }

    public func markRestored(_ record: RestoreRecord) throws {
        cache = entries().map { entry in
            var entry = entry
            entry.records.removeAll { $0.id == record.id }
            return entry
        }
        try save()
    }

    public func removeEntries(olderThan date: Date) throws {
        let kept = entries().filter { $0.date >= date }
        guard kept.count != entries().count else { return }
        cache = kept
        try save()
    }

    public func clear() throws {
        cache = []
        try deleteFile()
    }

    /// Turning private mode on also erases what was stored before.
    public func setPrivate(_ value: Bool) throws {
        _ = entries()
        isPrivate = value
        if value { try deleteFile() } else { try save() }
    }

    private func deleteFile() throws {
        if FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file) // hydrant:own-file
        }
    }

    private func save() throws {
        guard !isPrivate else { return }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(cache ?? []).write(to: file, options: [.atomic, .completeFileProtection])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
