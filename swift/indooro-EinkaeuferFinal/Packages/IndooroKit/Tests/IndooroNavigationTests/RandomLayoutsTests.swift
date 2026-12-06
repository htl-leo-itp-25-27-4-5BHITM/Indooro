import IndooroModels
import IndooroNavigationTestKit
import XCTest

final class RandomLayoutsTests: XCTestCase {
    func testSameSeedGivesEqualJSONBytes() {
        for seed: UInt64 in 0..<20 {
            var a = SplitMix64(seed: seed)
            var b = SplitMix64(seed: seed)
            XCTAssertEqual(RandomLayouts.make(rng: &a).json, RandomLayouts.make(rng: &b).json, "seed \(seed)")
        }
        var a = SplitMix64(seed: 1)
        var b = SplitMix64(seed: 2)
        XCTAssertNotEqual(RandomLayouts.make(rng: &a).json, RandomLayouts.make(rng: &b).json)
    }

    func testExactlyOneEntranceUniqueIdsAndLimits() {
        for seed: UInt64 in 0..<100 {
            var rng = SplitMix64(seed: seed)
            let layout = RandomLayouts.make(rng: &rng, maxGridSide: 20, maxElements: 30)
            XCTAssertEqual(layout.elements.filter { $0.type == "entrance" }.count, 1, "seed \(seed)")
            XCTAssertEqual(Set(layout.elements.map(\.id)).count, layout.elements.count, "seed \(seed)")
            XCTAssertTrue((6...20).contains(layout.gridWidth) && (6...20).contains(layout.gridHeight), "seed \(seed)")
            XCTAssertLessThanOrEqual(layout.elements.count, 31)
            let entrance = layout.elements.first { $0.type == "entrance" }
            XCTAssertEqual(entrance?.y, Double(layout.gridHeight - 1))
            XCTAssertEqual(layout.entrance.y, Float(layout.gridHeight - 1) + 0.5)
        }
    }

    func testDecodesAndBuildsGraphsForOneHundredSeeds() throws {
        for seed: UInt64 in 0..<100 {
            var rng = SplitMix64(seed: seed)
            let layout = RandomLayouts.make(rng: &rng, density: Double(seed % 10) / 9)
            let decoded = try JSONDecoder().decode(LayoutData.self, from: layout.json)
            XCTAssertEqual(decoded.elements.count, layout.elements.count)
            XCTAssertEqual(Int(decoded.gridSize.width), layout.gridWidth)
            _ = layout.graph()
        }
    }
}
