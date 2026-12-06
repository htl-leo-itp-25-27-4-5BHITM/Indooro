import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Reference strategy `weightedCentroid` (spec: "A weighted-centroid reference strategy exists for benchmarks").
final class WeightedCentroidTests: XCTestCase {
    private func context(beacons: [(String, SIMD2<Float>)]) throws -> PositioningStrategyContext {
        let room = try SquareRoom.context()
        return PositioningStrategyContext(
            beacons: beacons.map { (name: $0.0, point: $0.1) }, graph: room.graph, bounds: room.bounds, config: room.config
        )
    }

    func testCentroidOfTwoEqualBeaconsIsTheNearestWalkablePointToTheMiddle() throws {
        let strategy = WeightedCentroidStrategy(context: try context(beacons: [("A", SIMD2(0, 0)), ("B", SIMD2(4, 0))]))
        strategy.observe(BeaconObservation(t: 1, beacon: "A", source: .rssi, rssi: -70))
        strategy.observe(BeaconObservation(t: 1.1, beacon: "B", source: .ranging, rssi: -70, accuracy: 2))
        let estimate = strategy.estimate(at: 1.5)
        let raw = try XCTUnwrap(estimate.rawPoint)
        XCTAssertEqual(raw.x, 2, accuracy: 1e-4)
        XCTAssertEqual(raw.y, 0, accuracy: 1e-4)
        let point = try XCTUnwrap(estimate.point)
        XCTAssertEqual(point.x, 2, accuracy: 0.51)
        XCTAssertLessThan(simd_length(point - SIMD2(2, 0)), 0.75)
        XCTAssertNil(estimate.aisleProbability)
        XCTAssertNil(estimate.aisleID)
        XCTAssertNil(estimate.spreadMeters)
        XCTAssertEqual(estimate.beaconsUsed, 2)
        XCTAssertEqual(estimate.strategy, .weightedCentroid)
    }

    func testStrongerBeaconPullsTheCentroid() throws {
        let strategy = WeightedCentroidStrategy(context: try context(beacons: [("A", SIMD2(0, 0)), ("B", SIMD2(4, 0))]))
        strategy.observe(BeaconObservation(t: 1, beacon: "A", source: .rssi, rssi: -60))
        strategy.observe(BeaconObservation(t: 1, beacon: "B", source: .rssi, rssi: -70))
        let raw = try XCTUnwrap(strategy.estimate(at: 1.2).rawPoint)
        XCTAssertLessThan(raw.x, 1)
    }

    func testOnlyTheFourStrongestBeaconsCountAndStaleOnesDrop() throws {
        let room = try SquareRoom.context()
        let strategy = WeightedCentroidStrategy(context: room)
        for (index, beacon) in room.beacons.enumerated() {
            strategy.observe(BeaconObservation(t: 1, beacon: beacon.name, source: .rssi, rssi: -60 - index))
        }
        XCTAssertEqual(strategy.estimate(at: 1.2).beaconsUsed, 4)
        XCTAssertEqual(strategy.estimate(at: 10).beaconsUsed, 0)
        XCTAssertNil(strategy.estimate(at: 10).point)
    }

    func testInvalidRSSIIsIgnoredAndResetForgets() throws {
        let strategy = WeightedCentroidStrategy(context: try context(beacons: [("A", SIMD2(1, 1))]))
        strategy.observe(BeaconObservation(t: 1, beacon: "A", source: .rssi, rssi: 127))
        strategy.observe(BeaconObservation(t: 1, beacon: "A", source: .rssi, rssi: 0))
        XCTAssertNil(strategy.estimate(at: 1.1).point)
        strategy.observe(BeaconObservation(t: 1, beacon: "A", source: .rssi, rssi: -65))
        XCTAssertNotNil(strategy.estimate(at: 1.1).point)
        strategy.reset()
        XCTAssertNil(strategy.estimate(at: 1.1).point)
    }

    func testIsCreatedByTheRegistryButNotSelectableByTheApp() throws {
        let strategy = try PositioningStrategyRegistry.make(id: .weightedCentroid, context: try SquareRoom.context())
        XCTAssertTrue(strategy is WeightedCentroidStrategy)
        let resolved = PositioningStrategyRegistry.instance.resolveForApp(infoValue: "weightedCentroid", debug: true)
        XCTAssertEqual(resolved.id, .trilateration)
        XCTAssertEqual(resolved.message, "configured positioning strategy weightedCentroid is reference-only")
    }
}
