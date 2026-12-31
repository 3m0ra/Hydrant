import HydrantCore
import QuickLook
import SwiftUI

struct DiskMapView: View {
    enum Chart: String, CaseIterable { case map, rings, folders }

    @Environment(AppModel.self) private var model
    @State private var treeIndex = 0
    @State private var current = ScanTree.root
    @State private var selection = Set<ScanTree.Index>()
    @State private var search = ""
    @State private var rows: [DiskRow] = []
    @State private var order = [KeyPathComparator(\DiskRow.bytes, order: .reverse)]
    @AppStorage("diskChart") private var chart = Chart.map
    @State private var filter = LargeFileFilter(minimumBytes: 0)
    @State private var months = 0
    @State private var preview: URL?
    @State private var hovered: ScanTree.Index?

    /// With a filter on, the table lists matching files at any depth instead of the folder's items.
    private var isFiltering: Bool { filter.kind != nil || filter.minimumBytes > 0 || months > 0 }
    private struct Query: Equatable { let tree: ObjectIdentifier; let folder: ScanTree.Index; let filter: LargeFileFilter; let months: Int }

    private var tree: ScanTree? { model.trees.indices.contains(treeIndex) ? model.trees[treeIndex] : model.trees.first }

    var body: some View {
        Group {
            if let tree, !model.scan.isRunning { content(tree) } else { NeedsScanView(symbol: "chart.pie") }
        }
        .navigationTitle("Disk Map")
        .onChange(of: model.lastScan) { treeIndex = 0; open(ScanTree.root) }
        .onChange(of: treeIndex) { open(ScanTree.root) }
    }

    private func content(_ tree: ScanTree) -> some View {
        VStack(spacing: 0) {
            HStack {
                if model.trees.count > 1 {
                    Picker("Folder", selection: $treeIndex) {
                        ForEach(model.trees.indices, id: \.self) { Text(model.trees[$0].rootPath.abbreviatedPath).tag($0) }
                    }
                    .labelsHidden().frame(maxWidth: 220)
                }
                breadcrumb(tree)
                Spacer()
                ByteText(tree.allocatedSize(current)).foregroundStyle(Color.hydrantTextSecondary).lineLimit(1).fixedSize()
                Picker("View", selection: $chart) {
                    Text("Map").tag(Chart.map)
                    Text("Rings").tag(Chart.rings)
                    Text("Folders").tag(Chart.folders)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .help("Map, rings or folder tree")
            }
            .padding(.horizontal, Spacing.medium).padding(.vertical, Spacing.small)
            Divider()
            VSplitView {
                VStack(spacing: Spacing.small) {
                    Group {
                        switch chart {
                        case .map: TreemapView(tree: tree, folder: current, selection: $selection, hovered: $hovered, open: open)
                        case .rings: RingsView(tree: tree, folder: current, selection: $selection, hovered: $hovered, open: open)
                        case .folders: FolderTreeView(tree: tree, current: current, open: open)
                        }
                    }
                    .frame(maxHeight: .infinity)
                    readout(tree)
                }
                .frame(minHeight: 210, idealHeight: 330)
                .padding(Spacing.compact)
                VStack(spacing: 0) {
                    filters
                    table(tree)
                }
                .frame(minHeight: 200)
            }
            footer(tree)
        }
        .searchable(text: $search, prompt: "Filter this folder")
        .task(id: Query(tree: ObjectIdentifier(tree), folder: current, filter: filter, months: months)) { await reload(tree) }
        .quickLookPreview($preview)
        .onChange(of: order) { rows.sort(using: order) }
    }

    /// Name, place, size and share of what is under the pointer, or selected, or open.
    private func readout(_ tree: ScanTree) -> some View {
        let known = { (index: ScanTree.Index) in Int(index) < tree.count }
        let index = [hovered, selection.count == 1 ? selection.first : nil, current].compactMap { $0 }.first(where: known) ?? ScanTree.root
        let bytes = tree.allocatedSize(index), whole = tree.allocatedSize(known(current) ? current : ScanTree.root)
        return HStack(spacing: Spacing.small) {
            Image(systemName: tree.isDirectory(index) ? "folder" : "doc").foregroundStyle(Color.hydrantAccent)
            Text(tree.name(index)).fontWeight(.medium).lineLimit(1)
            PathText(tree.path(index))
            Spacer(minLength: Spacing.small)
            ByteText(bytes)
            if index != current, whole > 0 {
                Text("\((Double(bytes) / Double(whole)).formatted(.percent.precision(.fractionLength(0...1)))) of this folder")
                    .monospacedDigit().foregroundStyle(Color.hydrantTextSecondary)
            }
        }
        .font(.callout)
        .frame(height: 18)
        .accessibilityElement(children: .combine)
    }

    private var filters: some View {
        HStack {
            Picker("Type", selection: $filter.kind) {
                Text("All types").tag(FileKind?.none)
                ForEach(FileKind.allCases) { Text($0.title).tag(Optional($0)) }
            }
            Picker("At least", selection: $filter.minimumBytes) {
                Text("Any size").tag(Int64(0))
                ForEach([1, 10, 100, 1_000], id: \.self) { Text((Int64($0) * 1_000_000).sizeText).tag(Int64($0) * 1_000_000) }
            }
            Picker("Not modified for", selection: $months) {
                Text("Any time").tag(0)
                Text("6 months").tag(6)
                Text("1 year").tag(12)
                Text("2 years").tag(24)
            }
            Spacer()
            if isFiltering {
                Text(rows.count == 1000 ? "The 1,000 largest matching files" : "\(rows.count) files").foregroundStyle(Color.hydrantTextSecondary)
                Button("Clear Filters") { filter = LargeFileFilter(minimumBytes: 0); months = 0 }
            }
        }
        .controlSize(.small)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Spacing.medium).padding(.vertical, Spacing.small)
    }

    private func breadcrumb(_ tree: ScanTree) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(tree.ancestry(current), id: \.self) { index in
                    if index != ScanTree.root { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary) }
                    Button(tree.name(index)) { open(index) }
                        .buttonStyle(.plain)
                        .foregroundStyle(index == current ? .primary : .secondary)
                }
            }
        }
    }

    private func table(_ tree: ScanTree) -> some View {
        let visible = search.isEmpty ? rows : rows.filter { $0.name.localizedStandardContains(search) }
        return Table(visible, selection: $selection, sortOrder: $order) {
            TableColumn("Name", value: \.name) { row in
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.name).lineLimit(1)
                        if isFiltering { PathText((tree.path(row.id) as NSString).deletingLastPathComponent) }
                    }
                } icon: { Image(systemName: row.isFolder ? "folder" : "doc").foregroundStyle(Color.hydrantAccent) }
                .help(row.note ?? "")
            }
            TableColumn("Modified", value: \.modified) {
                Text($0.modified, format: .dateTime.day().month().year()).foregroundStyle(Color.hydrantTextSecondary)
            }
            .width(min: 90, ideal: 110, max: 140)
            TableColumn("Share") { row in
                let whole = max(1, tree.allocatedSize(Int(current) < tree.count ? current : ScanTree.root))
                CapacityBar(fraction: Double(row.bytes) / Double(whole), height: 4)
            }
            .width(min: 50, ideal: 80, max: 140)
            TableColumn("Logical size", value: \.logical) { SizeCell($0.logical, isQuiet: true) }
                .width(min: 80, ideal: 100, max: 130)
            TableColumn("On disk", value: \.bytes) { SizeCell($0.bytes) }.width(min: 80, ideal: 100, max: 130)
        }
        .scrollContentBackground(.hidden).alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: ScanTree.Index.self) { ids in
            if let only = ids.first, ids.count == 1, tree.isDirectory(only) { Button("Open") { open(only) } }
            Button("Quick Look") { look(tree, ids) }.disabled(ids.count != 1)
            Button("Show in Finder") { ids.forEach { Finder.reveal(tree.path($0)) } }
            Button("Leave Out of the Scan") {
                model.settings.excludedPaths = Array(Set(model.settings.excludedPaths + ids.map(tree.path))).sorted()
            }
            .disabled(!ids.allSatisfy { $0 != ScanTree.root && tree.isDirectory($0) })
        } primaryAction: { ids in
            if let only = ids.first, ids.count == 1 { if tree.isDirectory(only) { open(only) } else { look(tree, ids) } }
        }
        .onKeyPress(.space) { look(tree, selection); return .handled }
    }

    private func footer(_ tree: ScanTree) -> some View {
        let items = selection.compactMap { model.manualItem(tree: tree, index: $0) }
        return SelectionBar(count: items.count, bytes: items.reduce(0) { $0 + $1.estimatedBytes }) {
            if !selection.isEmpty, items.count < selection.count {
                Text("\(selection.count - items.count) selected items are protected")
            } else if tree.summary.inaccessible > 0 {
                Text("\(tree.summary.inaccessible) items could not be read")
                    .help("macOS did not allow it. They are not included in the sizes.")
            }
        } actions: {
            ReviewButtons(items: items)
        }
    }

    private func open(_ index: ScanTree.Index) {
        guard let tree else { return }
        current = index
        selection = []
        hovered = nil
        search = ""
        if !isFiltering { rows = children(tree) }
    }

    private func children(_ tree: ScanTree) -> [DiskRow] { tree.children(current).map { DiskRow(tree: tree, index: $0) }.sorted(using: order) }

    private func reload(_ tree: ScanTree) async {
        if Int(current) >= tree.count { current = ScanTree.root }
        guard isFiltering else { rows = children(tree); return }
        var query = filter
        query.minimumBytes = max(1, filter.minimumBytes)
        query.modifiedBefore = months == 0 ? nil : Calendar.current.date(byAdding: .month, value: -months, to: Date())
        let (folder, wanted) = (current, query)
        let found = await Task.detached { tree.largeFiles(wanted, in: folder).map { DiskRow(tree: tree, index: $0) } }.value
        guard !Task.isCancelled else { return }
        rows = found.sorted(using: order)
        selection = selection.intersection(rows.map(\.id))
    }

    /// Cloud-only files are skipped: a preview would download them.
    private func look(_ tree: ScanTree, _ ids: Set<ScanTree.Index>) {
        guard ids.count == 1, let index = ids.first, !tree.flags(index).contains(.cloudOnly) else { return }
        preview = URL(fileURLWithPath: tree.path(index))
    }
}

struct DiskRow: Identifiable {
    let id: ScanTree.Index
    let name: String
    let isFolder: Bool
    let modified: Date
    let logical: Int64
    let bytes: Int64
    let note: String?

    init(tree: ScanTree, index: ScanTree.Index) {
        id = index
        name = tree.name(index)
        isFolder = tree.isDirectory(index)
        modified = tree.modified(index)
        logical = tree.logicalSize(index)
        bytes = tree.allocatedSize(index)
        let flags = tree.flags(index)
        note = if flags.contains(.cloudOnly) { String(localized: "Only in the cloud") }
        else if flags.contains(.skipped) { String(localized: "Left out of the scan") }
        else if flags.contains(.inaccessible) { String(localized: "Could not be read") }
        else { nil }
    }
}

/// Draws the largest children of a folder. The table below it is the accessible equivalent.
private struct TreemapView: View {
    let tree: ScanTree
    let folder: ScanTree.Index
    @Binding var selection: Set<ScanTree.Index>
    @Binding var hovered: ScanTree.Index?
    let open: (ScanTree.Index) -> Void
    @State private var tiles: [(index: ScanTree.Index, frame: CGRect)] = []

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, _ in
                for (rank, tile) in tiles.enumerated() { draw(tile.index, tile.frame.insetBy(dx: 1.5, dy: 1.5), rank: rank, in: context) }
            }
            .contentShape(.rect)
            .onContinuousHover { phase in
                if case .active(let point) = phase { hovered = tile(at: point) } else { hovered = nil }
            }
            .gesture(SpatialTapGesture(count: 2).onEnded { event in
                if let index = tile(at: event.location), tree.isDirectory(index) { open(index) }
            })
            .simultaneousGesture(SpatialTapGesture().onEnded { event in
                selection = tile(at: event.location).map { [$0] } ?? []
            })
            .onChange(of: proxy.size, initial: true) { layout(proxy.size) }
            .onChange(of: folder) { layout(proxy.size) }
            .onChange(of: ObjectIdentifier(tree)) { layout(proxy.size) }
            .overlay {
                if tiles.isEmpty { Text("This folder takes up no space.").foregroundStyle(Color.hydrantTextSecondary) }
            }
        }
        .accessibilityHidden(true)
    }

    private func layout(_ size: CGSize) {
        let children = tree.childrenBySize(folder).prefix(250).filter { tree.allocatedSize($0) > 0 }
        let frames = Treemap.layout(children.map { Double(tree.allocatedSize($0)) }, in: CGRect(origin: .zero, size: size))
        tiles = zip(children, frames).map { ($0, $1) }
        hovered = nil
    }

    private func tile(at point: CGPoint) -> ScanTree.Index? { tiles.first { $0.frame.contains(point) }?.index }

    private func draw(_ index: ScanTree.Index, _ frame: CGRect, rank: Int, in context: GraphicsContext) {
        guard frame.width > 0, frame.height > 0 else { return }
        let shape = Path(roundedRect: frame, cornerRadius: min(4, frame.width / 4, frame.height / 4))
        // Larger folders are deeper water. The size is in the area and in the label, never only in the tone.
        let tone = tree.isDirectory(index) ? Palette.mapFolder.color.opacity(max(0.55, 1 - Double(rank) * 0.06)) : Palette.mapFile.color
        context.fill(shape, with: .color(tone))
        if hovered == index { context.fill(shape, with: .color(Color.hydrantAccent.opacity(0.18))) }
        if selection.contains(index) { context.stroke(shape, with: .color(.hydrantAccent), lineWidth: 2.5) }
        guard frame.width > 64, frame.height > 42 else { return }
        var clipped = context
        clipped.clip(to: Path(frame.insetBy(dx: 6, dy: 4)))
        clipped.draw(Text(tree.name(index)).font(.callout.weight(.medium)).foregroundStyle(Color.hydrantText),
                     in: CGRect(x: frame.minX + 6, y: frame.minY + 5, width: frame.width - 12, height: 16))
        clipped.draw(Text(tree.allocatedSize(index).sizeText).font(.caption).foregroundStyle(Color.hydrantTextOnWater),
                     in: CGRect(x: frame.minX + 6, y: frame.minY + 21, width: frame.width - 12, height: 14))
    }
}
