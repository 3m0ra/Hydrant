import Foundation

/// Rings around a folder: each ring is one level deeper, each arc is as wide as its share.
public enum Sunburst {
    public struct Arc: Sendable, Hashable {
        public let index: ScanTree.Index
        /// 0 is the ring closest to the centre.
        public let ring: Int
        /// Fractions of the full circle.
        public let start: Double
        public let end: Double
    }

    /// Arcs thinner than `minimum` are left out, together with what they contain.
    public static func layout(_ tree: ScanTree, folder: ScanTree.Index, rings: Int = 4, minimum: Double = 0.003) -> [Arc] {
        let total = Double(tree.allocatedSize(folder))
        guard total > 0 else { return [] }
        var arcs: [Arc] = []
        func add(_ parent: ScanTree.Index, ring: Int, from: Double) {
            guard ring < rings else { return }
            var start = from
            for child in tree.childrenBySize(parent) {
                let share = Double(tree.allocatedSize(child)) / total
                guard share >= minimum else { break }
                arcs.append(Arc(index: child, ring: ring, start: start, end: start + share))
                if tree.isDirectory(child) { add(child, ring: ring + 1, from: start) }
                start += share
            }
        }
        add(folder, ring: 0, from: 0)
        return arcs
    }

    /// `x` and `y` are relative to the centre, with `y` growing downwards. Arcs start at the top, clockwise.
    public static func fraction(x: Double, y: Double) -> Double {
        let turn = atan2(x, -y) / (2 * .pi)
        return turn < 0 ? turn + 1 : turn
    }
}
