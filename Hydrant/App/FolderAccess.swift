import AppKit
import HydrantCore
import Observation

/// Folders the user granted, remembered as security-scoped bookmarks.
@MainActor @Observable
final class FolderAccess {
    struct Grant: Identifiable {
        let path: String
        let url: URL
        let bookmark: Data?
        var id: String { path }
    }

    private(set) var grants: [Grant] = []
    /// Remembered folders that macOS could not find again at launch.
    private(set) var unresolved = 0
    private var isPrivate: Bool
    private static let key = "grantedFolders"

    init(isPrivate: Bool) {
        self.isPrivate = isPrivate
        guard !isPrivate else { return }
        for data in UserDefaults.standard.array(forKey: Self.key) as? [Data] ?? [] {
            var isStale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &isStale)
            else { unresolved += 1; continue }
            add(url, bookmark: isStale ? nil : data)
        }
    }

    var paths: [String] { grants.map(\.path) }

    /// Without folders that sit inside another granted folder, so nothing counts twice.
    var distinctPaths: [String] {
        paths.filter { path in !paths.contains { $0 != path && path.hasPrefix($0 == "/" ? "/" : $0 + "/") } }
    }

    var includesHome: Bool {
        paths.contains { PathTools.realHome == $0 || PathTools.realHome.hasPrefix($0 + "/") }
    }

    func covers(_ path: String) -> Bool { paths.contains { path == $0 || path.hasPrefix($0 == "/" ? "/" : $0 + "/") } }

    /// `folder` opens the panel on a folder a section needs; the choice stays with the user.
    func requestFolder(_ folder: String? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.showsHiddenFiles = false
        panel.directoryURL = folder.map { URL(fileURLWithPath: $0) } ?? URL(fileURLWithPath: PathTools.realHome).deletingLastPathComponent()
        panel.prompt = String(localized: "Allow")
        panel.message = folder != nil ? String(localized: "Allow access to the Applications folder, so that Hydrant can move apps to the Trash.")
            : String(localized: "Choose what Hydrant may scan. Your home folder gives the most complete result.")
        guard panel.runModal() == .OK else { return }
        grant(panel.urls)
    }

    func grant(_ urls: [URL]) {
        for url in urls { add(url, bookmark: nil) }
        unresolved = 0
        save()
    }

    func remove(_ grant: Grant) {
        grant.url.stopAccessingSecurityScopedResource()
        grants.removeAll { $0.id == grant.id }
        save()
    }

    func setPrivate(_ value: Bool) {
        isPrivate = value
        save()
    }

    private func add(_ url: URL, bookmark: Data?) {
        _ = url.startAccessingSecurityScopedResource()
        guard let path = try? PathTools.canonical(url.path), !paths.contains(path) else {
            url.stopAccessingSecurityScopedResource()
            return
        }
        let data = bookmark ?? (try? url.bookmarkData(options: .withSecurityScope))
        grants.append(Grant(path: path, url: url, bookmark: data))
    }

    private func save() {
        UserDefaults.standard.set(isPrivate ? [] : grants.compactMap(\.bookmark), forKey: Self.key)
    }
}
