import HydrantCore
import SwiftUI

/// The folder in the centre, its contents around it, one ring per level.
/// The table below it is the accessible equivalent.
struct RingsView: View {
    let tree: ScanTree
    let folder: ScanTree.Index
    @Binding var selection: Set<ScanTree.Index>
    @Binding var hovered: ScanTree.Index?
    let open: (ScanTree.Index) -> Void
    @State private var arcs: [Sunburst.Arc] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let rings = 4
    /// The empty centre is this many rings wide, to leave room for the name.
    private static let hole = 2

    private struct Subject: Equatable { let tree: ObjectIdentifier; let folder: ScanTree.Index }

    var body: some View {
        GeometryReader { proxy in
            let unit = min(proxy.size.width, proxy.size.height) / 2 / Double(rings + Self.hole)
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            Canvas { context, _ in
                // The path from the centre to what is under the pointer lights up as a whole.
                let trail = Set((hovered ?? (selection.count == 1 ? selection.first : nil)).map { Int($0) < tree.count ? tree.ancestry($0) : [] } ?? [])
                for arc in arcs { draw(arc, unit: unit, center: center, isLit: trail.contains(arc.index), in: context) }
            }
            .id(folder)
            .transition(.opacity)
            .animation(reduceMotion ? nil : Motion.panel, value: folder)
            .overlay {
                let shown = hovered ?? folder
                VStack(spacing: 1) {
                    Text(tree.name(shown)).font(.caption.weight(.medium)).lineLimit(2).multilineTextAlignment(.center)
                    ByteText(tree.allocatedSize(shown)).font(.caption).foregroundStyle(Color.hydrantTextSecondary)
                }
                .frame(width: unit * 3.2)
            }
            .contentShape(.rect)
            .onContinuousHover { phase in
                if case .active(let point) = phase { hovered = arc(at: point, unit: unit, center: center) } else { hovered = nil }
            }
            .gesture(SpatialTapGesture(count: 2).onEnded { event in
                if let index = arc(at: event.location, unit: unit, center: center) {
                    if tree.isDirectory(index) { open(index) }
                } else if hypot(event.location.x - center.x, event.location.y - center.y) < unit * Double(Self.hole), let parent = tree.parent(folder) {
                    open(parent)
                }
            })
            .simultaneousGesture(SpatialTapGesture().onEnded { event in
                selection = arc(at: event.location, unit: unit, center: center).map { [$0] } ?? []
            })
        }
        .task(id: Subject(tree: ObjectIdentifier(tree), folder: folder)) {
            let (tree, folder, rings) = (tree, folder, rings)
            let found = await Task.detached { Sunburst.layout(tree, folder: folder, rings: rings) }.value
            if !Task.isCancelled { arcs = found; hovered = nil }
        }
        .accessibilityHidden(true)
    }

    private func arc(at point: CGPoint, unit: Double, center: CGPoint) -> ScanTree.Index? {
        let (x, y) = (point.x - center.x, point.y - center.y)
        let ring = Int(hypot(x, y) / unit) - Self.hole
        let fraction = Sunburst.fraction(x: x, y: y)
        return arcs.first { $0.ring == ring && $0.start <= fraction && fraction < $0.end }?.index
    }

    private func draw(_ arc: Sunburst.Arc, unit: Double, center: CGPoint, isLit: Bool, in context: GraphicsContext) {
        let inner = unit * Double(arc.ring + Self.hole), outer = inner + unit
        let from = Angle(degrees: arc.start * 360 - 90), to = Angle(degrees: arc.end * 360 - 90)
        var shape = Path()
        shape.addArc(center: center, radius: outer, startAngle: from, endAngle: to, clockwise: false)
        shape.addArc(center: center, radius: inner, startAngle: to, endAngle: from, clockwise: true)
        shape.closeSubpath()
        // Ripples: each ring is a little lighter than the one inside it.
        let tone = tree.isDirectory(arc.index) ? Palette.water.color.opacity(0.85 - Double(arc.ring) * 0.17) : Palette.mapFile.color
        context.fill(shape, with: .color(tone))
        if isLit { context.fill(shape, with: .color(Color.hydrantAccent.opacity(hovered == arc.index ? 0.45 : 0.25))) }
        context.stroke(shape, with: .color(.hydrantBackground), lineWidth: 1.5)
        if selection.contains(arc.index) { context.stroke(shape, with: .color(.hydrantAccent), lineWidth: 2.5) }
    }
}

/// Folders only, opened one level at a time.
struct FolderTreeView: View {
    struct Node: Identifiable {
        let tree: ScanTree
        let id: ScanTree.Index
        /// Read when a row is about to appear, so large trees cost nothing up front.
        var folders: [Node]? {
            let inner = tree.childrenBySize(id).filter { tree.isDirectory($0) }
            return inner.isEmpty ? nil : inner.map { Node(tree: tree, id: $0) }
        }
    }

    let tree: ScanTree
    let current: ScanTree.Index
    let open: (ScanTree.Index) -> Void

    var body: some View {
        List(Node(tree: tree, id: ScanTree.root).folders ?? [], children: \.folders, selection: Binding(
            get: { Optional(current) }, set: { if let index = $0 { open(index) } })) { node in
            HStack {
                Label(tree.name(node.id), systemImage: "folder").lineLimit(1)
                Spacer()
                CapacityBar(fraction: Double(tree.allocatedSize(node.id)) / Double(max(1, tree.allocatedSize(ScanTree.root))), height: 4).frame(width: 80)
                ByteText(tree.allocatedSize(node.id)).foregroundStyle(Color.hydrantTextSecondary).frame(minWidth: 80, alignment: .trailing)
            }
        }
        .scrollContentBackground(.hidden)
    }
}
