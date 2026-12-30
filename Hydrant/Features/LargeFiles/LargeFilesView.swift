import HydrantCore
import SwiftUI

struct LargeFilesView: View {
    struct Row: Identifiable {
        let id: String
        let tree: Int
        let index: ScanTree.Index
        let name: String
        let kind: FileKind
        let modified: Date
        let bytes: Int64
    }

    @Environment(AppModel.self) private var model
    @State private var rows: [Row] = []
    @State private var selection = Set<Row.ID>()
    @State private var kind: FileKind?
    @State private var months = 0
    @State private var order = [KeyPathComparator(\Row.bytes, order: .reverse)]

    private struct Query: Equatable { let scan: Date?; let megabytes: Int; let kind: FileKind?; let months: Int }

    var body: some View {
        Group {
            if model.hasScanned, !model.scan.isRunning { content } else { NeedsScanView(symbol: "doc.badge.arrow.up") }
        }
        .navigationTitle("Large Files")
    }

    private var content: some View {
        @Bindable var settings = model.settings
        return VStack(spacing: 0) {
            HStack {
                Picker("At least", selection: $settings.largeFileMB) {
                    ForEach([100, 500, 1_000, 5_000, 10_000], id: \.self) { Text(Int64($0) * 1_000_000, format: .byteCount(style: .file)).tag($0) }
                }
                Picker("Type", selection: $kind) {
                    Text("All types").tag(FileKind?.none)
                    ForEach(FileKind.allCases) { Text($0.title).tag(Optional($0)) }
                }
                Picker("Not modified for", selection: $months) {
                    Text("Any time").tag(0)
                    Text("6 months").tag(6)
                    Text("1 year").tag(12)
                    Text("2 years").tag(24)
                }
                .help("A file that has not changed may still be in use.")
                Spacer()
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(Spacing.medium)
            Divider()
            if rows.isEmpty {
                ContentUnavailableView("No files match", systemImage: "doc", description: Text("Try a smaller size or another type."))
                    .frame(maxHeight: .infinity)
            } else {
                table
            }
            Divider()
            footer
        }
        .task(id: Query(scan: model.lastScan, megabytes: settings.largeFileMB, kind: kind, months: months)) { await reload() }
        .onChange(of: order) { rows.sort(using: order) }
    }

    private var table: some View {
        Table(rows, selection: $selection, sortOrder: $order) {
            TableColumn("Name", value: \.name) { row in
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.name).lineLimit(1)
                    Text((row.id as NSString).deletingLastPathComponent.abbreviatedPath)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            TableColumn("Type") { Text($0.kind.title).foregroundStyle(.secondary) }.width(min: 90, ideal: 110, max: 150)
            TableColumn("Modified", value: \.modified) {
                Text($0.modified, format: .dateTime.day().month().year()).foregroundStyle(.secondary)
            }
            .width(min: 90, ideal: 110, max: 140)
            TableColumn("On disk", value: \.bytes) { ByteText($0.bytes) }.width(min: 80, ideal: 100, max: 130)
        }
        .contextMenu(forSelectionType: Row.ID.self) { ids in
            Button("Show in Finder") { ids.forEach(Finder.reveal) }
        }
    }

    private var footer: some View {
        let chosen = rows.filter { selection.contains($0.id) }
        let items = chosen.compactMap { row in
            model.trees.indices.contains(row.tree) ? model.manualItem(tree: model.trees[row.tree], index: row.index) : nil
        }
        return HStack {
            Text("\(rows.count) files").foregroundStyle(.secondary)
            Spacer()
            if items.count < chosen.count {
                Text("\(chosen.count - items.count) selected items are protected").foregroundStyle(.secondary)
            }
            Button("Review…") { model.review(items) }.disabled(items.isEmpty)
        }
        .padding(Spacing.medium)
    }

    private func reload() async {
        let filter = LargeFileFilter(
            minimumBytes: Int64(model.settings.largeFileMB) * 1_000_000, kind: kind,
            modifiedBefore: months == 0 ? nil : Calendar.current.date(byAdding: .month, value: -months, to: Date()))
        let trees = model.trees
        let found = await Task.detached {
            trees.enumerated().flatMap { offset, tree in
                tree.largeFiles(filter).map { index in
                    let name = tree.name(index)
                    return Row(id: tree.path(index), tree: offset, index: index, name: name, kind: FileKind(name: name),
                               modified: tree.modified(index), bytes: tree.allocatedSize(index))
                }
            }
        }.value
        guard !Task.isCancelled else { return }
        rows = found.sorted(using: order)
        selection = selection.intersection(rows.map(\.id))
    }
}

extension FileKind {
    var title: LocalizedStringKey {
        switch self {
        case .video: "Video"
        case .audio: "Audio"
        case .image: "Images"
        case .document: "Documents"
        case .archive: "Archives"
        case .installer: "Installers and disk images"
        case .virtualMachine: "Virtual machines"
        case .database: "Databases"
        case .aiModel: "AI Models"
        case .project: "Projects"
        case .other: "Other files"
        }
    }
}
