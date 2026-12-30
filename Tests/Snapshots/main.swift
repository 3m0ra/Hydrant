import AppKit
import HydrantCore
import SwiftUI

// Renders the main screens to PNG files, off screen and on synthetic data only.
// Compiled together with the app sources by scripts/snapshots.sh.
@MainActor func pump(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }

@MainActor func capture(_ view: some View, _ name: String, dark: Bool, size: CGSize) {
    let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size),
                          styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
    window.orderBack(nil)
    pump(1)
    let content = window.contentView!
    let image = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
    window.effectiveAppearance.performAsCurrentDrawingAppearance { content.cacheDisplay(in: content.bounds, to: image) }
    try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2] + "/\(name).png"))
    window.close()
}

@MainActor func run() {
    NSApplication.shared.setActivationPolicy(.accessory)
    let model = AppModel()
    model.settings.largeFileMB = 1
    model.access.grant([URL(fileURLWithPath: CommandLine.arguments[1])])
    model.refreshVolume()
    let size = CGSize(width: 1000, height: 680)
    func shot(_ destination: Destination, _ name: String, dark: Bool = false) {
        model.destination = destination
        capture(RootView().environment(model), name, dark: dark, size: size)
    }
    shot(.cleanup(.system), "0-empty")
    model.analyze()
    while model.scan.isRunning || !model.hasScanned { pump(0.05) }
    model.findDuplicates()
    while model.duplicateProgress != nil { pump(0.05) }
    shot(.overview, "1-overview")
    shot(.overview, "1-overview-dark", dark: true)
    shot(.diskMap, "2-map")
    shot(.largeFiles, "3-large")
    shot(.duplicates, "4-duplicates")
    shot(.history, "5-history", dark: true)
    let tree = model.trees[0]
    let items = tree.largeFiles(.init(minimumBytes: 1_000_000)).compactMap { model.manualItem(tree: tree, index: $0) }
    capture(CleanupReviewSheet(plan: CleanupPlan(items: items)).environment(model), "6-review", dark: false, size: CGSize(width: 640, height: 520))
}
run()
