import SwiftUI

/// One symbol in the water. It stands for a category, never for a single file.
struct FloatingObject: Identifiable, Equatable, Sendable {
    struct ID: Hashable, Sendable {
        let group: ResidueGroup.ID
        let ordinal: Int
    }
    let id: ID
    let size: CGFloat
    /// Fixed place in the free part of the water, from 0 to 1.
    let across, down: Double

    /// The first object of a category answers to the pointer; the others only show its weight.
    var isMain: Bool { id.ordinal == 0 }
    var floats: Bool { isMain && id.group.kind == .installers }
}

/// Where the objects may go: at the sides of the central text, above the bottom line.
struct WaterZone: Equatable, Sendable {
    var size: CGSize
    /// Width kept free in the middle.
    var clearWidth: CGFloat
    var top: CGFloat = 64
    var bottom: CGFloat = 64
    /// Room for the name of the forecast line.
    var label: CGRect?
    private static let margin: CGFloat = 28
    private static let gap: CGFloat = 26

    private var laneWidth: CGFloat { (size.width - clearWidth) / 2 - Self.margin }

    /// Nil when there is no water, or no room, for it. Moves smoothly while the window changes size.
    func position(of object: FloatingObject, surface: CGFloat) -> CGPoint? {
        guard laneWidth >= 24 else { return nil }
        let isLeft = object.across < 0.5
        let along = (isLeft ? object.across : object.across - 0.5) * 2 * laneWidth
        let x = isLeft ? Self.margin + along : size.width - Self.margin - laneWidth + along
        let limit = size.height - bottom
        if object.floats, surface > top, surface < limit { return CGPoint(x: x, y: surface) }
        let highest = max(surface + Self.gap, top)
        guard limit - highest >= 12 else { return nil }
        return CGPoint(x: x, y: highest + object.down * (limit - highest))
    }
}

enum FloatingLayout {
    /// Places depend only on the category, so nothing jumps when the numbers change.
    static func objects(for summary: ResidueSummary, area: CGSize) -> [FloatingObject] {
        let clarity = summary.clarity
        guard let share = summary.share, !summary.groups.isEmpty else { return [] }
        let range = clarity.objectRange
        let wanted = Double(range.lowerBound) + clarity.progress(of: share) * Double(range.upperBound - range.lowerBound)
        let room = min(1, max(0.5, area.width * area.height / 480_000))
        let budget = min(range.upperBound, max(Int((wanted * room).rounded()), summary.groups.count))

        let shown = summary.groups.prefix(budget)
        var counts = Dictionary(uniqueKeysWithValues: shown.map { ($0.id, 1) })
        // Extra symbols go to recognised residue, heavier categories first.
        let growing = shown.filter { !$0.id.needsDecision }
        if !growing.isEmpty {
            for _ in shown.count..<max(shown.count, budget) {
                let next = growing.max { weight($0) / Double(counts[$0.id, default: 1] + 1) < weight($1) / Double(counts[$1.id, default: 1] + 1) }
                if let next { counts[next.id, default: 1] += 1 }
            }
        }
        let heaviest = shown.map(weight).max() ?? 1
        return shown.flatMap { group in
            (0..<counts[group.id, default: 1]).map { ordinal in
                let slot = Double(group.id.kind.rawValue * 2 + (group.id.needsDecision ? 1 : 0) + ordinal * ResidueKind.allCases.count * 2 + 1)
                let ratio = weight(group) / heaviest
                return FloatingObject(id: .init(group: group.id, ordinal: ordinal),
                                      size: ordinal == 0 ? 16 + 6 * ratio : 9 + 3 * ratio,
                                      // Steps of the plastic number: evenly spread for any subset, never random.
                                      across: (0.5 + slot * 0.7548776662).truncatingRemainder(dividingBy: 1),
                                      down: (0.5 + slot * 0.5698402910).truncatingRemainder(dividingBy: 1))
            }
        }
    }

    /// Compressed: ten times the bytes is a little more weight, not ten times more.
    private static func weight(_ group: ResidueGroup) -> Double { log2(2 + Double(group.bytes) / 1_000_000) }

    /// Drops the small symbols that would touch one already placed. Main ones always stay.
    static func placed(_ objects: [FloatingObject], in zone: WaterZone, surface: CGFloat) -> [(object: FloatingObject, point: CGPoint)] {
        var result: [(object: FloatingObject, point: CGPoint)] = []
        for object in objects.sorted(by: { $0.id.ordinal < $1.id.ordinal }) {
            guard var point = zone.position(of: object, surface: surface) else { continue }
            if let label = zone.label?.insetBy(dx: -object.size, dy: -object.size), label.contains(point) {
                // Main objects make room, small ones step aside entirely.
                guard object.isMain, label.maxY < zone.size.height - zone.bottom else { continue }
                point.y = label.maxY
            }
            let touches = result.contains { hypot($0.point.x - point.x, $0.point.y - point.y) < ($0.object.size + object.size) / 2 + 10 }
            if !touches || object.isMain { result.append((object, point)) }
        }
        return result
    }
}

/// Flat drawings, on a unit square centred on the origin.
enum FloatingGlyph {
    struct Ink {
        let fill, line: Color
    }

    static func ink(dark: Bool) -> Ink {
        dark ? Ink(fill: RGB(0xD6EDF5).color, line: RGB(0x06202E).color) : Ink(fill: RGB(0xFFFFFF).color, line: RGB(0x123B4D).color)
    }

    /// Recognised residue is a filled shape; what the user must judge is only an outline.
    static func draw(_ group: ResidueGroup.ID, size: CGFloat, ink: Ink, dark: Bool, in context: GraphicsContext) {
        let line = StrokeStyle(lineWidth: max(1, size / 16), lineCap: .round, lineJoin: .round)
        let outline = group.needsDecision && dark ? ink.fill : ink.line
        func shape(_ path: Path) {
            let scaled = path.applying(CGAffineTransform(scaleX: size, y: size))
            if !group.needsDecision { context.fill(scaled, with: .color(ink.fill)) }
            context.stroke(scaled, with: .color(outline), style: line)
        }
        func detail(_ path: Path) {
            context.stroke(path.applying(CGAffineTransform(scaleX: size, y: size)), with: .color(outline), style: line)
        }
        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double = 0.08) -> Path {
            Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
        }
        func lines(_ points: [(Double, Double, Double)]) -> Path {
            Path { path in
                for (x, y, end) in points { path.move(to: CGPoint(x: x, y: y)); path.addLine(to: CGPoint(x: end, y: y)) }
            }
        }
        switch group.kind {
        case .cache:
            shape(Path(ellipseIn: CGRect(x: -0.45, y: -0.12, width: 0.52, height: 0.52)))
            shape(Path(ellipseIn: CGRect(x: 0.08, y: -0.34, width: 0.36, height: 0.36)))
            shape(Path(ellipseIn: CGRect(x: -0.24, y: -0.46, width: 0.22, height: 0.22)))
        case .logs:
            shape(rect(-0.36, -0.46, 0.72, 0.92))
            detail(lines([(-0.18, -0.2, 0.18), (-0.18, 0.02, 0.18), (-0.18, 0.24, 0.06)]))
        case .duplicates:
            shape(rect(-0.14, -0.46, 0.56, 0.7))
            shape(rect(-0.42, -0.24, 0.56, 0.7))
        case .installers:
            shape(rect(-0.44, -0.2, 0.88, 0.62))
            shape(rect(-0.48, -0.42, 0.96, 0.24, 0.05))
            detail(lines([(-0.12, 0.06, 0.12)]))
        case .leftovers:
            shape(gear)
            detail(Path(ellipseIn: CGRect(x: -0.14, y: -0.14, width: 0.28, height: 0.28)))
        case .developer:
            shape(rect(-0.46, -0.4, 0.92, 0.8, 0.12))
            detail(Path { path in
                path.addLines([CGPoint(x: -0.14, y: -0.16), CGPoint(x: -0.28, y: 0), CGPoint(x: -0.14, y: 0.16)])
                path.addLines([CGPoint(x: 0.14, y: -0.16), CGPoint(x: 0.28, y: 0), CGPoint(x: 0.14, y: 0.16)])
            })
        case .aiModels:
            for (x, y) in [(-0.44, -0.44), (0.04, -0.44), (-0.44, 0.04), (0.04, 0.04)] { shape(rect(x, y, 0.4, 0.4)) }
        case .media:
            shape(rect(-0.48, -0.36, 0.96, 0.72))
            detail(Path { path in
                path.addLines([CGPoint(x: -0.34, y: 0.2), CGPoint(x: -0.08, y: -0.08), CGPoint(x: 0.1, y: 0.1), CGPoint(x: 0.2, y: 0), CGPoint(x: 0.36, y: 0.2)])
            })
        }
    }

    private static let gear = Path { path in
        let teeth = 7
        for index in 0..<(teeth * 4) {
            let angle = Double(index) / Double(teeth * 4) * 2 * .pi
            let radius = index % 4 < 2 ? 0.48 : 0.34
            let point = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
    }
}
