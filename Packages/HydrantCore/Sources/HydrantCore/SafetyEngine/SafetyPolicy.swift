import Foundation

public enum RiskLevel: Int, Sendable, Codable, Comparable, CaseIterable {
    case low, review, expert, protected
    public static func < (a: RiskLevel, b: RiskLevel) -> Bool { a.rawValue < b.rawValue }
}

/// Why the app refuses to touch an item.
public enum SafetyDenial: String, Error, Sendable, Codable, CaseIterable {
    case malformedPath, outsideAuthorizedFolders, systemLocation, otherUser, standardFolder
    case protectedLibrary, hiddenConfiguration, credentials, personalLibrary, sourceControl, database
    case containsProtectedItems, symbolicLinkInPath, notFound, changedSinceScan, notOwned, locked
    case cloudItem, applicationRunning, otherVolume, unsupportedType, survivorMissing, survivorDiffers
    case trashMismatch, permissionDenied, destinationOccupied
    case systemApplication, systemExtension, bundleMismatch, userDocuments, applicationStillInstalled
}

/// What the user is doing. Places closed to a general cleanup open up only for the one app
/// named here, and only at the exact locations its bundle identifier gives.
public enum CleanupPurpose: Sendable, Hashable, Codable {
    case general
    /// The app bundle itself.
    case application(bundleID: String)
    /// Settings, caches and data named exactly after the app's bundle identifier.
    case applicationData(bundleID: String)
}

/// Decides from a path alone whether an item may ever be moved. Pure and deterministic.
///
/// It works as an allow list: the item must be inside a folder the user granted, and
/// `~/Library` and hidden folders are closed except for the places listed here.
/// Anything ambiguous is refused.
public struct SafetyPolicy: Sendable {
    /// A folder whose contents software recreates on its own.
    struct Regenerable: Sendable {
        let path: String
        /// Whether the folder itself may go, or only what is inside it.
        let removable: Bool
        init(_ path: String, removable: Bool = false) { self.path = path; self.removable = removable }
    }

    static let regenerable: [Regenerable] = [
        .init("Library/Caches"),
        .init("Library/Logs"),
        .init("Library/Developer/Xcode/DerivedData"),
        .init("Library/Developer/Xcode/iOS DeviceSupport"),
        .init("Library/Developer/Xcode/watchOS DeviceSupport"),
        .init("Library/Developer/CoreSimulator/Caches"),
        .init("Library/Application Support/Adobe/Common/Media Cache Files"),
        .init("Library/Application Support/Adobe/Common/Media Cache"),
        .init("Library/Application Support/Code/Cache", removable: true),
        .init("Library/Application Support/Code/CachedData", removable: true),
        .init("Library/Application Support/Code/Code Cache", removable: true),
        .init("Library/Application Support/Code/GPUCache", removable: true),
        .init("Library/Application Support/Cursor/Cache", removable: true),
        .init("Library/Application Support/Cursor/CachedData", removable: true),
        .init("Library/Application Support/Cursor/Code Cache", removable: true),
        .init("Library/Application Support/Cursor/GPUCache", removable: true),
        .init("Library/pnpm/store", removable: true),
        .init(".npm/_cacache", removable: true),
        .init(".cache/uv", removable: true),
        .init(".cache/pip", removable: true),
        .init(".bun/install/cache", removable: true),
        .init(".cargo/registry/cache", removable: true),
        .init(".gradle/caches", removable: true),
        .init(".m2/repository", removable: true),
    ]

    /// Closed areas where the user may remove whole items they made or downloaded.
    static let openedForReview = [
        "Library/Developer/Xcode/Archives",
        ".cache/huggingface/hub",
        ".lmstudio/models",
        ".cache/lm-studio/models",
    ]

    static let systemRoots = [
        "/System", "/bin", "/sbin", "/usr", "/private", "/etc", "/var", "/tmp", "/Library",
        "/Applications", "/opt", "/cores", "/dev", "/Network",
    ]

    static let standardHomeFolders: Set<String> = [
        "applications", "desktop", "documents", "downloads", "library", "movies", "music",
        "pictures", "public", "sites",
    ]

    /// System-managed entries in `~/Library/Caches`, beyond every `com.apple.*`.
    static let systemCacheNames: Set<String> = [
        "cloudkit", "familycircle", "familycircled", "geoservices", "passkit", "gamekit",
        "askpermissiond", "ckkeyrolling", "tailspinsymbolication", "diagnosticreports",
    ]

    static let credentialNames: Set<String> = [
        ".ssh", ".gnupg", ".aws", ".azure", ".kube", ".netrc", ".git-credentials", ".pypirc",
        "keychains", "cookies", "login data", "key4.db", "logins.json", "cookies.sqlite",
        "id_rsa", "id_ed25519", "id_ecdsa", "stored_tokens",
    ]
    static let credentialExtensions: Set<String> = ["keychain", "keychain-db", "p12", "pfx", "pem", "kdbx", "ppk"]
    static let libraryExtensions: Set<String> = [
        "photoslibrary", "photolibrary", "aplibrary", "musiclibrary", "tvlibrary", "imovielibrary",
        "fcpbundle", "lrcat", "lrlibrary", "backupdb", "sparsebundle", "logicx", "band",
    ]
    static let databaseExtensions: Set<String> = ["sqlite", "sqlite3", "db", "realm", "mdb", "accdb"]
    static let sourceControlNames: Set<String> = [".git", ".hg", ".svn"]

    public let home: String
    public let authorizedRoots: [String]
    let applicationFolders: [String]
    private let homeKey: String
    private let rootKeys: [String]
    private let systemExceptionKeys: [String]

    public init(home: String = PathTools.realHome, authorizedRoots: [String]) {
        self.init(home: home, authorizedRoots: authorizedRoots, systemExceptions: [])
    }

    /// `systemExceptions` lets tests place their fixtures in the temporary folder.
    init(home: String, authorizedRoots: [String], systemExceptions: [String], applicationFolders: [String]? = nil) {
        self.applicationFolders = applicationFolders ?? ["/Applications", home + "/Applications"]
        self.home = home
        self.authorizedRoots = authorizedRoots
        homeKey = PathTools.key(home)
        rootKeys = authorizedRoots.map(PathTools.key)
        systemExceptionKeys = systemExceptions.map(PathTools.key)
    }

    /// Returns nil when the path is acceptable.
    public func denial(for path: String, purpose: CleanupPurpose = .general) -> SafetyDenial? {
        guard path.hasPrefix("/"), path.count > 1, !path.utf8.contains(0) else { return .malformedPath }
        let components = path.dropFirst().split(separator: "/", omittingEmptySubsequences: false)
        guard !components.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else { return .malformedPath }
        switch purpose {
        case .general: break
        case .application(let id): return applicationDenial(path, bundleID: id)
        case .applicationData(let id): return applicationDataDenial(path, bundleID: id)
        }

        let key = PathTools.key(path)
        if !systemExceptionKeys.contains(where: { PathTools.isInside(key, $0) }),
           Self.systemRoots.contains(where: { PathTools.isInsideOrEqual(key, PathTools.key($0)) }) {
            return .systemLocation
        }
        guard rootKeys.contains(where: { PathTools.isInside(key, $0) }) else { return .outsideAuthorizedFolders }

        let insideHome = PathTools.isInside(key, homeKey)
        if !insideHome {
            if PathTools.isInsideOrEqual(key, "/users") || PathTools.isInside(homeKey, key) { return .otherUser }
            // The top folder of an external disk is the disk itself.
            if key.hasPrefix("/volumes/"), components.count < 3 { return .systemLocation }
        }

        let names = PathTools.key(path).split(separator: "/").map(String.init)
        if let denial = Self.alwaysProtected(names) { return denial }
        if insideHome {
            let relative = String(key.dropFirst(homeKey.count + 1))
            if let denial = homeDenial(relative) { return denial }
        }
        return isRegenerable(path) ? nil : Self.protectedOutsideCaches(names)
    }

    /// Only an app directly inside an applications folder, or one folder below it.
    private func applicationDenial(_ path: String, bundleID: String) -> SafetyDenial? {
        guard BundleID.isValid(bundleID) else { return .bundleMismatch }
        guard !BundleID.isSystem(bundleID) else { return .systemApplication }
        let key = PathTools.key(path)
        guard key.hasSuffix(".app"), let folder = applicationFolders.map(PathTools.key).first(where: { PathTools.isInside(key, $0) }),
              key.dropFirst(folder.count + 1).split(separator: "/").count <= 2,
              !(key as NSString).deletingLastPathComponent.contains(".app") else { return .systemLocation }
        return rootKeys.contains { PathTools.isInside(key, $0) } ? nil : .outsideAuthorizedFolders
    }

    private func applicationDataDenial(_ path: String, bundleID: String) -> SafetyDenial? {
        guard BundleID.isValid(bundleID) else { return .bundleMismatch }
        guard !BundleID.isSystem(bundleID) else { return .systemApplication }
        let key = PathTools.key(path)
        guard AppDataPlace.all.contains(where: { $0.matches(key, home: homeKey, bundleID: bundleID) }) else { return .protectedLibrary }
        return rootKeys.contains { PathTools.isInside(key, $0) } ? nil : .outsideAuthorizedFolders
    }

    /// Names that are refused wherever they appear, caches included.
    static func alwaysProtected(_ names: [String]) -> SafetyDenial? {
        for name in names {
            let suffix = (name as NSString).pathExtension
            if credentialNames.contains(name) || credentialExtensions.contains(suffix) { return .credentials }
            if libraryExtensions.contains(suffix) { return .personalLibrary }
        }
        return nil
    }

    /// Names that are refused except in folders known to be regenerable.
    static func protectedOutsideCaches(_ names: [String]) -> SafetyDenial? {
        for name in names {
            if sourceControlNames.contains(name) { return .sourceControl }
            if name == ".env" || name.hasPrefix(".env.") { return .credentials }
            if databaseExtensions.contains((name as NSString).pathExtension) { return .database }
        }
        return nil
    }

    private func homeDenial(_ relative: String) -> SafetyDenial? {
        let first = relative.split(separator: "/").first.map(String.init) ?? ""
        if Self.standardHomeFolders.contains(relative) { return .standardFolder }
        guard first == "library" || first.hasPrefix(".") else { return nil }

        for area in Self.regenerable {
            let areaKey = PathTools.key(area.path)
            if relative == areaKey { return area.removable ? nil : .protectedLibrary }
            guard PathTools.isInside(relative, areaKey) else { continue }
            if areaKey == "library/caches" {
                let owner = relative.dropFirst(areaKey.count + 1).split(separator: "/").first.map(String.init) ?? ""
                if owner.hasPrefix("com.apple.") || Self.systemCacheNames.contains(owner) { return .protectedLibrary }
            }
            return nil
        }
        if Self.openedForReview.contains(where: { PathTools.isInside(relative, PathTools.key($0)) }) { return nil }
        return first == "library" ? .protectedLibrary : .hiddenConfiguration
    }

    func isRegenerable(_ path: String) -> Bool {
        let key = PathTools.key(path)
        return Self.regenerable.contains { PathTools.isInsideOrEqual(key, homeKey + "/" + PathTools.key($0.path)) }
    }

    /// Folders a scan never enters, so that private data is not even listed.
    public static func privateFolders(home: String) -> Set<String> {
        Set([
            "Library/Keychains", "Library/Messages", "Library/Mail", "Library/Safari", "Library/Cookies",
            "Library/Accounts", "Library/Calendars", "Library/HomeKit", "Library/Health", "Library/Passes",
            "Library/Application Support/AddressBook", "Library/Application Support/CallHistoryDB",
            "Library/Application Support/com.apple.TCC", "Library/Containers/com.apple.mail",
            "Library/Containers/com.apple.MobileSMS", "Library/Containers/com.apple.Notes",
            "Library/Group Containers/group.com.apple.notes", ".ssh", ".gnupg", ".aws", ".azure", ".kube",
        ].map { home + "/" + $0 })
    }
}
