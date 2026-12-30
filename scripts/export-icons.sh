#!/bin/bash
# Renders Brand SVG files to PNG, and icon A to the app icon formats, with macOS itself. Usage: scripts/export-icons.sh
set -euo pipefail
cd "$(dirname "$0")/.."
set=Hydrant/Resources/Assets.xcassets/AppIcon.appiconset
iconset=build/AppIcon.iconset
mkdir -p "$set" "$iconset"
python3 Brand/Sources/generate.py
cat > build/render.swift <<'S'
import AppKit
func bitmap(_ w: Int, _ h: Int, _ draw: () -> Void) -> NSBitmapImageRep {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    NSGraphicsContext.current!.imageInterpolation = .high
    draw(); NSGraphicsContext.restoreGraphicsState(); return r
}
func save(_ r: NSBitmapImageRep, _ path: String) { try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path)) }
let names = ["icon-a-flat", "icon-b-dimensional", "icon-c-vintage"]
var masters: [NSImage] = []
for name in names {
    let source = NSImage(contentsOfFile: "Brand/Sources/\(name).svg")!
    let master = bitmap(1024, 1024) { source.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024)) }
    save(master, "Brand/Exports/\(name)-1024.png")
    let image = NSImage(size: NSSize(width: 1024, height: 1024)); image.addRepresentation(master); masters.append(image)
}
let mono = NSImage(contentsOfFile: "Brand/Logo/hydrant-symbol-mono.svg")!
save(bitmap(512, 512) { mono.draw(in: NSRect(x: 0, y: 0, width: 512, height: 512)) }, "Brand/Exports/hydrant-symbol-mono-512.png")
// App icon: every size is drawn from the vector, never scaled down from a larger bitmap.
let adopted = NSImage(contentsOfFile: "Brand/Sources/icon-a-flat.svg")!
func icon(_ pixels: Int) -> NSBitmapImageRep {
    bitmap(pixels, pixels) { adopted.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels)) }
}
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        save(icon(points * scale), "Hydrant/Resources/Assets.xcassets/AppIcon.appiconset/\(name)")
        save(icon(points * scale), "build/AppIcon.iconset/\(name)")
    }
}
save(icon(1024), "Brand/AppIcon/AppIcon-1024.png")
let logo = NSImage(contentsOfFile: "Brand/Logo/hydrant-logo.svg")!
save(bitmap(1024, 1024) { logo.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024)) }, "Brand/Exports/hydrant-logo-1024.png")
// Mock Dock, light and dark, plus the smallest sizes enlarged without smoothing.
save(bitmap(1200, 620) {
    for (row, white) in [(310.0, 0.90), (0.0, 0.12)] {
        NSColor(white: white, alpha: 1).setFill(); NSRect(x: 0, y: row, width: 1200, height: 310).fill()
        NSColor(white: white > 0.5 ? 1 : 0.24, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 40, y: row + 70, width: 560, height: 170), xRadius: 40, yRadius: 40).fill()
        for i in 0..<4 {
            let tile = NSRect(x: 60 + Double(i) * 130, y: row + 90, width: 130, height: 130)
            if i == 1 { adopted.draw(in: tile) } else {
                NSColor(white: white > 0.5 ? 0.82 : 0.4, alpha: 1).setFill()
                NSBezierPath(roundedRect: tile.insetBy(dx: 12.7, dy: 12.7), xRadius: 23, yRadius: 23).fill()
            }
        }
        NSGraphicsContext.current!.imageInterpolation = .none
        for (i, size) in [32, 16].enumerated() {
            let small = NSImage(size: NSSize(width: size, height: size)); small.addRepresentation(icon(size))
            small.draw(in: NSRect(x: 650 + Double(i) * 270, y: row + 27, width: 256, height: 256))
        }
        NSGraphicsContext.current!.imageInterpolation = .high
    }
}, "Brand/Previews/app-icon.png")
// Comparison: large, then Dock size on light and dark, then small sizes.
save(bitmap(1500, 1010) {
    NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 1500, height: 1010).fill()
    NSColor(white: 0.86, alpha: 1).setFill(); NSRect(x: 0, y: 190, width: 1500, height: 180).fill()
    NSColor(white: 0.13, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: 1500, height: 190).fill()
    for (i, image) in masters.enumerated() {
        let x = Double(i) * 500
        image.draw(in: NSRect(x: x, y: 440, width: 500, height: 500))
        for y in [215.0, 30.0] {
            var left = x + 40
            for size in [128.0, 64, 32, 16] { image.draw(in: NSRect(x: left, y: y + (128 - size) / 2, width: size, height: size)); left += size + 30 }
        }
        ("ABC".map(String.init)[i] as NSString).draw(at: NSPoint(x: x + 240, y: 950), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 36), .foregroundColor: NSColor.black])
    }
}, "Brand/Previews/variants.png")
S
swift build/render.swift
iconutil -c icns "$iconset" -o Brand/AppIcon/AppIcon.icns
echo "Exported to Brand and to the asset catalog"
