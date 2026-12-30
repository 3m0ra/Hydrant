import Foundation

public enum CleanupSection: String, Sendable, CaseIterable, Identifiable {
    case system, developer, ai, media
    public var id: String { rawValue }
}

/// One documented place to look at. Rules only describe; the Safety Engine decides.
public struct CleanupRule: Sendable, Identifiable {
    public enum Target: Sendable {
        /// The folder itself is the result.
        case folder
        /// Each item directly inside is a result.
        case children
        /// Files directly inside, with one of these extensions.
        case files(Set<String>)
    }

    public let id: String
    public let section: CleanupSection
    /// Relative to the home folder. `*` stands for one whole component.
    public let location: String
    public let target: Target
    public let risk: RiskLevel
    public let minimumAgeDays: Int
    public let ownerBundleID: String?
    /// Shown for information, never offered for removal.
    public let analysisOnly: Bool

    init(_ id: String, _ section: CleanupSection, _ location: String, _ target: Target, _ risk: RiskLevel,
         age: Int = 0, owner: String? = nil, analysisOnly: Bool = false) {
        self.id = id
        self.section = section
        self.location = location
        self.target = target
        self.risk = risk
        minimumAgeDays = age
        ownerBundleID = owner
        self.analysisOnly = analysisOnly
    }

    public static let all: [CleanupRule] = {
        let adobe = "Library/Application Support/Adobe/Common/"
        let browsers: [(String, String, String)] = [
            ("chrome", "Google/Chrome", "com.google.Chrome"),
            ("brave", "BraveSoftware/Brave-Browser", "com.brave.Browser"),
            ("edge", "Microsoft Edge", "com.microsoft.edgemac"),
            ("arc", "Arc/User Data", "company.thebrowser.Browser"),
        ]
        var rules: [CleanupRule] = [
            .init("appCache", .system, "Library/Caches", .children, .review),
            .init("firefoxCache", .system, "Library/Caches/Firefox/Profiles/*/cache2", .folder, .low, owner: "org.mozilla.firefox"),
            .init("logs", .system, "Library/Logs", .files(["log", "txt", "gz", "old"]), .low, age: 30),
            .init("crashReports", .system, "Library/Logs/DiagnosticReports", .files(["ips", "crash", "diag", "spin", "hang"]), .low, age: 30),
            .init("trash", .system, ".Trash", .folder, .review, analysisOnly: true),
            .init("installers", .system, "Downloads", .files(["dmg", "pkg", "mpkg", "xip"]), .review, age: 30),
            .init("oldArchives", .system, "Downloads", .files(["zip", "rar", "7z", "tar", "gz", "tgz"]), .review, age: 90),
            .init("partialDownloads", .system, "Downloads", .files(["crdownload", "part", "partial", "opdownload"]), .review, age: 7),

            .init("derivedData", .developer, "Library/Developer/Xcode/DerivedData", .children, .low, owner: "com.apple.dt.Xcode"),
            .init("archives", .developer, "Library/Developer/Xcode/Archives/*", .children, .expert),
            .init("deviceSupport", .developer, "Library/Developer/Xcode/iOS DeviceSupport", .children, .review),
            .init("deviceSupport", .developer, "Library/Developer/Xcode/watchOS DeviceSupport", .children, .review),
            .init("simulatorCaches", .developer, "Library/Developer/CoreSimulator/Caches", .children, .review, owner: "com.apple.iphonesimulator"),
            .init("simulatorDevices", .developer, "Library/Developer/CoreSimulator/Devices", .folder, .expert, analysisOnly: true),
            .init("npm", .developer, ".npm/_cacache", .folder, .review),
            .init("pnpm", .developer, "Library/pnpm/store", .folder, .expert),
            .init("bun", .developer, ".bun/install/cache", .folder, .review),
            .init("pip", .developer, ".cache/pip", .folder, .review),
            .init("uv", .developer, ".cache/uv", .folder, .review),
            .init("cargo", .developer, ".cargo/registry/cache", .folder, .review),
            .init("gradle", .developer, ".gradle/caches", .folder, .review),
            .init("maven", .developer, ".m2/repository", .folder, .expert),
            .init("docker", .developer, "Library/Containers/com.docker.docker/Data/vms", .folder, .expert, analysisOnly: true),

            .init("vscode", .developer, "Library/Application Support/Code/Cache", .folder, .review, owner: "com.microsoft.VSCode"),
            .init("vscode", .developer, "Library/Application Support/Code/CachedData", .folder, .review, owner: "com.microsoft.VSCode"),
            .init("vscode", .developer, "Library/Application Support/Code/Code Cache", .folder, .review, owner: "com.microsoft.VSCode"),
            .init("vscode", .developer, "Library/Application Support/Code/GPUCache", .folder, .review, owner: "com.microsoft.VSCode"),
            .init("cursor", .developer, "Library/Application Support/Cursor/Cache", .folder, .review, owner: "com.todesktop.230313mzl4w4u92"),
            .init("cursor", .developer, "Library/Application Support/Cursor/CachedData", .folder, .review, owner: "com.todesktop.230313mzl4w4u92"),
            .init("cursor", .developer, "Library/Application Support/Cursor/Code Cache", .folder, .review, owner: "com.todesktop.230313mzl4w4u92"),
            .init("cursor", .developer, "Library/Application Support/Cursor/GPUCache", .folder, .review, owner: "com.todesktop.230313mzl4w4u92"),

            .init("ollama", .ai, ".ollama/models", .folder, .expert, analysisOnly: true),
            .init("huggingface", .ai, ".cache/huggingface/hub", .children, .expert),
            .init("lmstudio", .ai, ".lmstudio/models/*", .children, .expert),
            .init("lmstudio", .ai, ".cache/lm-studio/models/*", .children, .expert),

            .init("comfyui", .ai, "ComfyUI/models/*", .children, .expert),
            .init("comfyui", .ai, "Documents/ComfyUI/models/*", .children, .expert),

            .init("adobeMediaCache", .media, adobe + "Media Cache Files", .children, .review),
            .init("adobeMediaCache", .media, adobe + "Media Cache", .children, .review),
            .init("photosLibrary", .media, "Pictures/Photos Library.photoslibrary", .folder, .protected, analysisOnly: true),
            .init("resolveCache", .media, "Movies/CacheClip", .folder, .expert, analysisOnly: true),
        ]
        for (id, folder, owner) in browsers {
            for name in ["Cache", "Code Cache", "GPUCache"] {
                rules.append(.init(id + "Cache", .system, "Library/Caches/\(folder)/*/\(name)", .folder, .low, owner: owner))
            }
        }
        for (id, folder) in [("homebrew", "Homebrew"), ("yarn", "Yarn"), ("pip", "pip"), ("goBuild", "go-build"),
                             ("poetry", "pypoetry"), ("jetbrains", "JetBrains"), ("swiftpm", "org.swift.swiftpm")] {
            rules.append(.init(id, .developer, "Library/Caches/\(folder)", .folder, .review))
        }
        return rules
    }()

    /// First-level folders of `~/Library/Caches` that a more specific rule already covers.
    static let claimedCaches: Set<String> = Set(all.compactMap { rule in
        let parts = rule.location.split(separator: "/").map(String.init)
        return parts.count > 2 && parts[0] == "Library" && parts[1] == "Caches" ? parts[2].lowercased() : nil
    })
}

public struct Finding: Identifiable, Sendable, Hashable {
    public let id: String
    public let ruleID: String
    public let section: CleanupSection
    public let path: String
    public let snapshot: FileSnapshot
    public let logicalBytes: Int64
    public let allocatedBytes: Int64
    public let risk: RiskLevel
    public let ownerBundleID: String?
    public let analysisOnly: Bool

    public var name: String { (path as NSString).lastPathComponent }

    public var cleanupItem: CleanupItem? {
        guard !analysisOnly, risk != .protected else { return nil }
        return CleanupItem(path: path, snapshot: snapshot, estimatedBytes: allocatedBytes, risk: risk,
                           reason: "rule.\(ruleID).reason", consequence: "rule.\(ruleID).consequence",
                           ownerBundleID: ownerBundleID)
    }
}

/// Looks for what the rules describe, inside the folders the user granted.
public struct CleanupScanner: Sendable {
    let policy: SafetyPolicy
    let rules: [CleanupRule]
    let now: Date

    public init(policy: SafetyPolicy, rules: [CleanupRule] = CleanupRule.all, now: Date = Date()) {
        self.policy = policy
        self.rules = rules
        self.now = now
    }

    /// `progress` receives how many rules have been examined, out of how many.
    public func scan(excluding excluded: Set<String> = [], control: ScanControl = ScanControl(),
                     progress: @escaping @Sendable (Int, Int) -> Void = { _, _ in }) async throws -> [Finding] {
        try await runBlocking(control: control) {
            var findings: [Finding] = []
            for (index, rule) in rules.enumerated() {
                try control.checkpoint()
                progress(index, rules.count)
                for folder in expand(rule.location) {
                    try findings.append(contentsOf: evaluate(rule, at: folder, excluded: excluded, control: control))
                }
            }
            progress(rules.count, rules.count)
            return findings.sorted { $0.allocatedBytes > $1.allocatedBytes }
        }
    }

    private func evaluate(_ rule: CleanupRule, at folder: String, excluded: Set<String>, control: ScanControl) throws -> [Finding] {
        let candidates: [String]
        switch rule.target {
        case .folder:
            candidates = [folder]
        case .children:
            candidates = contents(of: folder).filter { !$0.hasPrefix(".") }
                .filter { rule.id != "appCache" || !CleanupRule.claimedCaches.contains($0.lowercased()) }
                .map { folder + "/" + $0 }
        case .files(let extensions):
            candidates = contents(of: folder)
                .filter { extensions.contains(($0 as NSString).pathExtension.lowercased()) }
                .map { folder + "/" + $0 }
        }

        var findings: [Finding] = []
        for path in candidates {
            guard !excluded.contains(where: { path == $0 || path.hasPrefix($0 + "/") || $0.hasPrefix(path + "/") }),
                  isReachable(path),
                  rule.analysisOnly || policy.denial(for: path) == nil,
                  let snapshot = try? FileSnapshot(path: path),
                  snapshot.kind == .file || snapshot.kind == .directory, !snapshot.isDataless,
                  now.timeIntervalSince(snapshot.modificationDate) >= Double(rule.minimumAgeDays) * 86_400
            else { continue }
            if case .files = rule.target, snapshot.kind != .file { continue }

            var logical = snapshot.logicalSize
            var allocated = snapshot.allocatedSize
            if snapshot.kind == .directory {
                do {
                    let summary = try TreeScanner.scanSynchronously(
                        root: path, options: ScanOptions(), control: control, progress: { _ in }).summary
                    logical = summary.logicalBytes
                    allocated = summary.allocatedBytes
                } catch is POSIXFailure { continue }
            }
            guard allocated > 0 else { continue }

            var owner = rule.ownerBundleID
            if owner == nil, rule.id == "appCache" {
                let name = (path as NSString).lastPathComponent
                // Only a reverse-DNS folder name says for certain which app it belongs to.
                if name.split(separator: ".").count >= 3 { owner = name }
            }
            findings.append(Finding(
                id: path, ruleID: rule.id, section: rule.section, path: path, snapshot: snapshot,
                logicalBytes: logical, allocatedBytes: allocated, risk: rule.risk, ownerBundleID: owner,
                analysisOnly: rule.analysisOnly))
        }
        return findings
    }

    /// Never looks outside the granted folders, not even to check whether something exists.
    private func isReachable(_ path: String) -> Bool {
        policy.authorizedRoots.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    private func expand(_ location: String) -> [String] {
        var paths = [policy.home]
        for component in location.split(separator: "/") {
            if component == "*" {
                paths = paths.flatMap { base in contents(of: base).filter { !$0.hasPrefix(".") }.map { base + "/" + $0 } }
            } else {
                paths = paths.map { $0 + "/" + component }
            }
        }
        return paths.filter { path in
            // The granted folder may be deeper than the rule's own, for example one cache only.
            guard isReachable(path), let snapshot = try? FileSnapshot(path: path), snapshot.kind == .directory,
                  let canonical = try? PathTools.canonical(path) else { return false }
            return canonical == path
        }
    }

    private func contents(of folder: String) -> [String] {
        guard isReachable(folder) else { return [] }
        return (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
    }
}
