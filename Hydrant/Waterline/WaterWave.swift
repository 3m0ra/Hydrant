import CoreGraphics
import Foundation

/// One layer of the surface: a few sines of unrelated lengths, so the shape never looks mechanical.
struct WaterWave: Sendable {
    let amplitude: Double
    /// Points between two crests. Fixed, so resizing the window does not stretch the water.
    let length: Double
    /// Seconds a crest takes to travel its own length.
    let period: Double
    let direction: Double
    let seed: Double

    static let back = WaterWave(amplitude: 12, length: 520, period: 22, direction: 1, seed: 3.6)
    static let middle = WaterWave(amplitude: 9, length: 430, period: 16, direction: -1, seed: 2.9)
    static let front = WaterWave(amplitude: 7, length: 340, period: 13, direction: 1, seed: 5.1)
    /// Slow bands below the surface.
    static let deep = WaterWave(amplitude: 14, length: 900, period: 40, direction: -1, seed: 1.6)

    private static let parts: [(frequency: Double, weight: Double, shift: Double)] = [(1, 0.62, 0), (1.73, 0.26, 1.9), (2.41, 0.12, 4.1)]
    static let step = 8.0

    /// Height of the surface every `step` points. The average is exactly zero,
    /// so the water always stands at the level it represents.
    func offsets(width: Double, time: Double, amplitude: Double) -> [Double] {
        let count = max(2, Int((width / Self.step).rounded(.up)) + 1)
        let turn = 2 * Double.pi
        let phase = direction * time * turn / period
        var result = [Double](repeating: 0, count: count)
        var sum = 0.0
        for index in 0..<count {
            let x = Double(index) * Self.step
            var value = 0.0
            for part in Self.parts {
                value += part.weight * sin(part.frequency * (x * turn / length - phase) + part.shift + seed)
            }
            result[index] = value * amplitude
            sum += result[index]
        }
        let mean = sum / Double(count)
        for index in 0..<count { result[index] -= mean }
        return result
    }

    /// Waves calm down close to an empty or a full container, so nothing spills over.
    /// An offset may reach twice the amplitude once centred, hence the half.
    static func damped(_ amplitude: Double, surface: Double, height: Double) -> Double {
        min(amplitude, max(0, min(surface, height - surface)) / 2)
    }

    static func height(_ offsets: [Double], at x: Double) -> Double {
        guard !offsets.isEmpty else { return 0 }
        let position = min(max(0, x / step), Double(offsets.count - 1))
        let index = min(Int(position), offsets.count - 1), next = min(index + 1, offsets.count - 1)
        return offsets[index] + (offsets[next] - offsets[index]) * (position - Double(index))
    }

    static func path(_ offsets: [Double], surface: Double, size: CGSize) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: size.height))
        for (index, offset) in offsets.enumerated() { path.addLine(to: CGPoint(x: Double(index) * step, y: surface + offset)) }
        path.addLine(to: CGPoint(x: Double(offsets.count - 1) * step, y: size.height))
        path.closeSubpath()
        return path
    }
}
