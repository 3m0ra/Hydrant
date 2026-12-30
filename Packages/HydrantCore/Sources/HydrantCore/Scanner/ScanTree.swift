import Foundation

/// Result of a scan, stored in flat arrays: about 48 bytes per item plus its name.
public final class ScanTree: Sendable {
    public typealias Index = Int32

    public struct Flags: OptionSet, Sendable {
        public let rawValue: UInt16
        public init(rawValue: UInt16) { self.rawValue = rawValue }
        public static let directory = Flags(rawValue: 1)
        public static let symlink = Flags(rawValue: 2)
        /// Another path to this same file was already counted.
        public static let repeatedHardLink = Flags(rawValue: 4)
        public static let cloudOnly = Flags(rawValue: 8)
        public static let inaccessible = Flags(rawValue: 16)
        /// Lives inside a bundle such as an app or a photo library.
        public static let insidePackage = Flags(rawValue: 32)
        public static let package = Flags(rawValue: 64)
        public static let skipped = Flags(rawValue: 128)
    }

    struct Node: Sendable {
        var logical: Int64
        var allocated: Int64
        var inode: UInt64
        var nameOffset: UInt32
        var parent: Index
        var firstChild: Index
        var nextSibling: Index
        var modified: UInt32
        var nameLength: UInt16
        var flags: Flags
    }

    public let rootPath: String
    public let summary: ScanSummary
    let nodes: [Node]
    let names: [UInt8]

    init(rootPath: String, summary: ScanSummary, nodes: [Node], names: [UInt8]) {
        self.rootPath = rootPath
        self.summary = summary
        self.nodes = nodes
        self.names = names
    }

    public static let root: Index = 0
    public var count: Int { nodes.count }

    public func flags(_ i: Index) -> Flags { nodes[Int(i)].flags }
    public func isDirectory(_ i: Index) -> Bool { nodes[Int(i)].flags.contains(.directory) }
    public func logicalSize(_ i: Index) -> Int64 { nodes[Int(i)].logical }
    public func allocatedSize(_ i: Index) -> Int64 { nodes[Int(i)].allocated }
    public func modified(_ i: Index) -> Date { Date(timeIntervalSince1970: TimeInterval(nodes[Int(i)].modified)) }
    public func parent(_ i: Index) -> Index? { i == 0 ? nil : nodes[Int(i)].parent }

    public func name(_ i: Index) -> String {
        if i == 0 { return (rootPath as NSString).lastPathComponent }
        let n = nodes[Int(i)]
        let start = Int(n.nameOffset)
        return String(decoding: names[start..<(start + Int(n.nameLength))], as: UTF8.self)
    }

    public func path(_ i: Index) -> String {
        var parts: [String] = []
        var current = i
        while current != 0 {
            parts.append(name(current))
            current = nodes[Int(current)].parent
        }
        let base = rootPath == "/" ? "" : rootPath
        return parts.isEmpty ? rootPath : base + "/" + parts.reversed().joined(separator: "/")
    }

    public func children(_ i: Index) -> [Index] {
        var result: [Index] = []
        var child = nodes[Int(i)].firstChild
        while child >= 0 {
            result.append(child)
            child = nodes[Int(child)].nextSibling
        }
        return result
    }

    public func childrenBySize(_ i: Index) -> [Index] {
        children(i).sorted { nodes[Int($0)].allocated > nodes[Int($1)].allocated }
    }

    /// From the root down to `i`, both included.
    public func ancestry(_ i: Index) -> [Index] {
        var result = [i]
        var current = i
        while let up = parent(current) { result.append(up); current = up }
        return result.reversed()
    }
}

public struct ScanSummary: Sendable, Equatable {
    public var files = 0
    public var directories = 0
    public var symlinks = 0
    public var inaccessible = 0
    public var cloudOnly = 0
    public var skipped = 0
    public var logicalBytes: Int64 = 0
    public var allocatedBytes: Int64 = 0
    public var duration: TimeInterval = 0
}
