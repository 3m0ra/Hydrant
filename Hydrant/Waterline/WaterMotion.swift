import AppKit
import SwiftUI

/// Tells whether moving the water is worth the energy: the window can be seen, the app is in use,
/// and the Mac is not saving power.
struct WaterMotionGate: NSViewRepresentable {
    @Binding var isOpen: Bool

    func makeNSView(context: Context) -> Probe { Probe { isOpen = $0 } }
    func updateNSView(_ view: Probe, context: Context) {}

    @MainActor final class Probe: NSView {
        private let report: (Bool) -> Void
        private var last: Bool?

        init(report: @escaping (Bool) -> Void) {
            self.report = report
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
                         NSWindow.willBeginSheetNotification, NSWindow.didEndSheetNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(changed), name: name, object: window)
            }
            for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification, .NSProcessInfoPowerStateDidChange] {
                NotificationCenter.default.addObserver(self, selector: #selector(changed), name: name, object: nil)
            }
            check()
        }

        /// The power notification may come from any thread.
        @objc nonisolated private func changed() { Task { @MainActor [weak self] in self?.check() } }

        private func check() {
            guard let window else { return }
            // Under a sheet the water would only distract.
            let isOpen = window.occlusionState.contains(.visible) && !window.isMiniaturized && window.attachedSheet == nil
                && NSApplication.shared.isActive && !ProcessInfo.processInfo.isLowPowerModeEnabled
            guard isOpen != last else { return }
            last = isOpen
            // Never while SwiftUI is still updating the hierarchy.
            Task { @MainActor [report] in report(isOpen) }
        }
    }
}

/// Redraws its content at a steady pace, or never at zero. `TimelineView` does the same with more than twice
/// the processor time, because it keeps the whole window awake between one frame and the next.
struct WaterTicker<Content: View>: View {
    let framesPerSecond: Double
    @ViewBuilder let content: (Date) -> Content
    @State private var date = Date()

    var body: some View {
        content(date).task(id: framesPerSecond) {
            while framesPerSecond > 0 {
                do { try await Task.sleep(for: .seconds(1 / framesPerSecond)) } catch { return }
                date = Date()
            }
        }
    }
}

/// Time as the water feels it. Changing speed bends the movement instead of making it jump.
/// Nothing observes it: it is read and advanced only while a frame is drawn.
@MainActor final class WaterClock {
    private(set) var time = 0.0
    private var last: Date?
    private var presence: [FloatingObject.ID: (object: FloatingObject, opacity: Double)] = [:]
    private var hasDrawn = false

    /// Seconds since the previous frame, never more than a tenth: pauses leave no trace.
    func advance(to date: Date, speed: Double) -> Double {
        let elapsed = min(0.1, max(0, last.map(date.timeIntervalSince) ?? 0))
        last = date
        time += elapsed * speed
        return elapsed
    }

    /// Objects fade in and out in under a second. Without motion they are simply there, or not.
    func visible(_ objects: [FloatingObject], elapsed: Double, animated: Bool) -> [(object: FloatingObject, opacity: Double)] {
        guard animated, hasDrawn else {
            hasDrawn = true
            presence = Dictionary(uniqueKeysWithValues: objects.map { ($0.id, ($0, 1)) })
            return objects.map { ($0, 1) }
        }
        let step = elapsed / 0.8
        let current = Set(objects.map(\.id))
        for object in objects { presence[object.id] = (object, min(1, (presence[object.id]?.opacity ?? 0) + step)) }
        for (id, entry) in presence where !current.contains(id) {
            presence[id] = entry.opacity > step ? (entry.object, entry.opacity - step) : nil
        }
        let leaving = presence.values.filter { !current.contains($0.object.id) }
        return objects.map { ($0, presence[$0.id]?.opacity ?? 1) } + leaving
    }
}
