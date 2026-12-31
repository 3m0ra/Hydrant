import HydrantCore
import SwiftUI

/// Every category together, or one section in detail. What is ticked is shared by all of them.
struct CleanupView: View {
    @Environment(AppModel.self) private var model
    let section: CleanupSection?

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: Binding(get: { section }, set: { model.destination = .cleanup($0) })) {
                Text("All").tag(CleanupSection?.none)
                ForEach(CleanupSection.allCases) { Text($0.title).tag(Optional($0)) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 520)
            .padding(Spacing.compact)
            if !model.hasScanned || model.scan.isRunning {
                NeedsScanView(symbol: "sparkles").frame(maxHeight: .infinity)
            } else if !model.access.includesHome {
                NeedsHomeView(explanation: "Cleanup suggestions need access to your home folder.")
            } else {
                if let section { CleanupTable(section: section).id(section) } else { CleanupCategories() }
                bar
            }
        }
        .navigationTitle("Cleanup")
    }

    private var bar: some View {
        let items = model.selectedItems
        return SelectionBar(count: items.count, bytes: items.reduce(0) { $0 + $1.estimatedBytes }) {
            if items.isEmpty { Text("Nothing is selected for you. Tick what you want to remove.") }
        } actions: {
            Button("Deselect All") { model.selection = [] }.disabled(items.isEmpty)
            ReviewButtons(items: items)
        }
    }
}

/// One row per category, in three groups: recognised, to evaluate, never removed.
private struct CleanupCategories: View {
    @Environment(AppModel.self) private var model

    private struct Row: Identifiable {
        let id: ResidueGroup.ID
        let findings: [Finding]
        var bytes: Int64 { findings.reduce(0) { $0 + $1.allocatedBytes } }
    }

    var body: some View {
        let removable = Dictionary(grouping: model.findings.filter { $0.cleanupItem != nil }) {
            ResidueGroup.ID(kind: .init(finding: $0), needsDecision: $0.risk != .low)
        }
        let rows = removable.map { Row(id: $0.key, findings: $0.value) }.sorted { ($0.bytes, $1.id.kind.rawValue) > ($1.bytes, $0.id.kind.rawValue) }
        let protected = model.findings.filter { $0.cleanupItem == nil }
        List {
            if rows.isEmpty {
                Text("No residue was found in the scanned folders.").foregroundStyle(Color.hydrantTextSecondary)
            }
            section("Recognized", "Low risk items, by the rules of Hydrant.", rows.filter { !$0.id.needsDecision })
            section("To evaluate", "Look at the contents before you select them.", rows.filter(\.id.needsDecision))
            Section {
                link(.duplicates, status: model.duplicates.map { groups in
                    groups.isEmpty ? "No duplicates" : "\(groups.count) groups, \(groups.reduce(Int64(0)) { $0 + $1.recoverableBytes }.sizeText) reclaimable"
                })
                link(.leftovers, status: model.leftovers.map { found in
                    found.isEmpty ? "No leftovers" : "\(found.count) removed apps, \(found.reduce(Int64(0)) { $0 + $1.bytes }.sizeText)"
                })
            } header: { header("Separate searches", "They run only when you ask.") }
            if !protected.isEmpty {
                Section {
                    ForEach(protected) { finding in
                        HStack(spacing: Spacing.compact) {
                            Image(systemName: "lock").frame(width: 24).foregroundStyle(Color.hydrantTextTertiary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("rule.\(finding.ruleID).title".localizedKey)
                                PathText(finding.path)
                            }
                            Spacer()
                            ByteText(finding.allocatedBytes).foregroundStyle(Color.hydrantTextSecondary)
                        }
                        .padding(.vertical, 2)
                        .contextMenu { Button("Show in Finder") { Finder.reveal(finding.path) } }
                    }
                } header: { header("For information only", "Hydrant shows these but does not remove them.") }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func header(_ title: LocalizedStringKey, _ note: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.headline).foregroundStyle(Color.hydrantText)
            Text(note).font(.caption).foregroundStyle(Color.hydrantTextSecondary)
        }
        .padding(.vertical, Spacing.tiny)
    }

    @ViewBuilder private func section(_ title: LocalizedStringKey, _ note: LocalizedStringKey, _ rows: [Row]) -> some View {
        if !rows.isEmpty {
            Section { ForEach(rows) { category($0) } } header: { header(title, note) }
        }
    }

    private func category(_ row: Row) -> some View {
        let ids = Set(row.findings.map(\.id))
        let chosen = ids.intersection(model.selection).count
        return HStack(spacing: Spacing.compact) {
            // Whole categories can be ticked only when every item is low risk.
            if !row.id.needsDecision {
                Toggle(isOn: Binding(get: { chosen == ids.count }, set: { if $0 { model.selection.formUnion(ids) } else { model.selection.subtract(ids) } })) {
                    Text("Select all")
                }
                .labelsHidden()
            }
            Image(systemName: row.id.kind.symbol).font(.hydrant(17)).frame(width: 24).foregroundStyle(Color.hydrantAccent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.id.kind.title).fontWeight(.medium)
                Text(row.id.kind.consequence(needsDecision: row.id.needsDecision)).font(.callout).foregroundStyle(Color.hydrantTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Spacing.medium)
            VStack(alignment: .trailing, spacing: 2) {
                ByteText(row.bytes).fontWeight(.medium)
                Group { if chosen > 0 { Text("\(chosen) of \(ids.count) selected") } else { Text("\(ids.count) items") } }
                    .font(.callout).monospacedDigit().foregroundStyle(Color.hydrantTextSecondary)
            }
            Button("Details") { model.destination = row.id.kind.destination }
        }
        .padding(.vertical, 6)
    }

    private func link(_ kind: ResidueKind, status: LocalizedStringKey?) -> some View {
        HStack(spacing: Spacing.compact) {
            Image(systemName: kind.symbol).font(.hydrant(17)).frame(width: 24).foregroundStyle(Color.hydrantAccent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title).fontWeight(.medium)
                Text(status ?? "Not searched yet").font(.callout).monospacedDigit().foregroundStyle(Color.hydrantTextSecondary)
            }
            Spacer()
            Button("Open") { model.destination = kind.destination }
        }
        .padding(.vertical, 6)
    }
}

private struct CleanupTable: View {
    @Environment(AppModel.self) private var model
    let section: CleanupSection
    @State private var selection = Set<Finding.ID>()
    @State private var order = [KeyPathComparator(\Finding.allocatedBytes, order: .reverse)]

    private var findings: [Finding] { model.findings.filter { $0.section == section }.sorted(using: order) }

    var body: some View {
        if findings.isEmpty {
            EmptyState(title: "Nothing to clean here", symbol: "checkmark.circle", message: "Hydrant found no items it knows in this section.")
        } else {
            table
            if let finding = findings.first(where: { selection.contains($0.id) }) { details(finding) }
        }
    }

    private var table: some View {
        Table(findings, selection: $selection, sortOrder: $order) {
            TableColumn("") { finding in
                if finding.cleanupItem != nil {
                    Toggle(isOn: binding(finding.id)) { Text("Select \(finding.name)") }
                        .labelsHidden()
                } else {
                    Image(systemName: "lock.fill").foregroundStyle(Color.hydrantTextTertiary)
                        .help("Shown for information only.")
                }
            }
            .width(24)
            TableColumn("Name", value: \.name) { finding in
                VStack(alignment: .leading, spacing: 1) {
                    Text(Finder.appName(bundleID: finding.ownerBundleID) ?? finding.name).lineLimit(1)
                    Text("rule.\(finding.ruleID).title".localizedKey).font(.caption).foregroundStyle(Color.hydrantTextSecondary)
                }
            }
            TableColumn("Risk", value: \.risk) { RiskBadge(risk: $0.risk) }.width(min: 90, ideal: 110, max: 140)
            TableColumn("Modified", value: \.snapshot.modificationDate) {
                Text($0.snapshot.modificationDate, format: .dateTime.day().month().year()).foregroundStyle(Color.hydrantTextSecondary)
            }
            .width(min: 90, ideal: 110, max: 140)
            TableColumn("On disk", value: \.allocatedBytes) { SizeCell($0.allocatedBytes) }.width(min: 80, ideal: 90, max: 120)
        }
        .scrollContentBackground(.hidden).alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: Finding.ID.self) { ids in
            Button("Show in Finder") { ids.forEach(Finder.reveal) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Button("Select Low Risk") {
                    model.selection.formUnion(findings.filter { $0.risk == .low && $0.cleanupItem != nil }.map(\.id))
                }
                .controlSize(.small)
                .disabled(!findings.contains { $0.risk == .low && $0.cleanupItem != nil })
                Spacer()
            }
            .padding(.horizontal, Spacing.medium).padding(.vertical, Spacing.small)
            .background(Color.hydrantBackground)
        }
    }

    private func details(_ finding: Finding) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(finding.path.abbreviatedPath).font(.callout.monospaced()).textSelection(.enabled)
                    .lineLimit(1).truncationMode(.middle).help(finding.path.abbreviatedPath)
                Spacer()
                Button("Show in Finder") { Finder.reveal(finding.path) }.controlSize(.small)
            }
            Text("rule.\(finding.ruleID).reason".localizedKey)
            Text("rule.\(finding.ruleID).consequence".localizedKey).foregroundStyle(Color.hydrantTextSecondary)
            Text("Logical size \(finding.logicalBytes.sizeText), on disk \(finding.allocatedBytes.sizeText)")
                .font(.caption).foregroundStyle(Color.hydrantTextSecondary)
        }
        .padding(Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.hydrantSurface)
        .overlay(alignment: .top) { Rectangle().fill(Color.hydrantSeparator).frame(height: 1) }
    }

    private func binding(_ id: Finding.ID) -> Binding<Bool> {
        Binding(get: { model.selection.contains(id) }, set: { if $0 { model.selection.insert(id) } else { model.selection.remove(id) } })
    }
}

/// Sizes line up on the right, like in Finder.
struct SizeCell: View {
    let bytes: Int64
    var isQuiet = false
    init(_ bytes: Int64, isQuiet: Bool = false) { self.bytes = bytes; self.isQuiet = isQuiet }
    var body: some View {
        ByteText(bytes).foregroundStyle(isQuiet ? Color.hydrantTextSecondary : .hydrantText).frame(maxWidth: .infinity, alignment: .trailing)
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
}
