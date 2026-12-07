import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

final class TrilaterationStrategyTests: XCTestCase {
    private func layout() throws -> LayoutData {
        try TestLayouts.demoSupermarket(beaconSpacing: 8)
    }

    private func makeContext(_ layout: LayoutData, config: StabilizedNavigationConfig = .default) -> PositioningStrategyContext {
        PositioningStrategyContext(layout: layout, config: config)
    }

    /// The four beacons around the aisle point (8, 9.5): the demo layout has beacons at 4/12 x 4/12 (spacing 8).
    private func square(_ context: PositioningStrategyContext) -> [(name: String, point: SIMD2<Float>)] {
        context.beacons.filter { ($0.point.x == 4 || $0.point.x == 12) && ($0.point.y == 4 || $0.point.y == 12) }
    }

    private func ranging(_ beacon: String, distance: Double, at t: TimeInterval) -> BeaconObservation {
        BeaconObservation(t: t, beacon: beacon, source: .ranging, rssi: -60, accuracy: distance, proximity: .near)
    }

    func testEstimateWithoutObservations() throws {
        let strategy = TrilaterationStrategy(context: makeContext(try layout()))
        let estimate = strategy.estimate(at: 5)
        XCTAssertNil(estimate.point)
        XCTAssertNil(estimate.rawPoint)
        XCTAssertEqual(estimate.beaconsUsed, 0)
        XCTAssertEqual(estimate.confidence, 0)
        XCTAssertFalse(estimate.wasHeld)
        XCTAssertEqual(estimate.strategy, .trilateration)
    }

    func testOptionalFieldsStayEmpty() throws {
        let context = makeContext(try layout())
        let strategy = TrilaterationStrategy(context: context)
        let truth = SIMD2<Float>(8, 9.5)
        let beacons = square(context)
        XCTAssertEqual(beacons.count, 4)
        var last = strategy.estimate(at: 0)
        for step in 1...6 {
            let t = Double(step) * 0.35
            for beacon in beacons {
                strategy.observe(ranging(beacon.name, distance: Double(simd_length(beacon.point - truth)), at: t))
            }
            last = strategy.estimate(at: t)
            XCTAssertNil(last.spreadMeters)
            XCTAssertNil(last.aisleID)
            XCTAssertNil(last.aisleProbability)
        }
        XCTAssertEqual(last.beaconsUsed, 4)
        XCTAssertGreaterThan(last.confidence, 0)
    }

    func testFourBeaconSquareGivesPointNearTruth() throws {
        let context = makeContext(try layout())
        let strategy = TrilaterationStrategy(context: context)
        let truth = SIMD2<Float>(8, 9.5)
        var last: PositionEstimate?
        for step in 1...8 {
            let t = Double(step) * 0.35
            for beacon in square(context) {
                strategy.observe(ranging(beacon.name, distance: Double(simd_length(beacon.point - truth)), at: t))
            }
            last = strategy.estimate(at: t)
        }
        let raw = try XCTUnwrap(last?.rawPoint)
        XCTAssertLessThan(simd_length(raw - truth), 0.5)
        XCTAssertNotNil(last?.point)
    }

    func testRSSIOfZeroAnd127AreDropped() throws {
        let context = makeContext(try layout())
        let strategy = TrilaterationStrategy(context: context)
        let names = Array(context.beacons.prefix(4)).map(\.name)
        for name in names {
            strategy.observe(BeaconObservation(t: 1, beacon: name, source: .rssi, rssi: 0))
            strategy.observe(BeaconObservation(t: 1, beacon: name, source: .rssi, rssi: 127))
        }
        let estimate = strategy.estimate(at: 1.35)
        XCTAssertEqual(estimate.beaconsUsed, 0)
        XCTAssertNil(estimate.rawPoint)
    }

    func testRSSIObservationsBecomeMeasurementsAtTick() throws {
        let context = makeContext(try layout())
        let strategy = TrilaterationStrategy(context: context)
        for beacon in square(context) {
            for sample in 0..<4 {
                strategy.observe(BeaconObservation(t: 1 + Double(sample) * 0.05, beacon: beacon.name, source: .rssi, rssi: -68, txPower: -70))
            }
        }
        let estimate = strategy.estimate(at: 1.3)
        XCTAssertEqual(estimate.beaconsUsed, 4)
        XCTAssertNotNil(estimate.rawPoint)
        let readings = strategy.beaconReadings(at: 1.3)
        XCTAssertEqual(readings.count, 4)
        let reading = try XCTUnwrap(readings[square(context)[0].name])
        XCTAssertEqual(reading.rssi, -68)
        XCTAssertEqual(reading.txPower, -70)
    }

    func testRangingObservationStoredWithRangingQuality() throws {
        let context = makeContext(try layout())
        let store = BeaconMeasurementStore(config: context.config.beacon)
        let strategy = TrilaterationStrategy(context: context, store: store)
        let name = context.beacons[0].name
        strategy.observe(BeaconObservation(t: 1, beacon: name, source: .ranging, rssi: -61, accuracy: 3.2, proximity: .near))
        let selection = try XCTUnwrap(store.selection(for: name, at: 1.1))
        XCTAssertEqual(selection.source, .ranging)
        let expected = PositioningPipeline.rangingQuality(rssi: -61, accuracy: 3.2, proximity: .near, config: context.config.beacon)
        XCTAssertEqual(selection.measurement.quality, expected)
        XCTAssertEqual(selection.measurement.rssi, -61)
        XCTAssertEqual(strategy.beaconReadings(at: 1.1)[name]?.quality, expected)
        XCTAssertNil(strategy.beaconReadings(at: 1.1)[name]?.txPower, "ranging readings carry no tx power")
    }

    func testCalibrateEqualsPipelineCalibrate() throws {
        let context = makeContext(try layout())
        let strategy = TrilaterationStrategy(context: context)
        let pipeline = PositioningPipeline(
            store: BeaconMeasurementStore(config: context.config.beacon),
            graph: context.graph, bounds: context.bounds, config: context.config
        )
        for point in [SIMD2<Float>(8, 9.5), SIMD2<Float>(2.5, 9.5), SIMD2<Float>(15.2, 3.3)] {
            XCTAssertEqual(strategy.calibrate(to: point, at: 3), pipeline.calibrate(to: point, at: 3))
        }
    }

    func testResetClearsMeasurements() throws {
        let context = makeContext(try layout())
        let strategy = TrilaterationStrategy(context: context)
        let truth = SIMD2<Float>(8, 9.5)
        for beacon in square(context) {
            strategy.observe(ranging(beacon.name, distance: Double(simd_length(beacon.point - truth)), at: 1))
        }
        XCTAssertEqual(strategy.estimate(at: 1.2).beaconsUsed, 4)
        strategy.reset()
        let after = strategy.estimate(at: 1.3)
        XCTAssertEqual(after.beaconsUsed, 0)
        XCTAssertNil(after.rawPoint)
    }

    func testReconfigureKeepsMeasurementsAndRestartsFilter() throws {
        let layout = try layout()
        let context = makeContext(layout)
        let store = BeaconMeasurementStore(config: context.config.beacon)
        let strategy = TrilaterationStrategy(context: context, store: store)
        let names = context.beacons.prefix(2).map(\.name)
        strategy.observe(ranging(names[0], distance: 3, at: 1))
        strategy.observe(ranging(names[1], distance: 4, at: 1))
        XCTAssertEqual(store.activeMeasurementCount(at: 1.1), 2)

        // Filter state: calibrate seeds the estimator; a fresh pipeline forgets it.
        _ = strategy.calibrate(to: SIMD2(8, 9.5), at: 1)
        strategy.reconfigure(makeContext(layout))
        XCTAssertEqual(store.activeMeasurementCount(at: 1.1), 2, "measurements survive a layout rebuild")
        XCTAssertEqual(strategy.estimate(at: 1.2).beaconsUsed, 2)
    }

    func testStepAndHeadingReachMotionTrackerOnlyWhenMotionAided() throws {
        let layout = try layout()
        for aided in [true, false] {
            var config = StabilizedNavigationConfig.default
            config.motionAided = aided
            let strategy = TrilaterationStrategy(context: makeContext(layout, config: config))
            let context = makeContext(layout, config: config)
            let truth = SIMD2<Float>(8, 9.5)
            // Same input through the strategy and through a directly driven pipeline must agree.
            let store = BeaconMeasurementStore(config: config.beacon)
            store.syncBeacons(context.beacons)
            let pipeline = PositioningPipeline(store: store, graph: context.graph, bounds: context.bounds, config: config)
            var direct: PositioningTick?
            var viaStrategy: PositionEstimate?
            for step in 1...12 {
                let t = Double(step) * 0.35
                let moved = truth + SIMD2<Float>(Float(step) * 0.1, 0)
                for beacon in square(context) {
                    let distance = Double(simd_length(beacon.point - moved))
                    strategy.observe(ranging(beacon.name, distance: distance, at: t))
                    store.recordRanging(
                        beaconName: beacon.name, accuracy: distance, rssi: -60,
                        quality: PositioningPipeline.rangingQuality(rssi: -60, accuracy: distance, proximity: .near, config: config.beacon),
                        timestamp: t
                    )
                }
                strategy.observe(.steps(cumulative: step * 2, t: t))
                strategy.observe(.heading(degrees: 90, accuracy: 5, t: t))
                pipeline.recordStep(cumulativeSteps: step * 2, at: t)
                pipeline.recordHeading(bearingDegrees: 90, accuracy: 5, at: t)
                viaStrategy = strategy.estimate(at: t)
                direct = pipeline.tick(beaconNames: context.beacons.map(\.name), samples: RSSISampleBuffer(), at: t)
            }
            XCTAssertEqual(viaStrategy?.point, direct?.projectedPoint, "motionAided=\(aided)")
            XCTAssertEqual(viaStrategy?.rawPoint, direct?.solvedPoint, "motionAided=\(aided)")
            XCTAssertEqual(viaStrategy?.confidence, direct?.confidence, "motionAided=\(aided)")
        }
    }
}
