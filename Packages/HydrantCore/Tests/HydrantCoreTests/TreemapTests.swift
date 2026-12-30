import CoreGraphics
import Testing
@testable import HydrantCore

@Suite struct TreemapTests {
    @Test func tilesCoverTheAreaInProportion() {
        let values = [60.0, 25, 10, 4, 1, 0]
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 200)
        let tiles = Treemap.layout(values, in: bounds)
        #expect(tiles.count == values.count && tiles[5] == .zero)
        for (value, tile) in zip(values, tiles) {
            #expect(abs(Double(tile.width * tile.height) - value * 600) < 0.01)
            #expect(bounds.insetBy(dx: -0.01, dy: -0.01).contains(tile) || value == 0)
        }
        for i in 0..<5 { for j in (i + 1)..<5 {
            let overlap = tiles[i].intersection(tiles[j])
            #expect(overlap.isNull || overlap.width * overlap.height < 0.01)
        } }
    }

    @Test func emptyInput() {
        #expect(Treemap.layout([], in: .init(x: 0, y: 0, width: 1, height: 1)).isEmpty)
        #expect(Treemap.layout([1], in: .zero) == [.zero])
    }
}
