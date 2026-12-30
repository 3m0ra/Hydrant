import HydrantCore
import SwiftUI

struct DiskMapView: View {
    @Environment(AppModel.self) private var model
    @State private var treeIndex = 0
    @State private var current = ScanTree.root
    @State private var selection = Set<ScanTree.Index>()
    @State private var search = ""
    @State private var rows: [DiskRow] = []
    @State private var order = [KeyPathComparator(\DiskRow.bytes, order: .reverse)]

    private var tree: ScanTree? { model.trees.indices.contains(treeIndex) ? model.trees[treeIndex] : model.trees.first }

    var body: some View {
        Group {
            if let tree, !model.scan.isRunning { content(tree) } else { NeedsScanView(symbol: "square.grid.3x3.square") }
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
                    .labelsHidden().fixedSize()
                }
                breadcrumb(tree)
                Spacer()
                ByteText(tree.allocatedSize(current)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Spacing.medium).padding(.vertical, Spacing.small)
            Divider()
            VSplitView {
                TreemapView(tree: tree, folder: current, selection: $selection, open: open)
                    .frame(minHeight: 180, idealHeight: 300)
                    .padding(Spacing.small)
                table(tree).frame(minHeight: 160)
            }
            Divider()
            footer(tree)
        }
        .searchable(text: $search, prompt: "Filter this folder")
        .task(id: ObjectIdentifier(tree)) { reload(tree) }
        .onChange(of: order) { rows.sort(using: order) }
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
                Label(row.name, systemImage: row.isFolder ? "folder" : "doc").lineLimit(1)
                    .help(row.note ?? "")
            }
            TableColumn("Modified", value: \.modified) {
                Text($0.modified, format: .dateTime.day().month().year()).foregroundStyle(.secondary)
            }
            .width(min: 90, ideal: 110, max: 140)
            TableColumn("Logical size", value: \.logical) { ByteText($0.logical).foregroundStyle(.secondary) }
                .width(min: 80, ideal: 100, max: 130)
            TableColumn("On disk", value: \.bytes) { ByteText($0.bytes) }.width(min: 80, ideal: 100, max: 130)
        }
        .contextMenu(forSelectionType: ScanTree.Index.self) { ids in
            if let only = ids.first, ids.count == 1, tree.isDirectory(only) { Button("Open") { open(only) } }
            Button("Show in Finder") { ids.forEach { Finder.reveal(tree.path($0)) } }
        } primaryAction: { ids in
            if let only = ids.first, ids.count == 1, tree.isDirectory(only) { open(only) }
        }
    }

    private func footer(_ tree: ScanTree) -> some View {
        let items = selection.compactMap { model.manualItem(tree: tree, index: $0) }
        return HStack {
            if tree.summary.inaccessible > 0 {
                Text("\(tree.summary.inaccessible) items could not be read")
                    .foregroundStyle(.secondary)
                    .help("macOS did not allow it. They are not included in the sizes.")
            }
            Spacer()
            if !selection.isEmpty, items.count < selection.count {
                Text("\(selection.count - items.count) selected items are protected").foregroundStyle(.secondary)
            }
            Button("Review…") { model.review(items) }.disabled(items.isEmpty)
        }
        .padding(Spacing.medium)
    }

    private func open(_ index: ScanTree.Index) {
        guard let tree else { return }
        current = index
        selection = []
        search = ""
        reload(tree)
    }

    private func reload(_ tree: ScanTree) {
        if Int(current) >= tree.count { current = ScanTree.root }
        rows = tree.children(current).map { DiskRow(tree: tree, index: $0) }.sorted(using: order)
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
        else if flags.contains(.skipped) { String(localized: "Left out of the analysis") }
        else if flags.contains(.inaccessible) { String(localized: "Could not be read") }
        else { nil }
    }
}

/// Draws the largest children of a folder. The table below it is the accessible equivalent.
private struct TreemapView: View {
    let tree: ScanTree
    let folder: ScanTree.Index
    @Binding var selection: Set<ScanTree.Index>
    let open: (ScanTree.Index) -> Void
    @State private var hovered: ScanTree.Index?
    @State private var tiles: [(index: ScanTree.Index, frame: CGRect)] = []

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, _ in
                for tile in tiles { draw(tile.index, tile.frame.insetBy(dx: 1, dy: 1), in: context) }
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
            .help(hovered.map { "\(tree.name($0)) · \(tree.allocatedSize($0).formatted(.byteCount(style: .file)))" } ?? "")
            .onChange(of: proxy.size, initial: true) { layout(proxy.size) }
            .onChange(of: folder) { layout(proxy.size) }
            .onChange(of: ObjectIdentifier(tree)) { layout(proxy.size) }
            .overlay {
                if tiles.isEmpty { Text("This folder takes up no space.").foregroundStyle(.secondary) }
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

    private func draw(_ index: ScanTree.Index, _ frame: CGRect, in context: GraphicsContext) {
        guard frame.width > 0, frame.height > 0 else { return }
        let shape = Path(roundedRect: frame, cornerRadius: min(4, frame.width / 4, frame.height / 4))
        let opacity = (tree.isDirectory(index) ? 0.28 : 0.14) + (hovered == index ? 0.12 : 0)
        context.fill(shape, with: .color(.primary.opacity(opacity)))
        if selection.contains(index) { context.stroke(shape, with: .color(.accentColor), lineWidth: 2) }
        guard frame.width > 64, frame.height > 42 else { return }
        var clipped = context
        clipped.clip(to: Path(frame.insetBy(dx: 6, dy: 4)))
        clipped.draw(Text(tree.name(index)).font(.callout.weight(.medium)),
                     in: CGRect(x: frame.minX + 6, y: frame.minY + 5, width: frame.width - 12, height: 16))
        clipped.draw(Text(tree.allocatedSize(index), format: .byteCount(style: .file)).font(.caption).foregroundStyle(.secondary),
                     in: CGRect(x: frame.minX + 6, y: frame.minY + 21, width: frame.width - 12, height: 14))
    }
}
