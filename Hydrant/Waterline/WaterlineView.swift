import SwiftUI

/// What the water shows. Level, clarity, contents and activity never influence one another.
struct WaterScene: Equatable, Sendable {
    enum Activity: Equatable, Sendable { case calm, scanning, cleaning }

    /// Used share of the disk. Nil when the capacity is unknown: then there is no water at all.
    var level: Double?
    var residue = ResidueSummary()
    /// Level after a cleanup and an empty Trash. Always drawn as a forecast.
    var forecast: Double?
    var highlighted: Set<ResidueGroup.ID> = []
    var activity = Activity.calm
}

/// Fills its whole frame: the frame is the container. Purely decorative for VoiceOver,
/// which gets the same information from the text above it.
struct WaterlineView: View {
    let scene: WaterScene
    var clearWidth: CGFloat = 400
    var showsObjects = true
    /// Opens the section of a category. Nothing here can remove anything.
    var open: ((ResidueGroup.ID) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isGateOpen = false
    @State private var clock = WaterClock()

    /// Where the name of the dashed line goes: under it, on the left, never over the bottom line.
    static func forecastLabel(at level: Double, in size: CGSize) -> CGRect {
        CGRect(x: 24, y: min(size.height * (1 - level) + 6, size.height - 116), width: 136, height: 44)
    }

    var body: some View {
        GeometryReader { proxy in
            let zone = WaterZone(size: proxy.size, clearWidth: clearWidth, label: showsObjects ? scene.forecast.map { Self.forecastLabel(at: $0, in: proxy.size) } : nil)
            let objects = showsObjects ? FloatingLayout.objects(for: scene.residue, area: proxy.size) : []
            let moves = isGateOpen && !reduceMotion && scene.level != nil
            ZStack {
                WaterTicker(framesPerSecond: moves ? (scene.activity == .calm ? 15 : 30) : 0) { date in
                    WaterCanvas(level: scene.level ?? 0, tones: .of(scene.residue.clarity, dark: colorScheme == .dark),
                                energy: scene.activity == .calm ? 0 : 1, pull: scene.activity == .cleaning && !reduceMotion ? 1 : 0,
                                date: date, clock: clock, moves: moves, zone: zone, objects: objects,
                                highlighted: scene.highlighted, forecast: scene.forecast,
                                isDark: colorScheme == .dark, isStrong: contrast == .increased)
                        .animation(reduceMotion ? nil : Motion.clarity, value: scene.residue.clarity)
                        .animation(reduceMotion ? nil : Motion.clarity, value: scene.activity)
                        .animation(reduceMotion ? nil : Motion.level, value: scene.level)
                }
                .opacity(scene.level == nil ? 0 : 1)
                .allowsHitTesting(false)
                if let open, let level = scene.level {
                    let surface = proxy.size.height * (1 - level)
                    ForEach(FloatingLayout.placed(objects, in: zone, surface: surface).filter(\.object.isMain), id: \.object.id) { entry in
                        if let group = scene.residue.groups.first(where: { $0.id == entry.object.id.group }) {
                            FloatingHotspot(group: group) { open(group.id) }.position(entry.point)
                        }
                    }
                }
            }
        }
        .background(WaterMotionGate(isOpen: $isGateOpen).frame(width: 0, height: 0))
        .accessibilityHidden(true)
    }
}

/// Draws one frame. Only this view is redrawn while the water moves.
private struct WaterCanvas: View, Animatable {
    var level: Double
    var tones: WaterTones
    /// 0 at rest, 1 while Hydrant works.
    var energy: Double
    /// Strength of the vortex.
    var pull: Double
    let date: Date
    let clock: WaterClock
    let moves: Bool
    let zone: WaterZone
    let objects: [FloatingObject]
    let highlighted: Set<ResidueGroup.ID>
    let forecast: Double?
    let isDark: Bool
    let isStrong: Bool

    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, WaterTones>, AnimatablePair<Double, Double>> {
        get { .init(.init(level, tones), .init(energy, pull)) }
        set {
            level = newValue.first.first
            tones = newValue.first.second
            energy = newValue.second.first
            pull = newValue.second.second
        }
    }

    var body: some View {
        Canvas { context, size in MainActor.assumeIsolated { draw(in: context, size: size) } }
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let elapsed = clock.advance(to: date, speed: 1 + 1.2 * energy)
        let surface = size.height * (1 - level)
        guard level > 0 else { return }

        func wave(_ wave: WaterWave) -> [Double] {
            wave.offsets(width: size.width, time: clock.time,
                         amplitude: WaterWave.damped(wave.amplitude * (1 + 0.25 * energy), surface: surface, height: size.height))
        }
        let front = wave(.front)
        context.fill(Path(WaterWave.path(wave(.back), surface: surface, size: size)), with: .color(tones.back.color))
        context.fill(Path(WaterWave.path(wave(.middle), surface: surface, size: size)), with: .color(tones.middle.color))
        let body = Path(WaterWave.path(front, surface: surface, size: size))
        context.fill(body, with: .color(tones.front.color))

        // Two broad bands give depth without shading.
        let depth = size.height - surface
        if depth > 120 {
            var inside = context
            inside.clip(to: body)
            inside.fill(body, with: .color(tones.front.mixed(with: tones.middle, 0.38).color))
            for (share, tone) in [(0.36, tones.front), (0.7, tones.deep)] {
                let band = WaterWave.deep.offsets(width: size.width, time: clock.time + share * 60, amplitude: WaterWave.deep.amplitude)
                inside.fill(Path(WaterWave.path(band, surface: surface + depth * share, size: size)), with: .color(tone.color))
            }
        }
        if isStrong {
            let edge = Path { path in
                path.addLines(front.enumerated().map { CGPoint(x: Double($0.offset) * WaterWave.step, y: surface + $0.element) })
            }
            context.stroke(edge, with: .color((isDark ? Palette.text.dark : Palette.text.light).color), lineWidth: 1.5)
        }
        if pull > 0 { drawVortex(in: context, size: size, depth: depth) }
        drawObjects(in: context, size: size, surface: surface, front: front, elapsed: elapsed)
        if let forecast { drawForecast(forecast, in: context, size: size) }
    }

    private func drawObjects(in context: GraphicsContext, size: CGSize, surface: CGFloat, front: [Double], elapsed: Double) {
        let ink = FloatingGlyph.ink(dark: isDark)
        let shown = clock.visible(objects, elapsed: elapsed, animated: moves)
        let opacity = Dictionary(shown.map { ($0.object.id, $0.opacity) }, uniquingKeysWith: { first, _ in first })
        for (object, point) in FloatingLayout.placed(shown.map(\.object), in: zone, surface: surface) {
            let phase = object.across * 40
            var place = point
            place.y += sin(clock.time * 0.7 + phase) * 2
            if object.floats { place.y += WaterWave.height(front, at: point.x) - object.size * 0.12 }
            if pull > 0 {
                place.x += (size.width / 2 - place.x) * 0.1 * pull
                place.y += (size.height - zone.bottom - 26 - place.y) * 0.1 * pull
            }
            var layer = context
            layer.opacity = opacity[object.id] ?? 1
            layer.translateBy(x: place.x, y: place.y)
            if highlighted.contains(object.id.group), object.isMain {
                let ring = Path(ellipseIn: CGRect(x: -object.size * 0.95, y: -object.size * 0.95, width: object.size * 1.9, height: object.size * 1.9))
                layer.stroke(ring, with: .color(isDark ? ink.fill : ink.line), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            }
            layer.rotate(by: .degrees(sin(clock.time * 0.45 + phase * 1.7) * 4))
            FloatingGlyph.draw(object.id.group, size: object.size, ink: ink, dark: isDark, in: layer)
        }
    }

    private func drawForecast(_ level: Double, in context: GraphicsContext, size: CGSize) {
        let y = size.height * (1 - level)
        // It stops at the column of the text, unless the container is too narrow to have one.
        let side = (size.width - zone.clearWidth) / 2
        let spans: [(CGFloat, CGFloat)] = side > 40 ? [(0, side), (size.width - side, size.width)] : [(0, size.width)]
        let line = Path { path in
            for (start, end) in spans { path.move(to: CGPoint(x: start, y: y)); path.addLine(to: CGPoint(x: end, y: y)) }
        }
        context.stroke(line, with: .color((isDark ? Palette.text.dark : Palette.text.light).color.opacity(0.75)), style: StrokeStyle(lineWidth: 1.25, dash: [6, 5]))
    }

    /// Three flat arcs around the drain.
    private func drawVortex(in context: GraphicsContext, size: CGSize, depth: CGFloat) {
        guard depth > 40 else { return }
        var layer = context
        layer.opacity = 0.7 * pull
        layer.translateBy(x: size.width / 2, y: size.height - min(zone.bottom + 26, depth / 2))
        for index in 0..<3 {
            let width = min(size.width * 0.4, 46 + Double(index) * 34)
            let start = clock.time * 60 / Double(index + 1) + Double(index) * 80
            let arc = Path { path in
                path.addArc(center: .zero, radius: width / 2, startAngle: .degrees(start), endAngle: .degrees(start + 230), clockwise: false)
            }
            layer.stroke(arc.applying(CGAffineTransform(scaleX: 1, y: 0.28)), with: .color(tones.back.color), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }
}

/// The part of an object that answers to the pointer, larger than the drawing.
private struct FloatingHotspot: View {
    let group: ResidueGroup
    let open: () -> Void
    @State private var isShown = false
    @State private var isOver = false
    @State private var pending: Task<Void, Never>?

    var body: some View {
        Button(action: open) { Color.clear.frame(width: 40, height: 40).contentShape(.circle) }
            .buttonStyle(.plain)
            .focusable(false)
            .onHover(perform: hover)
            .popover(isPresented: $isShown, arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(group.id.kind.title).font(.headline)
                    Text("\(group.bytes.sizeText) · \(group.count) items").monospacedDigit().foregroundStyle(Color.hydrantTextSecondary)
                    Label(group.id.needsDecision ? "To evaluate" : "Recognized", systemImage: group.id.needsDecision ? "eye" : "checkmark.circle")
                        .font(.callout).foregroundStyle(Color.hydrantTextSecondary)
                    Button("View Details") { isShown = false; open() }.buttonStyle(.link)
                }
                .padding(Spacing.compact)
                .onHover(perform: hover)
            }
            .onDisappear { pending?.cancel() }
    }

    /// Waits a moment both ways, so that crossing the water opens nothing and the popover can be reached.
    private func hover(_ inside: Bool) {
        isOver = inside
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(inside ? 250 : 350))
            if !Task.isCancelled { isShown = isOver }
        }
    }
}
