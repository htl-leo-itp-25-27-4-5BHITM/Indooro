import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Value types, id resolution and registry of the positioning seam (`add-positioning-strategy-interface`).
final class PositionEstimatingTests: XCTestCase {
    private func context() throws -> PositioningStrategyContext {
        PositioningStrategyContext(layout: try TestLayouts.demoSupermarket(beaconSpacing: 8))
    }

    func testBeaconObservationFromMeasurementRecord() {
        let record = MeasurementRecord(
            t: 12.5, source: .ranging, beacon: "B1", rssi: -63, accuracy: 2.5, proximity: .near, txPower: -59
        )
        let observation = BeaconObservation(record)
        XCTAssertEqual(observation.t, 12.5)
        XCTAssertEqual(observation.beacon, "B1")
        XCTAssertEqual(observation.source, .ranging)
        XCTAssertEqual(observation.rssi, -63)
        XCTAssertEqual(observation.accuracy, 2.5)
        XCTAssertEqual(observation.proximity, .near)
        XCTAssertEqual(observation.txPower, -59)

        let bare = BeaconObservation(MeasurementRecord(t: 1, source: .rssi, beacon: "B2", rssi: -70))
        XCTAssertNil(bare.accuracy)
        XCTAssertNil(bare.proximity)
        XCTAssertNil(bare.txPower)
    }

    // MARK: Resolution

    func testResolveDefault() {
        XCTAssertEqual(PositioningStrategyID.resolve(), .trilateration)
    }

    func testResolvePrecedence() {
        let env = [PositioningStrategyID.environmentVariable: "fromEnv"]
        XCTAssertEqual(PositioningStrategyID.resolve(option: "fromOption", environment: env, infoValue: "fromInfo").rawValue, "fromOption")
        XCTAssertEqual(PositioningStrategyID.resolve(environment: env, infoValue: "fromInfo").rawValue, "fromEnv")
        XCTAssertEqual(PositioningStrategyID.resolve(infoValue: "fromInfo").rawValue, "fromInfo")
    }

    func testResolveSkipsEmptyAndWhitespaceValues() {
        let env = [PositioningStrategyID.environmentVariable: "  "]
        XCTAssertEqual(PositioningStrategyID.resolve(option: "", environment: env, infoValue: "fromInfo").rawValue, "fromInfo")
        XCTAssertEqual(PositioningStrategyID.resolve(option: " ", environment: env, infoValue: ""), .trilateration)
    }

    func testEnvironmentVariableOnlyCountsWhenDebug() {
        let env = [PositioningStrategyID.environmentVariable: "fromEnv"]
        XCTAssertEqual(PositioningStrategyID.resolve(environment: env, infoValue: "fromInfo", debug: false).rawValue, "fromInfo")
        XCTAssertEqual(PositioningStrategyID.resolve(environment: env, debug: false), .trilateration)
    }

    func testAppFallsBackForUnknownAndReferenceOnly() {
        let unknown = PositioningStrategyID.resolveForApp(infoValue: "kalman2")
        XCTAssertEqual(unknown.id, .trilateration)
        XCTAssertEqual(unknown.warning, "unknown positioning strategy kalman2, using trilateration")

        let reference = PositioningStrategyID.resolveForApp(infoValue: "weightedCentroid")
        XCTAssertEqual(reference.id, .trilateration)
        XCTAssertEqual(reference.warning, "positioning strategy weightedCentroid is reference-only, using trilateration")

        let normal = PositioningStrategyID.resolveForApp(infoValue: "trilateration")
        XCTAssertEqual(normal.id, .trilateration)
        XCTAssertNil(normal.warning)
        XCTAssertNil(PositioningStrategyID.resolveForApp().warning)
    }

    // MARK: Registry

    func testAvailableIDsListWhatMakeCreates() throws {
        let context = try context()
        XCTAssertEqual(PositioningStrategyRegistry.availableIDs, [.trilateration, .weightedCentroid, .gridBayes])
        for id in PositioningStrategyRegistry.availableIDs {
            XCTAssertEqual(try PositioningStrategyRegistry.make(id: id, context: context).id, id)
        }
        XCTAssertEqual(PositioningStrategyRegistry.shared.appSelectableIDs, [.trilateration, .gridBayes])
    }

    func testMakeThrowsForUnknownIDAndListsKnownOnes() throws {
        let context = try context()
        XCTAssertThrowsError(try PositioningStrategyRegistry.make(id: PositioningStrategyID("kalman2"), context: context)) { error in
            XCTAssertEqual(
                error as? PositioningStrategyError,
                .unknown(id: "kalman2", known: ["trilateration", "weightedCentroid", "gridBayes"])
            )
        }
    }

    func testTestRegistryInstanceHoldsASecondStrategyWithoutTouchingProduction() throws {
        let context = try context()
        let registry = NearestBeaconStrategy.registry()
        XCTAssertTrue(registry.availableIDs.contains(NearestBeaconStrategy.strategyID))
        XCTAssertEqual(try registry.make(id: NearestBeaconStrategy.strategyID, context: context).id, NearestBeaconStrategy.strategyID)
        XCTAssertFalse(PositioningStrategyRegistry.availableIDs.contains(NearestBeaconStrategy.strategyID))
        XCTAssertFalse(registry.appSelectableIDs.contains(NearestBeaconStrategy.strategyID))
    }

    func testEstimateWithoutObservationsIsEmptyForEveryStrategy() throws {
        let context = try context()
        for id in PositioningStrategyRegistry.availableIDs {
            let estimate = try PositioningStrategyRegistry.make(id: id, context: context).estimate(at: 10)
            XCTAssertNil(estimate.point)
            XCTAssertNil(estimate.rawPoint)
            XCTAssertEqual(estimate.beaconsUsed, 0)
            XCTAssertEqual(estimate.confidence, 0)
            XCTAssertEqual(estimate.strategy, id)
        }
    }

    func testBeaconReadingsDefaultIsEmpty() throws {
        let strategy = NearestBeaconStrategy(context: try context())
        XCTAssertTrue(strategy.beaconReadings(at: 0).isEmpty)
    }
}
