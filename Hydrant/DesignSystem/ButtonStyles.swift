import SwiftUI

/// The one main action of a screen. Never red, never used for something that cannot be undone.
struct HydrantPrimaryButtonStyle: ButtonStyle {
    var isLarge = false

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isLarge: isLarge) }

    private struct Face: View {
        let configuration: Configuration
        let isLarge: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let tone = configuration.isPressed ? Palette.accentPressed : isHovered ? Palette.accentHover : Palette.accent
            configuration.label
                .font(.hydrant(isLarge ? 14 : 13, .medium))
                .lineLimit(1)
                .padding(.horizontal, isLarge ? 20 : 12)
                .frame(minHeight: isLarge ? 34 : 24)
                .foregroundStyle(isEnabled ? Palette.onAccent.color : .hydrantTextTertiary)
                .background(isEnabled ? tone.color : .hydrantWaterTrack, in: .rect(cornerRadius: isLarge ? Radius.control : 6))
                .contentShape(.rect(cornerRadius: Radius.control))
                .onHover { isHovered = $0 }
                .animation(Motion.hover, value: isHovered)
                .animation(Motion.press, value: configuration.isPressed)
        }
    }
}

/// A quiet action that sits directly on the water.
struct HydrantWaterButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.hydrant(13, .medium))
                .padding(.horizontal, 10)
                .frame(minHeight: 26)
                .foregroundStyle(Color.hydrantText.opacity(isEnabled ? 1 : 0.5))
                .background(Color.hydrantText.opacity(configuration.isPressed ? 0.16 : isHovered ? 0.1 : 0), in: .rect(cornerRadius: 6))
                .contentShape(.rect(cornerRadius: 6))
                .onHover { isHovered = $0 }
                .animation(Motion.hover, value: isHovered)
        }
    }
}

extension ButtonStyle where Self == HydrantPrimaryButtonStyle {
    static var hydrantPrimary: HydrantPrimaryButtonStyle { .init() }
    static var hydrantPrimaryLarge: HydrantPrimaryButtonStyle { .init(isLarge: true) }
}

extension ButtonStyle where Self == HydrantWaterButtonStyle {
    static var hydrantOnWater: HydrantWaterButtonStyle { .init() }
}
