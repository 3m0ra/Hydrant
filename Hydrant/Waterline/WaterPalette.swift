import SwiftUI

/// The flat colours of the water. Text sits on all of them, so each one is checked for contrast.
struct WaterTones: Equatable, Sendable, VectorArithmetic {
    /// Three waves, from the farthest to the nearest, then the bands below the surface.
    var back, middle, front, deep: RGB

    init(back: RGB, middle: RGB, front: RGB, deep: RGB) { (self.back, self.middle, self.front, self.deep) = (back, middle, front, deep) }
    private init(_ back: UInt32, _ middle: UInt32, _ front: UInt32, deepened: UInt32) {
        let front = RGB(front)
        self.init(back: RGB(back), middle: RGB(middle), front: front, deep: front.mixed(with: RGB(deepened), 0.1))
    }

    static var zero: WaterTones { WaterTones(back: .zero, middle: .zero, front: .zero, deep: .zero) }
    static func + (a: Self, b: Self) -> Self { .init(back: a.back + b.back, middle: a.middle + b.middle, front: a.front + b.front, deep: a.deep + b.deep) }
    static func - (a: Self, b: Self) -> Self { .init(back: a.back - b.back, middle: a.middle - b.middle, front: a.front - b.front, deep: a.deep - b.deep) }
    mutating func scale(by factor: Double) { back.scale(by: factor); middle.scale(by: factor); front.scale(by: factor); deep.scale(by: factor) }
    var magnitudeSquared: Double { back.magnitudeSquared + middle.magnitudeSquared + front.magnitudeSquared + deep.magnitudeSquared }

    var all: [RGB] { [back, middle, front, deep] }

    static func of(_ clarity: WaterClarity, dark: Bool) -> WaterTones {
        if dark {
            return switch clarity {
            case .unknown: .init(0x38606F, 0x305666, 0x294C5C, deepened: 0x0C1724)
            case .crystalline: .init(0x0B7592, 0x0A6F8D, 0x086987, deepened: 0x00283A)
            case .good: .init(0x0F7679, 0x0D7073, 0x0A686C, deepened: 0x00282C)
            case .fair: .init(0x21765F, 0x1C6E5B, 0x176553, deepened: 0x00261C)
            case .cloudy: .init(0x656F35, 0x5D672F, 0x545D29, deepened: 0x181C08)
            case .heavy: .init(0x7E6844, 0x75603F, 0x6B5739, deepened: 0x241B10)
            }
        }
        return switch clarity {
        case .unknown: .init(0xDDF0F5, 0xC9E6EE, 0xA9D6E5, deepened: 0x4A8CA3)
        case .crystalline: .init(0xA1EAF8, 0x63D8F2, 0x19B9E6, deepened: 0x0077B6)
        case .good: .init(0xA4E9E8, 0x61D5D8, 0x20B8C5, deepened: 0x067C8A)
        case .fair: .init(0xB2E4D5, 0x7ACDBA, 0x48B7A4, deepened: 0x1F7F6F)
        case .cloudy: .init(0xDDE4B9, 0xC0C98C, 0xA5AF68, deepened: 0x6E7838)
        case .heavy: .init(0xEAD3AD, 0xD7B682, 0xC49A60, deepened: 0x8F6A34)
        }
    }
}
