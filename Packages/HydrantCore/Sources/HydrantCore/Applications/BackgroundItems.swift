import Foundation

/// A launchd job description found on disk. For information only.
public struct BackgroundItem: Identifiable, Sendable, Hashable {
    public enum Scope: String, Sendable, CaseIterable {
        /// Started for this user, from `~/Library/LaunchAgents`.
        case user
        /// Started for every user, from `/Library/LaunchAgents`.
        case everyone
        /// Started by the system with its own rights, from `/Library/LaunchDaemons`.
        case system
    }

    public var id: String { path }
    public let path: String
    public let label: String
    public let scope: Scope
    /// Only the program. Arguments are ignored: they may hold private values.
    public let program: String?
    public let startsAutomatically: Bool
    /// True only when the program is certainly absent, not when it cannot be checked.
    public let programIsMissing: Bool
}

public enum BackgroundItems {
    public static func folders(home: String) -> [(String, BackgroundItem.Scope)] {
        [(home + "/Library/LaunchAgents", .user), ("/Library/LaunchAgents", .everyone), ("/Library/LaunchDaemons", .system)]
    }

    public static func find(in folders: [(String, BackgroundItem.Scope)]) -> [BackgroundItem] {
        folders.flatMap { folder, scope in
            ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted().compactMap { name in
                name.hasSuffix(".plist") ? read(folder + "/" + name, scope) : nil
            }
        }
    }

    private static func read(_ path: String, _ scope: BackgroundItem.Scope) -> BackgroundItem? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        let program = plist["Program"] as? String ?? (plist["ProgramArguments"] as? [String])?.first
        var isMissing = false
        if let program, program.hasPrefix("/") {
            do { _ = try FileSnapshot(path: program) } catch { isMissing = (error as? POSIXFailure)?.code == ENOENT }
        }
        let keepAlive = plist["KeepAlive"]
        return BackgroundItem(
            path: path, label: plist["Label"] as? String ?? ((path as NSString).lastPathComponent as NSString).deletingPathExtension,
            scope: scope, program: program,
            startsAutomatically: plist["RunAtLoad"] as? Bool == true || keepAlive as? Bool == true || keepAlive is [String: Any],
            programIsMissing: isMissing)
    }
}
