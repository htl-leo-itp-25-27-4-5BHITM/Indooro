import XCTest
@testable import IndooroNavigation

final class GridBayesConfigTests: XCTestCase {
    func testDefaultsEqualTheTableOfDesignD9() {
        let config = GridBayesConfig()
        XCTAssertEqual(config.offsetsDB, [-24, -21, -18, -15, -12, -9, -6, -3, 0, 3, 6, 9, 12, 15, 18, 21, 24])
        XCTAssertEqual(config.offsetDiffusion, 0.002)
        XCTAssertEqual(config.walkingSpeedMps, 1.3)
        XCTAssertEqual(config.sigmaDB, 7.0)
        XCTAssertEqual(config.detectionThresholdDBm, -95)
        XCTAssertEqual(config.missSigmaDB, 6.0)
        XCTAssertEqual(config.missWeight, 1.0)
        XCTAssertEqual(config.floorProbability, 1e-4)
        XCTAssertEqual(config.seedSigmaMeters, 1.5)
        XCTAssertEqual(config.confidenceRadiusMeters, 3.0)
        XCTAssertEqual(config.pullStrength, 4.0)
        XCTAssertEqual(config.epochSeconds, 1.0)
        XCTAssertEqual(config.nearFieldMeters, 0.3)
        XCTAssertEqual(config.validRSSIRange, -110 ... -20)
        let profile = StoreRadioProfile()
        XCTAssertEqual(profile.referenceRSSIDBm, -65)
        XCTAssertEqual(profile.pathLossExponent, 2.3)
        XCTAssertEqual(profile.shelfLossDBPerElement, 3.0)
        XCTAssertEqual(profile.maxShelfLossDB, 24.0)
        XCTAssertEqual(profile.origin, .assumedDefaults)
        XCTAssertNil(profile.fittedFromReportID)
        XCTAssertEqual(profile, .assumedDefaults)
    }

    func testReferenceOrder() {
        func pick(_ registry: Double?, _ byte: Int?, _ profileBeacon: Double?) -> Double {
            GridBayesReference.select(registry: registry, frameByte: byte, profileBeacon: profileBeacon, profileDefault: -65)
        }
        XCTAssertEqual(pick(-59, -62, -60), -59)
        XCTAssertEqual(pick(nil, -62, -60), -62)
        XCTAssertEqual(pick(nil, nil, -60), -60)
        XCTAssertEqual(pick(nil, nil, nil), -65)
        // invalid values of the first two levels are skipped (0 and positive values are no RSSI reference)
        XCTAssertEqual(pick(0, 5, -60), -60)
        XCTAssertEqual(pick(.nan, -130, nil), -65)
    }

    func testModelUsesTheSelectedReferencePerBeacon() throws {
        var profile = StoreRadioProfile()
        profile.perBeaconMeasuredPowerDbm = ["B2": -60]
        let layout = try GridBayesFixtures.layout(width: 8, height: 3, shelves: [], beacons: [("B1", 0.5, 1.5), ("B2", 7.5, 1.5), ("B3", 3.5, 0.5)])
        var context = PositioningStrategyContext(layout: layout)
        context.referenceRSSI = ["B1": -59]
        context.radioProfile = profile
        let model = try GridBayesEstimator.makeModel(context: context, cache: GridBayesModelCache())
        XCTAssertEqual(model.beacons.map(\.referenceRSSIDBm), [-59, -60, -65])
    }

    func testOriginIsVisibleInEveryEstimate() throws {
        let layout = try GridBayesFixtures.layout(width: 8, height: 3, shelves: [], beacons: [("B1", 0.5, 1.5), ("B2", 7.5, 1.5)])
        let estimator = try GridBayesEstimator(context: PositioningStrategyContext(layout: layout), cache: GridBayesModelCache())
        XCTAssertEqual(estimator.estimate(at: 0).parametersOrigin, .assumedDefaults, "also before the first fix")
        estimator.observe(BeaconObservation(t: 0.3, beacon: "B1", source: .rssi, rssi: -70))
        let estimate = estimator.estimate(at: 0.35)
        XCTAssertNotNil(estimate.point)
        XCTAssertEqual(estimate.parametersOrigin, .assumedDefaults)
    }

    func testDefaultStrategyIsStillTrilateration() {
        XCTAssertEqual(StabilizedNavigationConfig().positioningStrategy, .trilateration)
        XCTAssertEqual(StabilizedNavigationConfig.default.positioningStrategy, .trilateration)
        XCTAssertEqual(PositioningStrategyID.resolve(), .trilateration)
        XCTAssertEqual(PositioningStrategyID.resolveForApp().id, .trilateration)
        XCTAssertEqual(PositioningStrategyRegistry.shared.appSelectableIDs, [.trilateration, .gridBayes])
        XCTAssertEqual(StabilizedNavigationConfig().gridBayes, GridBayesConfig())
    }

    func testRegistryCreatesGridBayesAndRejectsAnUnbuildableModel() throws {
        XCTAssertTrue(PositioningStrategyRegistry.availableIDs.contains(.gridBayes))
        XCTAssertEqual(PositioningStrategyRegistry.shared.label(for: .gridBayes), "Gitter-Bayes (Test)")
        let layout = try GridBayesFixtures.layout(width: 8, height: 3, shelves: [(2, 1, 3, 1)], beacons: [("B1", 0.5, 1.5), ("B2", 7.5, 1.5)])
        let made = try PositioningStrategyRegistry.make(id: .gridBayes, context: PositioningStrategyContext(layout: layout))
        XCTAssertEqual(made.id, .gridBayes)

        let noBeacons = try GridBayesFixtures.layout(width: 8, height: 3, shelves: [], beacons: [])
        XCTAssertThrowsError(try PositioningStrategyRegistry.make(id: .gridBayes, context: PositioningStrategyContext(layout: noBeacons))) {
            XCTAssertEqual($0 as? GridBayesModel.BuildError, .noBeacons)
            XCTAssertTrue("\($0)".contains("no beacon"))
        }
        let walled = try GridBayesFixtures.layout(width: 3, height: 1, shelves: [(0, 0, 3, 1)], beacons: [("B1", 0.5, 0.5)])
        XCTAssertThrowsError(try PositioningStrategyRegistry.make(id: .gridBayes, context: PositioningStrategyContext(layout: walled))) {
            XCTAssertEqual($0 as? GridBayesModel.BuildError, .noWalkableCells)
        }
        // trilateration keeps working on the same contexts
        XCTAssertNoThrow(try PositioningStrategyRegistry.make(id: .trilateration, context: PositioningStrategyContext(layout: noBeacons)))
    }
}
