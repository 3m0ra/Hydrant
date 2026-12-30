import HydrantCore
import SwiftUI

struct CleanupView: View {
    @Environment(AppModel.self) private var model
    let section: CleanupSection
    @State private var selection = Set<Finding.ID>()
    @State private var checked = Set<Finding.ID>()
    @State private var order = [KeyPathComparator(\Finding.allocatedBytes, order: .reverse)]

    private var findings: [Finding] { model.findings.filter { $0.section == section }.sorted(using: order) }

    var body: some View {
        Group {
            if !model.hasScanned || model.scan.isRunning {
                NeedsScanView(symbol: section.symbol)
            } else if !model.access.includesHome {
                ContentUnavailableView {
                    Label("Home folder needed", systemImage: "folder.badge.questionmark")
                } description: {
                    Text("Cleanup suggestions need access to your home folder.")
                } actions: {
                    Button("Add Folder…") { model.access.requestFolder() }
                }
            } else if findings.isEmpty {
                ContentUnavailableView("Nothing to clean here", systemImage: "checkmark.circle",
                                       description: Text("Hydrant found no items it knows in this section."))
            } else {
                content
            }
        }
        .navigationTitle(section.title)
    }

    private var content: some View {
        VStack(spacing: 0) {
            table
            Divider()
            if let finding = findings.first(where: { selection.contains($0.id) }) {
                details(finding)
                Divider()
            }
            footer
        }
    }

    private var table: some View {
        Table(findings, selection: $selection, sortOrder: $order) {
            TableColumn("") { finding in
                if finding.cleanupItem != nil {
                    Toggle(isOn: binding(finding.id)) { Text("Select \(finding.name)") }
                        .labelsHidden()
                } else {
                    Image(systemName: "lock.fill").foregroundStyle(.secondary)
                        .help("Shown for information only.")
                }
            }
            .width(24)
            TableColumn("Name", value: \.name) { finding in
                VStack(alignment: .leading, spacing: 1) {
                    Text(Finder.appName(bundleID: finding.ownerBundleID) ?? finding.name).lineLimit(1)
                    Text("rule.\(finding.ruleID).title".localizedKey).font(.caption).foregroundStyle(.secondary)
                }
            }
            TableColumn("Risk", value: \.risk) { RiskBadge(risk: $0.risk) }.width(min: 90, ideal: 110, max: 140)
            TableColumn("Modified", value: \.snapshot.modificationDate) {
                Text($0.snapshot.modificationDate, format: .dateTime.day().month().year()).foregroundStyle(.secondary)
            }
            .width(min: 90, ideal: 110, max: 140)
            TableColumn("On disk", value: \.allocatedBytes) { ByteText($0.allocatedBytes) }.width(min: 80, ideal: 90, max: 120)
        }
        .contextMenu(forSelectionType: Finding.ID.self) { ids in
            Button("Show in Finder") { ids.forEach(Finder.reveal) }
        }
    }

    private func details(_ finding: Finding) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(finding.path.abbreviatedPath).font(.callout.monospaced()).textSelection(.enabled)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
                Button("Show in Finder") { Finder.reveal(finding.path) }.controlSize(.small)
            }
            Text("rule.\(finding.ruleID).reason".localizedKey)
            Text("rule.\(finding.ruleID).consequence".localizedKey).foregroundStyle(.secondary)
            Text("Logical size \(finding.logicalBytes.formatted(.byteCount(style: .file))), on disk \(finding.allocatedBytes.formatted(.byteCount(style: .file)))")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        let chosen = findings.filter { checked.contains($0.id) }
        return HStack {
            Button("Select Low Risk") {
                checked = Set(findings.filter { $0.risk == .low && $0.cleanupItem != nil }.map(\.id))
            }
            Button("Deselect All") { checked = [] }.disabled(chosen.isEmpty)
            Spacer()
            Text("Selected: \(chosen.reduce(Int64(0)) { $0 + $1.allocatedBytes }.formatted(.byteCount(style: .file)))")
                .foregroundStyle(.secondary).monospacedDigit()
            Button("Review…") { model.review(chosen.compactMap(\.cleanupItem)) }
                .buttonStyle(.borderedProminent)
                .disabled(chosen.isEmpty)
        }
        .padding(Spacing.medium)
    }

    private func binding(_ id: Finding.ID) -> Binding<Bool> {
        Binding(get: { checked.contains(id) }, set: { if $0 { checked.insert(id) } else { checked.remove(id) } })
    }
}

extension CleanupSection {
    var title: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .developer: "Developer"
        case .ai: "AI Models"
        case .media: "Media"
        }
    }
    var symbol: String {
        switch self {
        case .system: "macwindow"
        case .developer: "hammer"
        case .ai: "cpu"
        case .media: "film"
        }
    }
}
