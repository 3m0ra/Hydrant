import AppKit
import SwiftUI

/// Everything sits on a 4 point grid.
enum Spacing {
    static let tiny: CGFloat = 4
    static let small: CGFloat = 8
    static let compact: CGFloat = 12
    static let medium: CGFloat = 16
    static let large: CGFloat = 24
    static let huge: CGFloat = 32
}

enum Radius {
    static let control: CGFloat = 8
    static let panel: CGFloat = 12
}

enum Metrics {
    static let window = CGSize(width: 1080, height: 720)
    static let minimumWindow = CGSize(width: 860, height: 560)
    static let sidebar: (min: CGFloat, ideal: CGFloat, max: CGFloat) = (180, 216, 260)
    static let inspector: (min: CGFloat, ideal: CGFloat, max: CGFloat) = (260, 290, 360)
    static let readableWidth: CGFloat = 900
}

enum Motion {
    static let hover = Animation.easeInOut(duration: 0.12)
    static let press = Animation.easeInOut(duration: 0.1)
    static let selection = Animation.easeInOut(duration: 0.18)
    static let panel = Animation.easeInOut(duration: 0.22)
    static let figure = Animation.easeInOut(duration: 0.55)
    static let level = Animation.easeInOut(duration: 1.1)
    static let clarity = Animation.easeInOut(duration: 1.4)
}

extension Font {
    /// The system typeface at a size of the scale. The only place where sizes become fonts.
    static func hydrant(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> Font { Font(NSFont.systemFont(ofSize: size, weight: weight)) }

    static let hydrantPercentage = Font.hydrant(76, .semibold).monospacedDigit()
    static let hydrantFigure = Font.hydrant(28, .semibold).monospacedDigit()
    static let hydrantTitle = Font.hydrant(26, .semibold)
    static let hydrantSection = Font.hydrant(17, .semibold)
}
