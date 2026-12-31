import AppKit
import SwiftUI

/// A colour as plain numbers, so that contrast can be tested and water can blend smoothly.
struct RGB: Equatable, Sendable, VectorArithmetic {
    var red, green, blue: Double

    init(red: Double, green: Double, blue: Double) { (self.red, self.green, self.blue) = (red, green, blue) }
    init(_ hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    static var zero: RGB { RGB(red: 0, green: 0, blue: 0) }
    static func + (a: RGB, b: RGB) -> RGB { RGB(red: a.red + b.red, green: a.green + b.green, blue: a.blue + b.blue) }
    static func - (a: RGB, b: RGB) -> RGB { RGB(red: a.red - b.red, green: a.green - b.green, blue: a.blue - b.blue) }
    mutating func scale(by factor: Double) { red *= factor; green *= factor; blue *= factor }
    var magnitudeSquared: Double { red * red + green * green + blue * blue }

    func mixed(with other: RGB, _ amount: Double) -> RGB {
        var step = other - self
        step.scale(by: amount)
        return self + step
    }

    var color: Color { Color(red: red, green: green, blue: blue) }

    /// Relative luminance and contrast as defined by WCAG 2.
    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
    func contrast(with other: RGB) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

/// One role, with a value for each appearance. Increased contrast may use stronger ones.
struct Tone: Sendable {
    let light, dark, strongLight, strongDark: RGB

    init(_ light: UInt32, _ dark: UInt32, strong: (UInt32, UInt32)? = nil) {
        self.light = RGB(light)
        self.dark = RGB(dark)
        strongLight = RGB(strong?.0 ?? light)
        strongDark = RGB(strong?.1 ?? dark)
    }

    func value(dark isDark: Bool) -> RGB { isDark ? dark : light }

    var color: Color {
        let tone = self
        return Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua])
            let rgb = switch match {
            case .darkAqua: tone.dark
            case .accessibilityHighContrastAqua: tone.strongLight
            case .accessibilityHighContrastDarkAqua: tone.strongDark
            default: tone.light
            }
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        })
    }
}

/// Every colour of the interface. The red of the brand lives only in the icon.
enum Palette {
    static let background = Tone(0xF8FBFD, 0x0C1724)
    static let backgroundAlternate = Tone(0xEEF5F8, 0x101E2D)
    static let sidebar = Tone(0xF2F6F8, 0x101C29)
    static let surface = Tone(0xFFFFFF, 0x152536)
    static let surfaceAlternate = Tone(0xF5F8FA, 0x192D40)
    static let separator = Tone(0xDDE7EC, 0x293E50, strong: (0x637B88, 0x91AABB))

    static let text = Tone(0x102A3A, 0xEFF7FB, strong: (0x04141E, 0xFFFFFF))
    static let textSecondary = Tone(0x486270, 0xB1C6D5, strong: (0x2A4250, 0xDCEBF3))
    static let textTertiary = Tone(0x5A717E, 0x91AABB, strong: (0x3A525F, 0xC5D8E4))
    /// Quieter than `text`, but still readable on every colour the water can take.
    static let textOnWater = Tone(0x173444, 0xE8F4F9, strong: (0x04141E, 0xFFFFFF))

    static let accent = Tone(0x0077B6, 0x42C5EC)
    static let accentHover = Tone(0x00679E, 0x67D5F3)
    static let accentPressed = Tone(0x005987, 0x2FAFD6)
    static let onAccent = Tone(0xFFFFFF, 0x06202E)
    static let selection = Tone(0xDDF3FC, 0x193C51)
    static let onSelection = Tone(0x005B84, 0xA7E8FA)

    static let success = Tone(0x16805E, 0x4CC79C)
    static let caution = Tone(0xA06010, 0xE0A75A)
    static let failure = Tone(0xC43D42, 0xF08A8D)

    /// Data drawn as an area: folders deeper, files lighter.
    static let water = Tone(0x00B4D8, 0x1087A6)
    static let waterTrack = Tone(0xDCEFF5, 0x1D3548)
    static let mapFolder = Tone(0x8ADAED, 0x0B5F7C)
    static let mapFile = Tone(0xD3EEF6, 0x1A3D52)
}

extension Color {
    static let hydrantBackground = Palette.background.color
    static let hydrantBackgroundAlternate = Palette.backgroundAlternate.color
    static let hydrantSidebar = Palette.sidebar.color
    static let hydrantSurface = Palette.surface.color
    static let hydrantSurfaceAlternate = Palette.surfaceAlternate.color
    static let hydrantSeparator = Palette.separator.color
    static let hydrantText = Palette.text.color
    static let hydrantTextSecondary = Palette.textSecondary.color
    static let hydrantTextTertiary = Palette.textTertiary.color
    static let hydrantTextOnWater = Palette.textOnWater.color
    static let hydrantAccent = Palette.accent.color
    static let hydrantSelection = Palette.selection.color
    static let hydrantOnSelection = Palette.onSelection.color
    static let hydrantSuccess = Palette.success.color
    static let hydrantCaution = Palette.caution.color
    static let hydrantFailure = Palette.failure.color
    static let hydrantWater = Palette.water.color
    static let hydrantWaterTrack = Palette.waterTrack.color
}
