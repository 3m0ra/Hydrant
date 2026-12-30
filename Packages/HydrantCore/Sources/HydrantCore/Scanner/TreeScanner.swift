import Foundation

public struct ScanOptions: Sendable {
    /// Canonical paths that are not entered.
    public var excludedPaths: Set<String>
    public var crossVolumes = false
    /// Slows the scan down on purpose, to spare the battery.
    public var gentle: Bool

    public init(excludedPaths: Set<String> = [], gentle: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled) {
        self.excludedPaths = excludedPaths
        self.gentle = gentle
    }
}

public struct ScanProgress: Sendable, Equatable {
    public var items = 0
    public var allocatedBytes: Int64 = 0
    public init(items: Int = 0, allocatedBytes: Int64 = 0) {
        self.items = items
        self.allocatedBytes = allocatedBytes
    }
}

/// Measures a folder from metadata alone. File contents are never opened.
public enum TreeScanner {
    public static func scan(
        root: String,
        options: ScanOptions = ScanOptions(),
        control: ScanControl = ScanControl(),
        progress: @escaping @Sendable (ScanProgress) -> Void = { _ in }
    ) async throws -> ScanTree {
        try await runBlocking(control: control) {
            try scanSynchronously(root: root, options: options, control: control, progress: progress)
        }
    }

    static func scanSynchronously(
        root: String,
        options: ScanOptions,
        control: ScanControl,
        progress: (ScanProgress) -> Void
    ) throws -> ScanTree {
        let started = ContinuousClock.now
        let rootPath = try PathTools.canonical(root)
        var nodes: [ScanTree.Node] = []
        var names: [UInt8] = []
        var openDirectories: [Int] = []
        var seenLinks = Set<UInt64>()
        var summary = ScanSummary()
        var ticks = 0
        var lastReport = started
        try control.checkpoint()

        try DirectoryWalker.walk(root: rootPath, crossVolumes: options.crossVolumes) { entry in
            ticks += 1
            if ticks & 0xFF == 0 {
                try control.checkpoint()
                if options.gentle, ticks & 0xFFF == 0 { usleep(4_000) }
                let now = ContinuousClock.now
                if now - lastReport > .milliseconds(100) {
                    lastReport = now
                    progress(ScanProgress(items: nodes.count, allocatedBytes: summary.allocatedBytes))
                }
            }

            if entry.event == .directoryEnd {
                // A folder's totals are complete now, so hand them to its parent.
                guard let finished = openDirectories.popLast(), let parent = openDirectories.last else { return .proceed }
                nodes[parent].logical += nodes[finished].logical
                nodes[parent].allocated += nodes[finished].allocated
                return .proceed
            }

            // fts reports an unreadable folder twice: first as a folder, then as an error.
            if entry.event == .inaccessible, let open = openDirectories.last,
               openDirectories.count == entry.level + 1 {
                openDirectories.removeLast()
                nodes[open].flags.insert(.inaccessible)
                summary.inaccessible += 1
                if let parent = openDirectories.last {
                    nodes[parent].logical += nodes[open].logical
                    nodes[parent].allocated += nodes[open].allocated
                }
                return .proceed
            }

            let status = FileSnapshot(entry.status)
            var flags: ScanTree.Flags = []
            var logical = status.logicalSize
            var allocated = status.allocatedSize
            let index = nodes.count
            let parent = openDirectories.last

            if let parent, !nodes[parent].flags.isDisjoint(with: [.package, .insidePackage]) {
                flags.insert(.insidePackage)
            }

            var action = DirectoryWalker.Action.proceed
            switch entry.event {
            case .directory, .cloudOnlyDirectory:
                flags.insert(.directory)
                logical = 0
                summary.directories += 1
                if PackageTypes.isPackage(nameBytes: entry.nameBytes) { flags.insert(.package) }
                if entry.event == .cloudOnlyDirectory {
                    flags.insert(.cloudOnly)
                    summary.cloudOnly += 1
                } else if !options.excludedPaths.isEmpty, options.excludedPaths.contains(entry.path) {
                    flags.insert(.skipped)
                    summary.skipped += 1
                    action = .skipDescendants
                }
            case .symlink:
                flags.insert(.symlink)
                summary.symlinks += 1
            case .inaccessible:
                flags.insert(.inaccessible)
                logical = 0
                allocated = 0
                summary.inaccessible += 1
            default:
                summary.files += 1
                if status.isDataless {
                    flags.insert(.cloudOnly)
                    summary.cloudOnly += 1
                }
                if status.linkCount > 1, !seenLinks.insert(status.inode).inserted {
                    flags.insert(.repeatedHardLink)
                    logical = 0
                    allocated = 0
                }
            }

            let nameBytes = entry.nameBytes
            nodes.append(ScanTree.Node(
                logical: logical,
                allocated: allocated,
                inode: status.inode,
                nameOffset: UInt32(clamping: names.count),
                parent: ScanTree.Index(parent ?? -1),
                firstChild: -1,
                nextSibling: parent.map { nodes[$0].firstChild } ?? -1,
                modified: UInt32(clamping: status.modifiedSeconds),
                nameLength: UInt16(clamping: nameBytes.count),
                flags: flags
            ))
            names.append(contentsOf: nameBytes)
            summary.logicalBytes += logical
            summary.allocatedBytes += allocated
            if let parent { nodes[parent].firstChild = ScanTree.Index(index) }

            // fts always sends a matching end event for folders, even skipped ones.
            if flags.contains(.directory) {
                openDirectories.append(index)
            } else if let parent {
                nodes[parent].logical += logical
                nodes[parent].allocated += allocated
            }
            return action
        }

        let elapsed = ContinuousClock.now - started
        summary.duration = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        progress(ScanProgress(items: nodes.count, allocatedBytes: summary.allocatedBytes))
        return ScanTree(rootPath: rootPath, summary: summary, nodes: nodes, names: names)
    }
}

enum PackageTypes {
    static let extensions: Set<String> = [
        "app", "framework", "bundle", "plugin", "kext", "appex", "xcarchive", "xcodeproj", "xcworkspace",
        "photoslibrary", "photolibrary", "aplibrary", "musiclibrary", "tvlibrary", "imovielibrary",
        "fcpbundle", "logicx", "band", "rtfd", "pages", "numbers", "key", "sparsebundle", "vmwarevm",
        "pvm", "utm", "lrdata", "lrlibrary",
    ]

    static func isPackage(nameBytes: UnsafeBufferPointer<UInt8>) -> Bool {
        guard let dot = nameBytes.lastIndex(of: UInt8(ascii: ".")), dot > 0, nameBytes.count - dot <= 15 else { return false }
        let suffix = String(decoding: nameBytes[(dot + 1)...], as: UTF8.self)
        return extensions.contains(suffix.lowercased())
    }
}
