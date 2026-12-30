import Foundation

/// Bundle identifiers are the only evidence accepted to link a file to an app.
enum BundleID {
    static func isValid(_ id: String) -> Bool {
        let parts = id.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count >= 2 && id.utf8.count <= 155 && parts.allSatisfy { part in
            !part.isEmpty && part.utf8.allSatisfy {
                (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
            }
        }
    }

    static func isSystem(_ id: String) -> Bool {
        let id = id.lowercased()
        return ["com.apple", "org.cups", "com.openssh", "group", "systemgroup"].contains { id == $0 || id.hasPrefix($0 + ".") }
    }

    /// `com.example` for `com.example.app.helper`.
    static func vendor(_ id: String) -> String {
        id.lowercased().split(separator: ".").prefix(2).joined(separator: ".")
    }
}

/// A place in `~/Library` where macOS names items after the bundle identifier of their app.
/// Source: File System Programming Guide and App Sandbox documentation by Apple.
public struct AppDataPlace: Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case cache, logs, state, settings, data
    }

    let folder: String
    let suffix: String
    let kind: Kind
    /// Settings tied to one Mac carry its identifier between the bundle identifier and the suffix.
    var allowsHostID = false

    static let all: [AppDataPlace] = [
        .init(folder: "Library/Caches", suffix: "", kind: .cache),
        .init(folder: "Library/Logs", suffix: "", kind: .logs),
        .init(folder: "Library/Saved Application State", suffix: ".savedState", kind: .state),
        .init(folder: "Library/HTTPStorages", suffix: "", kind: .state),
        .init(folder: "Library/Preferences", suffix: ".plist", kind: .settings),
        .init(folder: "Library/Preferences/ByHost", suffix: ".plist", kind: .settings, allowsHostID: true),
        .init(folder: "Library/Application Scripts", suffix: "", kind: .data),
        .init(folder: "Library/Application Support", suffix: "", kind: .data),
        .init(folder: "Library/WebKit", suffix: "", kind: .data),
        .init(folder: "Library/Containers", suffix: "", kind: .data),
    ]

    /// The bundle identifier an item in this place is named after.
    func bundleID(fromName name: String) -> String? {
        guard name.lowercased().hasSuffix(suffix.lowercased()) else { return nil }
        var id = String(name.dropLast(suffix.count))
        if allowsHostID {
            let parts = id.split(separator: ".")
            guard let host = parts.last, UUID(uuidString: String(host)) != nil else { return nil }
            id = parts.dropLast().joined(separator: ".")
        }
        return BundleID.isValid(id) ? id : nil
    }

    func matches(_ key: String, home homeKey: String, bundleID: String) -> Bool {
        let parent = (key as NSString).deletingLastPathComponent
        guard parent == homeKey + "/" + PathTools.key(folder) else { return false }
        return self.bundleID(fromName: (key as NSString).lastPathComponent) == bundleID.lowercased()
    }
}
