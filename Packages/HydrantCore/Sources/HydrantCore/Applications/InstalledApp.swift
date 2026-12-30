import Foundation
import Security

public struct InstalledApp: Identifiable, Sendable, Hashable {
    public enum Architecture: String, Sendable, Hashable, CaseIterable { case arm64, intel64, intel32 }

    public var id: String { path }
    public let path: String
    public let name: String
    public let bundleID: String?
    public let version: String?
    public let architectures: Set<Architecture>
    public let snapshot: FileSnapshot
    public let bytes: Int64
    public let isFromAppStore: Bool
    /// Its removal needs the app itself or the developer's uninstaller.
    public let hasSystemExtension: Bool
    /// Installs helpers with administrator rights, which would stay behind.
    public let hasPrivilegedHelper: Bool
    /// Shared with other apps by the same developer.
    public let groups: [String]
    /// An app called "Uninstall…" next to this one.
    public let uninstallerPath: String?

    public var isSystem: Bool { bundleID.map(BundleID.isSystem) ?? false }
    /// Installer packages and the App Store leave apps in the hands of the system.
    public var belongsToUser: Bool { snapshot.owner == getuid() }
    public var runsNatively: Bool { architectures.contains(.arm64) }

    /// The plan item for the bundle itself. The Safety Engine still has the last word.
    public var cleanupItem: CleanupItem? {
        guard let bundleID, !isSystem, belongsToUser else { return nil }
        return CleanupItem(path: path, snapshot: snapshot, estimatedBytes: bytes, risk: .review,
                           reason: "reason.application", consequence: "consequence.application",
                           ownerBundleID: bundleID, purpose: .application(bundleID: bundleID))
    }
}

/// Reads what an app says about itself. Never launches or loads it.
enum AppInspector {
    static func bundleIdentifier(at path: String) -> String? { info(at: path)?["CFBundleIdentifier"] as? String }

    private static func info(at path: String) -> [String: Any]? {
        // iPhone and iPad apps keep the real bundle behind a link.
        for candidate in [path + "/Contents/Info.plist", path + "/WrappedBundle/Info.plist"] {
            if let data = try? Data(contentsOf: URL(fileURLWithPath: candidate)),
               let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] { return plist }
        }
        return nil
    }

    static func inspect(_ path: String, control: ScanControl) throws -> InstalledApp? {
        guard let info = info(at: path), let snapshot = try? FileSnapshot(path: path), snapshot.kind == .directory else { return nil }
        let bytes = try? TreeScanner.scanSynchronously(root: path, options: ScanOptions(), control: control, progress: { _ in })
            .summary.allocatedBytes
        try control.checkpoint()
        let exists = { (inner: String) in (try? FileSnapshot(path: path + "/" + inner)) != nil }
        let executable = (info["CFBundleExecutable"] as? String).map {
            exists("WrappedBundle") ? path + "/WrappedBundle/" + $0 : path + "/Contents/MacOS/" + $0
        }
        return InstalledApp(
            path: path,
            name: ((path as NSString).lastPathComponent as NSString).deletingPathExtension,
            bundleID: info["CFBundleIdentifier"] as? String,
            version: info["CFBundleShortVersionString"] as? String ?? info["CFBundleVersion"] as? String,
            architectures: executable.map(architectures) ?? [],
            snapshot: snapshot,
            bytes: bytes ?? 0,
            isFromAppStore: exists("Contents/_MASReceipt/receipt") || exists("Wrapper/iTunesMetadata.plist"),
            hasSystemExtension: exists("Contents/Library/SystemExtensions"),
            hasPrivilegedHelper: exists("Contents/Library/LaunchServices") || exists("Contents/Library/LaunchDaemons"),
            groups: groups(path),
            uninstallerPath: uninstaller(near: path))
    }

    /// From the first bytes of the executable, as <mach-o/fat.h> and <mach-o/loader.h> describe them.
    static func architectures(ofExecutable path: String) -> Set<InstalledApp.Architecture> {
        guard let handle = try? FileHandle(forReadingFrom: URL(fileURLWithPath: path)) else { return [] }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 4096), data.count >= 8 else { return [] }
        let bytes = [UInt8](data)
        func word(_ offset: Int, bigEndian: Bool) -> UInt32 {
            guard offset + 4 <= bytes.count else { return 0 }
            let parts = bytes[offset..<offset + 4].map(UInt32.init)
            return bigEndian ? parts[parts.startIndex] << 24 | parts[parts.startIndex + 1] << 16 | parts[parts.startIndex + 2] << 8 | parts[parts.startIndex + 3]
                : parts[parts.startIndex + 3] << 24 | parts[parts.startIndex + 2] << 16 | parts[parts.startIndex + 1] << 8 | parts[parts.startIndex]
        }
        func known(_ cpu: UInt32) -> InstalledApp.Architecture? {
            switch cpu {
            case 0x0100_000C: .arm64
            case 0x0100_0007: .intel64
            case 0x0000_0007: .intel32
            default: nil
            }
        }
        switch word(0, bigEndian: true) {
        case 0xCAFE_BABE, 0xCAFE_BABF:
            let stride = word(0, bigEndian: true) == 0xCAFE_BABE ? 20 : 32
            let count = min(Int(word(4, bigEndian: true)), 16)
            return Set((0..<count).compactMap { known(word(8 + $0 * stride, bigEndian: true)) })
        case 0xCFFA_EDFE, 0xCEFA_EDFE:
            return Set([known(word(4, bigEndian: false))].compactMap { $0 })
        default:
            return []
        }
    }

    /// App groups from the signature. Reads it only: no validation, so nothing goes online.
    private static func groups(_ path: String) -> [String] {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code else { return [] }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSRequirementInformation), &information) == errSecSuccess,
              let entitlements = (information as? [String: Any])?[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        else { return [] }
        return (entitlements["com.apple.security.application-groups"] as? [String] ?? []).filter { !$0.contains("/") }.sorted()
    }

    /// Looks only in a folder dedicated to the app, where a match cannot belong to something else.
    private static func uninstaller(near path: String) -> String? {
        let folder = (path as NSString).deletingLastPathComponent
        guard (folder as NSString).lastPathComponent.lowercased() != "applications" else { return nil }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        return names.sorted().first { $0.lowercased().hasPrefix("uninstall") && $0.hasSuffix(".app") }.map { folder + "/" + $0 }
    }
}

public enum AppCatalog {
    public static let systemFolders = ["/Applications", "/System/Applications"]

    /// Apps directly inside the folders, or one folder below. `progress` gets done and total.
    public static func scan(folders: [String], control: ScanControl = ScanControl(),
                            progress: @escaping @Sendable (Int, Int) -> Void = { _, _ in }) async throws -> [InstalledApp] {
        try await runBlocking(control: control) {
            let paths = bundles(in: folders)
            var apps: [InstalledApp] = []
            for (index, path) in paths.enumerated() {
                try control.checkpoint()
                progress(index, paths.count)
                if let app = try AppInspector.inspect(path, control: control) { apps.append(app) }
            }
            return apps
        }
    }

    /// Identifiers only, without measuring anything. Fails if a folder exists but cannot be read:
    /// a partial list would make the files of installed apps look like leftovers.
    public static func identifiers(folders: [String]) async throws -> Set<String> {
        try await runBlocking(control: ScanControl()) {
            for folder in folders {
                guard let stream = opendir(folder) else {
                    if errno == ENOENT { continue }
                    throw SafetyDenial.permissionDenied
                }
                closedir(stream)
            }
            return Set(bundles(in: folders).compactMap(AppInspector.bundleIdentifier))
        }
    }

    static func bundles(in folders: [String]) -> [String] {
        func list(_ folder: String, depth: Int) -> [String] {
            ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted().flatMap { name -> [String] in
                let path = folder + "/" + name
                guard !name.hasPrefix("."), let snapshot = try? FileSnapshot(path: path), snapshot.kind == .directory else { return [] }
                if name.lowercased().hasSuffix(".app") { return [path] }
                return depth > 0 && !name.contains(".") ? list(path, depth: depth - 1) : []
            }
        }
        return folders.flatMap { list($0, depth: 1) }
    }
}
