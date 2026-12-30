import Darwin
import Foundation

/// Tells whether the app that owns an item is open. The app target supplies the real one.
public protocol RunningApplicationsProviding: Sendable {
    func isRunning(bundleIdentifier: String) -> Bool
}

/// The only gateway to changes on disk. `Scripts/lint.sh` fails if any other file calls
/// an API that moves or deletes user files.
struct SafetyEngine: Sendable {
    let policy: SafetyPolicy
    let runningApplications: any RunningApplicationsProviding
    let trash: any TrashMoving

    /// Every check that can be made without changing anything. Also used for dry runs.
    func verify(_ item: CleanupItem, control: ScanControl) throws {
        if let denial = policy.denial(for: item.path, purpose: item.purpose) { throw denial }
        if let owner = item.ownerBundleID, runningApplications.isRunning(bundleIdentifier: owner) {
            throw SafetyDenial.applicationRunning
        }

        let current = try currentSnapshot(of: item.path)
        guard current.isSameObject(as: item.snapshot) else { throw SafetyDenial.changedSinceScan }
        // Caches change all the time, so for regenerable folders identity is enough.
        if !(current.kind == .directory && policy.isRegenerable(item.path)),
           !current.isUnchanged(since: item.snapshot) {
            throw SafetyDenial.changedSinceScan
        }
        guard current.kind == .file || current.kind == .directory else { throw SafetyDenial.unsupportedType }
        guard current.owner == getuid() else { throw SafetyDenial.notOwned }
        guard !current.isLocked else { throw SafetyDenial.locked }
        guard !current.isDataless, !FileManager.default.isUbiquitousItem(at: item.url) else { throw SafetyDenial.cloudItem }

        if case .application(let bundleID) = item.purpose { try verifyBundle(item.path, is: bundleID) }
        if current.kind == .directory {
            try inspectContents(of: item.path, purpose: item.purpose, device: current.device, control: control)
        }
        if let survivor = item.survivor { try verifySurvivor(survivor, matches: item, control: control) }
    }

    /// Verifies again, then moves the item to the Trash and checks what actually moved.
    func moveToTrash(_ item: CleanupItem, control: ScanControl) throws -> RestoreRecord {
        try verify(item, control: control)
        try control.checkpoint()
        // Last look, immediately before the move. The move itself takes a path, so a tiny
        // window remains; the check after the move covers it.
        guard try currentSnapshot(of: item.path).isSameObject(as: item.snapshot) else {
            throw SafetyDenial.changedSinceScan
        }
        let destination = try trash.moveToTrash(item.url)
        guard let moved = try? FileSnapshot(path: destination.path) else {
            // The sandbox may hide the Trash. The move succeeded but cannot be undone from here.
            return RestoreRecord(item: item, trashedPath: nil)
        }
        guard moved.isSameObject(as: item.snapshot) else {
            _ = renamex_np(destination.path, item.path, UInt32(RENAME_EXCL))
            throw SafetyDenial.trashMismatch
        }
        return RestoreRecord(item: item, trashedPath: destination.path)
    }

    /// Puts an item back only if it is the same one and nothing took its place.
    func restore(_ record: RestoreRecord) throws {
        guard let trashedPath = record.trashedPath else { throw SafetyDenial.permissionDenied }
        if let denial = policy.denial(for: record.originalPath, purpose: record.purpose ?? .general) { throw denial }
        let snapshot: FileSnapshot
        do { snapshot = try FileSnapshot(path: trashedPath) } catch { throw Self.translate(error) }
        guard snapshot.isSameObject(as: record.snapshot) else { throw SafetyDenial.changedSinceScan }
        try checkParent(of: record.originalPath)
        // RENAME_EXCL makes the kernel refuse to overwrite anything.
        guard renamex_np(trashedPath, record.originalPath, UInt32(RENAME_EXCL)) == 0 else {
            throw errno == EEXIST ? SafetyDenial.destinationOccupied : Self.translate(POSIXFailure(errno))
        }
    }

    // MARK: - Checks

    private func currentSnapshot(of path: String) throws -> FileSnapshot {
        let (descriptor, name) = try openParent(of: path)
        defer { close(descriptor) }
        var status = stat()
        guard fstatat(descriptor, name, &status, AT_SYMLINK_NOFOLLOW) == 0 else {
            throw Self.translate(POSIXFailure(errno))
        }
        return FileSnapshot(status)
    }

    private func checkParent(of path: String) throws {
        close(try openParent(of: path).0)
    }

    /// Opens the parent folder while refusing symbolic links in every component.
    private func openParent(of path: String) throws -> (Int32, String) {
        let parent = (path as NSString).deletingLastPathComponent
        let descriptor = open(parent, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY)
        guard descriptor >= 0 else {
            throw errno == ELOOP ? SafetyDenial.symbolicLinkInPath : Self.translate(POSIXFailure(errno))
        }
        return (descriptor, (path as NSString).lastPathComponent)
    }

    /// The bundle must still be the app the user chose, and must not leave a system extension behind.
    private func verifyBundle(_ path: String, is bundleID: String) throws {
        guard let found = AppInspector.bundleIdentifier(at: path), found.lowercased() == bundleID.lowercased() else {
            throw SafetyDenial.bundleMismatch
        }
        guard (try? FileSnapshot(path: path + "/Contents/Library/SystemExtensions")) == nil else {
            throw SafetyDenial.systemExtension
        }
    }

    private func inspectContents(of path: String, purpose: CleanupPurpose, device: Int32, control: ScanControl) throws {
        let isBundle = if case .application = purpose { true } else { false }
        let regenerable = policy.isRegenerable(path)
        var ticks = 0
        do {
            try DirectoryWalker.walk(root: path, crossVolumes: true) { entry in
                ticks += 1
                if ticks & 0xFF == 0 { try control.checkpoint() }
                guard entry.event != .directoryEnd, entry.level > 0 else { return .proceed }
                // What cannot be read cannot be judged.
                guard entry.event != .inaccessible else { throw SafetyDenial.containsProtectedItems }
                guard entry.status.st_dev == device else { throw SafetyDenial.otherVolume }
                if entry.status.st_flags & FileFlag.dataless != 0 { throw SafetyDenial.cloudItem }
                let inner = purpose == .general ? "" : PathTools.key(String(entry.path.dropFirst(path.count + 1)))
                // What the developer shipped, certificates included, leaves with the app.
                if isBundle, inner == "contents" || inner.hasPrefix("contents/") { return .proceed }
                // Sandboxed apps keep the documents made by the user here.
                if inner.hasPrefix("data/documents/"), entry.event != .directory {
                    throw SafetyDenial.userDocuments
                }
                let names = [PathTools.key(entry.name)]
                if SafetyPolicy.alwaysProtected(names) != nil
                    || (!regenerable && SafetyPolicy.protectedOutsideCaches(names) != nil) {
                    throw SafetyDenial.containsProtectedItems
                }
                return .proceed
            }
        } catch let failure as POSIXFailure {
            throw Self.translate(failure)
        }
    }

    private func verifySurvivor(_ survivor: Survivor, matches item: CleanupItem, control: ScanControl) throws {
        guard let current = try? FileSnapshot(path: survivor.path) else { throw SafetyDenial.survivorMissing }
        guard current.isUnchanged(since: survivor.snapshot), !current.isDataless,
              !current.isSameObject(as: item.snapshot) else { throw SafetyDenial.survivorDiffers }
        guard try FileComparator.areIdentical(survivor.path, item.path, control: control) else {
            throw SafetyDenial.survivorDiffers
        }
    }

    static func translate(_ error: any Error) -> SafetyDenial {
        if let denial = error as? SafetyDenial { return denial }
        switch (error as? POSIXFailure)?.code {
        case ENOENT, ENOTDIR: return .notFound
        case ELOOP: return .symbolicLinkInPath
        case EXDEV: return .otherVolume
        default: return .permissionDenied
        }
    }
}

protocol TrashMoving: Sendable {
    /// Returns where the item ended up.
    func moveToTrash(_ url: URL) throws -> URL
}

struct SystemTrash: TrashMoving {
    func moveToTrash(_ url: URL) throws -> URL {
        var result: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &result)
        return (result as URL?) ?? url
    }
}
