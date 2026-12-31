import AppKit
import SwiftUI

// Draws the overview scenarios straight into images: no window, no Dock icon, invented data only.
// Controls that belong to AppKit are not drawn this way. Compiled by scripts/render-waterline.sh.
@MainActor func render(_ view: some View, _ name: String, size: CGSize, dark: Bool) {
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).environment(\.colorScheme, dark ? .dark : .light)
        .environment(\.locale, Locale(identifier: "it")))
    renderer.scale = 2
    var image: CGImage?
    NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance { image = renderer.cgImage }
    guard let image, let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { print("✘ \(name)"); return }
    try! data.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + "/\(name).png"))
}
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.applicationIconImage = NSImage(contentsOfFile: CommandLine.arguments[2])
let full = CGSize(width: 864, height: 720)
for scenario in WaterlineScenario.allCases {
    render(OverviewContent(state: scenario.state) { _ in }, scenario.rawValue, size: full, dark: scenario.isDark)
}
for scenario in [WaterlineScenario.heavy, .fair, .firstLaunch, .simulation] {
    render(OverviewContent(state: scenario.state) { _ in }, scenario.rawValue + "-dark", size: full, dark: true)
}
render(OverviewContent(state: WaterlineScenario.heavy.state) { _ in }, "smallest", size: CGSize(width: 620, height: 508), dark: false)
render(OverviewContent(state: WaterlineScenario.fair.state) { _ in }, "largest", size: CGSize(width: 2_300, height: 1_300), dark: false)

// An upper bound for one frame: drawn by the processor at double resolution, everything included.
let water = WaterlineView(scene: WaterlineScenario.heavy.state.scene).frame(width: full.width, height: full.height)
let start = ContinuousClock.now
for _ in 0..<60 {
    let renderer = ImageRenderer(content: water)
    renderer.scale = 2
    _ = renderer.cgImage
}
print("One frame of water in memory: \((ContinuousClock.now - start) / 60)")
