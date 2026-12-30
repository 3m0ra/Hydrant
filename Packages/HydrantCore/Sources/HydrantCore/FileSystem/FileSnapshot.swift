import Darwin
import Foundation

/// What `lstat` said about an item at one instant. Used to prove that the item about
/// to be moved is still the one the user reviewed.
public struct FileSnapshot: Hashable, Sendable, Codable {
    public enum Kind: String, Sendable, Codable { case file, directory, symlink, other }

    public let device: Int32
    public let inode: UInt64
    public let kind: Kind
    public let logicalSize: Int64
    public let allocatedSize: Int64
    public let modifiedSeconds: Int64
    public let modifiedNanoseconds: Int64
    public let linkCount: UInt16
    public let owner: UInt32
    public let flags: UInt32

    init(_ s: stat) {
        device = s.st_dev
        inode = s.st_ino
        switch s.st_mode & S_IFMT {
        case S_IFREG: kind = .file
        case S_IFDIR: kind = .directory
        case S_IFLNK: kind = .symlink
        default: kind = .other
        }
        logicalSize = Int64(s.st_size)
        allocatedSize = Int64(s.st_blocks) * 512
        modifiedSeconds = Int64(s.st_mtimespec.tv_sec)
        modifiedNanoseconds = Int64(s.st_mtimespec.tv_nsec)
        linkCount = s.st_nlink
        owner = s.st_uid
        flags = s.st_flags
    }

    /// Never follows a symbolic link in the last component.
    public init(path: String) throws {
        var s = stat()
        guard lstat(path, &s) == 0 else { throw POSIXFailure(errno) }
        self.init(s)
    }

    public var modificationDate: Date { Date(timeIntervalSince1970: TimeInterval(modifiedSeconds)) }

    /// Content lives only in the cloud; reading it would trigger a download.
    public var isDataless: Bool { flags & FileFlag.dataless != 0 }

    /// Locked in Finder, or protected by the system.
    public var isLocked: Bool { flags & (FileFlag.userImmutable | FileFlag.systemImmutable | FileFlag.restricted) != 0 }

    public func isSameObject(as other: FileSnapshot) -> Bool {
        device == other.device && inode == other.inode && kind == other.kind
    }

    public func isUnchanged(since other: FileSnapshot) -> Bool {
        isSameObject(as: other)
            && logicalSize == other.logicalSize
            && modifiedSeconds == other.modifiedSeconds
            && modifiedNanoseconds == other.modifiedNanoseconds
    }
}

/// Values from <sys/stat.h>, spelled out because Swift does not import all of them.
enum FileFlag {
    static let userImmutable: UInt32 = 0x0000_0002
    static let systemImmutable: UInt32 = 0x0002_0000
    static let restricted: UInt32 = 0x0008_0000
    static let dataless: UInt32 = 0x4000_0000
}

public struct POSIXFailure: Error, Equatable, Sendable, LocalizedError {
    public let code: Int32
    init(_ code: Int32) { self.code = code }
    public var errorDescription: String? { String(cString: strerror(code)) }
}

public enum PathTools {
    /// Resolves every symbolic link. Scan roots go through this once, so that all
    /// paths derived from them are canonical.
    public static func canonical(_ path: String) throws -> String {
        guard let resolved = realpath(path, nil) else { throw POSIXFailure(errno) }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Key for comparing paths the way a case-insensitive APFS volume does.
    static func key(_ path: String) -> String {
        path.precomposedStringWithCanonicalMapping.lowercased()
    }

    static func isInside(_ key: String, _ rootKey: String) -> Bool {
        rootKey == "/" ? key != "/" : key.hasPrefix(rootKey + "/")
    }

    static func isInsideOrEqual(_ key: String, _ rootKey: String) -> Bool {
        key == rootKey || isInside(key, rootKey)
    }

    /// The real home folder. Inside the App Sandbox `NSHomeDirectory()` is the container.
    public static var realHome: String {
        #if DEBUG
        // Lets screenshots and trials use a synthetic home. Release builds ignore it.
        if let fake = getenv("HYDRANT_TEST_HOME") { return String(cString: fake) }
        #endif
        guard let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir else { return NSHomeDirectory() }
        return String(cString: dir)
    }
}
