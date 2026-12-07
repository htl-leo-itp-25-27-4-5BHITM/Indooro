import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

final class WeightedCentroidTests: XCTestCase {
    private func context() throws -> PositioningStrategyContext {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: nil)
        var context = PositioningStrategyContext(layout: layout)
        context.beacons = [("W-A", SIMD2<Float>(0.5, 9.5)), ("W-B", SIMD2<Float>(4.5, 9.5))]
        return context
    }

    func testCentroidOfTwoEqualBeaconsIsTheNearestWalkableCellToTheMidpoint() throws {
        let context = try context()
        let strategy = try PositioningStrategyRegistry.make(id: .weightedCentroid, context: context)
        strategy.observe(BeaconObservation(t: 1, beacon: "W-A", source: .rssi, rssi: -65))
        strategy.observe(BeaconObservation(t: 1, beacon: "W-B", source: .rssi, rssi: -65))
        let estimate = strategy.estimate(at: 1.2)
        let raw = try XCTUnwrap(estimate.rawPoint)
        XCTAssertEqual(raw.x, 2.5, accuracy: 1e-5)
        XCTAssertEqual(raw.y, 9.5, accuracy: 1e-5)
        let point = try XCTUnwrap(estimate.point)
        let expected = try XCTUnwrap(WalkableProjector(graph: context.graph).project(SIMD2<Float>(2.5, 9.5))?.projectedPoint)
        XCTAssertEqual(point, expected)
        XCTAssertNil(estimate.aisleProbability)
        XCTAssertNil(estimate.aisleID)
        XCTAssertEqual(estimate.beaconsUsed, 2)
    }

    func testStrongerBeaconPullsTheCentroid() throws {
        let strategy = WeightedCentroidStrategy(context: try context())
        strategy.observe(BeaconObservation(t: 1, beacon: "W-A", source: .rssi, rssi: -55))
        strategy.observe(BeaconObservation(t: 1, beacon: "W-B", source: .rssi, rssi: -75))
        let raw = try XCTUnwrap(strategy.estimate(at: 1.1).rawPoint)
        XCTAssertLessThan(raw.x, 1.0)
    }

    func testStaleAndInvalidObservationsAreIgnored() throws {
        let strategy = WeightedCentroidStrategy(context: try context())
        strategy.observe(BeaconObservation(t: 1, beacon: "W-A", source: .rssi, rssi: 127))
        strategy.observe(BeaconObservation(t: 1, beacon: "W-B", source: .rssi, rssi: -60))
        XCTAssertEqual(strategy.estimate(at: 1.1).beaconsUsed, 1)
        XCTAssertEqual(strategy.estimate(at: 10).beaconsUsed, 0)
        XCTAssertNil(strategy.estimate(at: 10).point)
    }

    func testAppRejectsWeightedCentroid() {
        let resolved = PositioningStrategyID.resolveForApp(infoValue: "weightedCentroid")
        XCTAssertEqual(resolved.id, .trilateration)
        XCTAssertNotNil(resolved.warning)
        XCTAssertEqual(PositioningStrategyRegistry.shared.appSelectableIDs, [.trilateration, .gridBayes])
    }
}
