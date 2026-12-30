import Darwin

/// Depth-first, read-only traversal built on `fts(3)`.
///
/// Symbolic links are reported, never followed. Other volumes are not entered unless
/// asked. Cloud-only folders are not opened, so nothing is ever downloaded.
enum DirectoryWalker {
    enum Event { case directory, directoryEnd, file, symlink, other, inaccessible, cloudOnlyDirectory }
    enum Action { case proceed, skipDescendants, stop }

    struct Entry {
        let event: Event
        let level: Int
        let nameLength: Int
        let pathPointer: UnsafePointer<CChar>
        let pathLength: Int
        let status: stat

        var path: String { String(cString: pathPointer) }
        var nameBytes: UnsafeBufferPointer<UInt8> {
            let start = UnsafeRawPointer(pathPointer).advanced(by: pathLength - nameLength)
            return UnsafeBufferPointer(start: start.assumingMemoryBound(to: UInt8.self), count: nameLength)
        }
        var name: String { String(decoding: nameBytes, as: UTF8.self) }
    }

    static func walk(root: String, crossVolumes: Bool = false, _ body: (Entry) throws -> Action) throws {
        // Belt and braces: ask the kernel not to materialise cloud files for this thread.
        let previous = getiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD)
        _ = setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD, IOPOL_MATERIALIZE_DATALESS_FILES_OFF)
        defer {
            if previous >= 0 {
                _ = setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD, previous)
            }
        }

        guard let rootPointer = strdup(root) else { throw POSIXFailure(ENOMEM) }
        defer { free(rootPointer) }
        var arguments: [UnsafeMutablePointer<CChar>?] = [rootPointer, nil]
        let options = FTS_PHYSICAL | FTS_NOCHDIR | (crossVolumes ? 0 : FTS_XDEV)
        guard let stream = fts_open(&arguments, options, nil) else { throw POSIXFailure(errno) }
        defer { fts_close(stream) }

        while true {
            errno = 0
            guard let node = fts_read(stream) else {
                if errno != 0 { throw POSIXFailure(errno) }
                return
            }
            let info = Int32(node.pointee.fts_info)
            var status = stat()
            if info != FTS_NS, let pointer = node.pointee.fts_statp { status = pointer.pointee }

            let event: Event
            switch info {
            case FTS_D: event = status.st_flags & FileFlag.dataless != 0 ? .cloudOnlyDirectory : .directory
            case FTS_DP: event = .directoryEnd
            case FTS_F: event = .file
            case FTS_SL, FTS_SLNONE: event = .symlink
            case FTS_DNR, FTS_ERR, FTS_NS, FTS_DC: event = .inaccessible
            default: event = .other
            }
            if event == .inaccessible, node.pointee.fts_level == 0 {
                throw POSIXFailure(node.pointee.fts_errno)
            }

            let entry = Entry(
                event: event,
                level: Int(node.pointee.fts_level),
                nameLength: Int(node.pointee.fts_namelen),
                pathPointer: UnsafePointer(node.pointee.fts_path),
                pathLength: Int(node.pointee.fts_pathlen),
                status: status
            )
            let action = try body(entry)
            if action == .stop { return }
            if action == .skipDescendants || event == .cloudOnlyDirectory {
                fts_set(stream, node, FTS_SKIP)
            }
        }
    }
}
