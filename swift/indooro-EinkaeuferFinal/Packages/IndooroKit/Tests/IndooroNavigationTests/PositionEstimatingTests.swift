import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Value types, configuration resolution and registry of the positioning seam (`add-positioning-strategy-interface`).
final class PositionEstimatingTests: XCTestCase {
    // MARK: Observation value types

    func testBeaconObservationCopiesEveryFieldOfAMeasurementRecord() {
        let record = MeasurementRecord(
            t: 12.5, source: .ranging, beacon: "B7", rssi: -71, accuracy: 3.25, proximity: .near, txPower: -59
        )
        let observation = BeaconObservation(record)
        XCTAssertEqual(observation.t, 12.5)
        XCTAssertEqual(observation.beacon, "B7")
        XCTAssertEqual(observation.source, .ranging)
        XCTAssertEqual(observation.rssi, -71)
        XCTAssertEqual(observation.accuracy, 3.25)
        XCTAssertEqual(observation.proximity, .near)
        XCTAssertEqual(observation.txPower, -59)
    }

    func testBeaconObservationFromMinimalRecordKeepsOptionalsNil() {
        let observation = BeaconObservation(MeasurementRecord(t: 1, source: .rssi, beacon: "B1", rssi: -80))
        XCTAssertNil(observation.accuracy)
        XCTAssertNil(observation.proximity)
        XCTAssertNil(observation.txPower)
        XCTAssertEqual(observation.source, .rssi)
    }

    func testPositionEstimateDefaultsAreEmpty() {
        let estimate = PositionEstimate(t: 3, strategy: .trilateration)
        XCTAssertNil(estimate.point)
        XCTAssertNil(estimate.rawPoint)
        XCTAssertEqual(estimate.confidence, 0)
        XCTAssertEqual(estimate.beaconsUsed, 0)
        XCTAssertFalse(estimate.wasHeld)
        XCTAssertNil(estimate.spreadMeters)
        XCTAssertNil(estimate.aisleID)
        XCTAssertNil(estimate.aisleProbability)
    }

    func testStrategyIDRoundTripsThroughCodable() throws {
        let data = try JSONEncoder().encode([PositioningStrategyID.trilateration])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "[\"trilateration\"]")
        XCTAssertEqual(try JSONDecoder().decode([PositioningStrategyID].self, from: data), [.trilateration])
    }

    // MARK: Resolution (precedence: option, DEBUG environment, Info.plist, default)

    private let key = PositioningStrategyID.environmentKey

    func testResolveWithoutAnyConfigurationGivesTrilateration() {
        XCTAssertEqual(PositioningStrategyID.resolve(), .trilateration)
        XCTAssertEqual(PositioningStrategyID.resolve(option: nil, environment: [:], infoValue: nil, debug: true), .trilateration)
    }

    func testOptionBeatsEnvironmentAndInfoPlist() {
        let id = PositioningStrategyID.resolve(option: "a", environment: [key: "b"], infoValue: "c", debug: true)
        XCTAssertEqual(id.rawValue, "a")
    }

    func testEnvironmentBeatsInfoPlistInDebug() {
        let id = PositioningStrategyID.resolve(option: nil, environment: [key: "b"], infoValue: "c", debug: true)
        XCTAssertEqual(id.rawValue, "b")
    }

    func testEnvironmentIsIgnoredWhenNotDebug() {
        let id = PositioningStrategyID.resolve(option: nil, environment: [key: "b"], infoValue: "c", debug: false)
        XCTAssertEqual(id.rawValue, "c")
        XCTAssertEqual(PositioningStrategyID.resolve(option: nil, environment: [key: "b"], infoValue: nil, debug: false), .trilateration)
    }

    func testInfoPlistValueIsUsedWithoutOptionAndEnvironment() {
        XCTAssertEqual(PositioningStrategyID.resolve(infoValue: "weightedCentroid").rawValue, "weightedCentroid")
    }

    func testEmptyAndBlankValuesAreSkipped() {
        XCTAssertEqual(PositioningStrategyID.resolve(option: "", environment: [key: ""], infoValue: "", debug: true), .trilateration)
        XCTAssertEqual(PositioningStrategyID.resolve(option: "  ", environment: [key: "b"], infoValue: "c", debug: true).rawValue, "b")
        XCTAssertEqual(PositioningStrategyID.resolve(option: "", environment: [key: " \n"], infoValue: "c", debug: true).rawValue, "c")
    }

    func testValuesAreTrimmed() {
        XCTAssertEqual(PositioningStrategyID.resolve(option: " trilateration\n"), .trilateration)
    }

    // MARK: Registry

    func testProductionRegistryListsTrilaterationAndTheReference() {
        XCTAssertEqual(PositioningStrategyRegistry.availableIDs, [.trilateration, .weightedCentroid])
        XCTAssertEqual(PositioningStrategyRegistry.instance.appSelectableIDs, [.trilateration])
    }

    func testMakeCreatesTrilateration() throws {
        let strategy = try PositioningStrategyRegistry.make(id: .trilateration, context: try SquareRoom.context())
        XCTAssertEqual(strategy.id, .trilateration)
        XCTAssertTrue(strategy is TrilaterationStrategy)
    }

    func testMakeThrowsForUnknownIdAndListsKnownIds() throws {
        let context = try SquareRoom.context()
        XCTAssertThrowsError(try PositioningStrategyRegistry.make(id: PositioningStrategyID(rawValue: "kalman2"), context: context)) { error in
            XCTAssertEqual(
                error as? PositioningStrategyError,
                .unknown(id: PositioningStrategyID(rawValue: "kalman2"), known: [.trilateration, .weightedCentroid])
            )
            XCTAssertTrue("\(error)".contains("kalman2"))
            XCTAssertTrue("\(error)".contains("trilateration"))
        }
    }

    func testTestRegistryInstanceCanRegisterASecondStrategy() throws {
        var registry = PositioningStrategyRegistryInstance()
        registry.register(.init(id: .trilateration, label: "t", appSelectable: true) { TrilaterationStrategy(context: $0) })
        NearestBeaconStrategy.register(in: &registry)
        XCTAssertEqual(registry.availableIDs, [.trilateration, NearestBeaconStrategy.strategyID])
        let second = try registry.make(id: NearestBeaconStrategy.strategyID, context: try SquareRoom.context())
        XCTAssertEqual(second.id, NearestBeaconStrategy.strategyID)
        // The production registry is untouched.
        XCTAssertFalse(PositioningStrategyRegistry.availableIDs.contains(NearestBeaconStrategy.strategyID))
    }

    func testAppResolutionFallsBackForUnknownAndReferenceOnlyIds() {
        let registry = PositioningStrategyRegistry.instance
        let none = registry.resolveForApp(debug: false)
        XCTAssertEqual(none.id, .trilateration)
        XCTAssertNil(none.message)

        let unknown = registry.resolveForApp(infoValue: "kalman2", debug: false)
        XCTAssertEqual(unknown.id, .trilateration)
        XCTAssertEqual(unknown.message, "unknown positioning strategy kalman2")

        let reference = registry.resolveForApp(infoValue: "weightedCentroid", debug: false)
        XCTAssertEqual(reference.id, .trilateration)
        XCTAssertEqual(reference.message, "configured positioning strategy weightedCentroid is reference-only")

        let known = registry.resolveForApp(infoValue: "trilateration", debug: false)
        XCTAssertEqual(known.id, .trilateration)
        XCTAssertNil(known.message)
    }

    func testDiagnosticDefaultIsEmpty() throws {
        let strategy = NearestBeaconStrategy(context: try SquareRoom.context())
        XCTAssertTrue(strategy.beaconReadings(at: 0).isEmpty)
    }
}
