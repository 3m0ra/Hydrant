import Foundation

/// Folders inside projects that build tools and package managers create again.
/// Each one needs proof next to it that a tool made it: a name alone is not enough.
public enum ProjectArtifacts {
    struct Rule: Sendable {
        let id: String
        let folders: Set<String>
        /// At least one of these must be next to the folder.
        var beside: Set<String> = []
        /// At least one of these must be directly inside the folder.
        var inside: Set<String> = []
    }

    static let rules: [Rule] = [
        .init(id: "nodeModules", folders: ["node_modules"],
              beside: ["package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lock", "bun.lockb", "npm-shrinkwrap.json"]),
        .init(id: "webBuild", folders: [".next", ".vite", ".turbo"], beside: ["package.json"]),
        .init(id: "swiftBuild", folders: [".build"], beside: ["Package.swift"]),
        .init(id: "rustTarget", folders: ["target"], beside: ["Cargo.toml"], inside: ["CACHEDIR.TAG", ".rustc_info.json"]),
        .init(id: "pythonVenv", folders: ["venv", ".venv"],
              beside: ["requirements.txt", "pyproject.toml", "Pipfile", "poetry.lock", "uv.lock"], inside: ["pyvenv.cfg"]),
    ]

    /// Only in projects untouched for `minimumAgeDays`, so that current work is left alone.
    public static func find(in tree: ScanTree, policy: SafetyPolicy, minimumAgeDays: Int = 30, now: Date = Date(),
                            control: ScanControl = ScanControl()) async throws -> [Finding] {
        try await runBlocking(control: control) {
            let limit = now.addingTimeInterval(-Double(minimumAgeDays) * 86_400)
            let byFolder = rules.reduce(into: [String: Rule]()) { map, rule in rule.folders.forEach { map[$0] = rule } }
            var covered = [Bool](repeating: false, count: tree.count)
            var matches: [(index: Int, rule: Rule)] = []
            for index in tree.nodes.indices {
                if index & 0xFFF == 0 { try control.checkpoint() }
                let node = tree.nodes[index]
                guard node.flags.contains(.directory), node.parent >= 0 else { continue }
                let i = ScanTree.Index(index)
                covered[index] = covered[Int(node.parent)]
                guard !covered[index], node.flags.isDisjoint(with: [.insidePackage, .skipped, .cloudOnly]) else { continue }
                // Longest rule name is short: skip decoding most folder names.
                guard node.nameLength <= 12, let rule = byFolder[tree.name(i)] else { continue }
                let siblings = tree.children(node.parent)
                let has = { (names: Set<String>, items: [ScanTree.Index]) in names.isEmpty || items.contains { names.contains(tree.name($0)) } }
                guard has(rule.beside, siblings), has(rule.inside, tree.children(i)) else { continue }
                covered[index] = true
                matches.append((index, rule))
            }

            // Latest change to any file of the project itself. Children always follow their parents.
            var latest = [UInt32](repeating: 0, count: tree.count)
            for index in tree.nodes.indices.reversed() where !covered[index] {
                let node = tree.nodes[index]
                if !node.flags.contains(.directory) { latest[index] = node.modified }
                if node.parent >= 0 { latest[Int(node.parent)] = max(latest[Int(node.parent)], latest[index]) }
            }

            var findings: [Finding] = []
            for (index, rule) in matches {
                let node = tree.nodes[index]
                let newest = max(latest[Int(node.parent)], node.modified)
                guard Date(timeIntervalSince1970: TimeInterval(newest)) <= limit else { continue }
                let path = tree.path(ScanTree.Index(index))
                guard node.allocated > 0, policy.denial(for: path) == nil, let snapshot = try? FileSnapshot(path: path) else { continue }
                findings.append(Finding(
                    id: path, ruleID: rule.id, section: .developer, path: path, snapshot: snapshot, logicalBytes: node.logical,
                    allocatedBytes: node.allocated, risk: .review, ownerBundleID: nil, analysisOnly: false))
            }
            return findings
        }
    }
}
