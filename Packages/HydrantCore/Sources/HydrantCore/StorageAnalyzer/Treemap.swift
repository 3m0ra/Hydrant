import CoreGraphics

/// Squarified treemap: areas proportional to values, tiles as square as possible.
public enum Treemap {
    /// `values` must be sorted from largest to smallest. Zero values get empty tiles.
    public static func layout(_ values: [Double], in bounds: CGRect) -> [CGRect] {
        let total = values.reduce(0, +)
        guard total > 0, bounds.width > 0, bounds.height > 0 else { return values.map { _ in .zero } }
        let scale = Double(bounds.width * bounds.height) / total
        let areas = values.map { $0 * scale }
        var result: [CGRect] = []
        result.reserveCapacity(values.count)
        var free = bounds
        var start = 0

        while start < areas.count {
            let side = Double(min(free.width, free.height))
            guard side > 0, areas[start] > 0 else { result.append(.zero); start += 1; continue }
            var end = start + 1
            var sum = areas[start]
            var ratio = worstRatio(largest: areas[start], smallest: areas[start], sum: sum, side: side)
            while end < areas.count, areas[end] > 0 {
                let next = worstRatio(largest: areas[start], smallest: areas[end], sum: sum + areas[end], side: side)
                if next > ratio { break }
                ratio = next
                sum += areas[end]
                end += 1
            }
            let thickness = sum / side
            var offset = 0.0
            let alongHeight = free.width >= free.height
            for area in areas[start..<end] {
                let length = area / thickness
                result.append(alongHeight
                    ? CGRect(x: free.minX, y: free.minY + offset, width: thickness, height: length)
                    : CGRect(x: free.minX + offset, y: free.minY, width: length, height: thickness))
                offset += length
            }
            free = alongHeight
                ? CGRect(x: free.minX + thickness, y: free.minY, width: max(0, free.width - thickness), height: free.height)
                : CGRect(x: free.minX, y: free.minY + thickness, width: free.width, height: max(0, free.height - thickness))
            start = end
        }
        return result
    }

    private static func worstRatio(largest: Double, smallest: Double, sum: Double, side: Double) -> Double {
        let square = side * side, total = sum * sum
        return max(square * largest / total, total / (square * smallest))
    }
}
