#!/bin/bash
# Renders Brand SVG files to PNG with macOS itself. Usage: scripts/export-icons.sh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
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
echo "Exported to Brand/Exports and Brand/Previews"
