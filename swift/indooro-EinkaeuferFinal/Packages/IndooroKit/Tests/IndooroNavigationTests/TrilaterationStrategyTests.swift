import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// The strategy `trilateration` wraps `PositioningPipeline` without changing it.
final class TrilaterationStrategyTests: XCTestCase {
    private func make(config: StabilizedNavigationConfig = .default) throws -> TrilaterationStrategy {
        TrilaterationStrategy(context: try SquareRoom.context(config: config))
    }

    /// Feeds `ticks` rounds of observations at `point` and returns the last estimate.
    @discardableResult
    private func run(
        _ strategy: PositionEstimating, at point: SIMD2<Float>, ticks: Int, from start: TimeInterval = 0
    ) -> PositionEstimate {
        var estimate = PositionEstimate(t: start, strategy: strategy.id)
        for index in 0..<ticks {
            let t = start + Double(index) * 0.35
            SquareRoom.ranging(at: point, t: t).forEach { strategy.observe($0) }
            estimate = strategy.estimate(at: t + 0.05)
        }
        return estimate
    }

    func testEstimateWithoutObservationsIsEmpty() throws {
        let estimate = try make().estimate(at: 5)
        XCTAssertNil(estimate.point)
        XCTAssertNil(estimate.rawPoint)
        XCTAssertEqual(estimate.beaconsUsed, 0)
        XCTAssertEqual(estimate.confidence, 0)
        XCTAssertEqual(estimate.strategy, .trilateration)
        XCTAssertEqual(estimate.t, 5)
    }

    func testRSSIValuesZeroAnd127AreDropped() throws {
        let strategy = try make()
        for (index, name) in ["B1", "B2", "B3", "B4"].enumerated() {
            strategy.observe(BeaconObservation(t: 0.1, beacon: name, source: .rssi, rssi: index.isMultiple(of: 2) ? 0 : 127, txPower: -59))
        }
        let estimate = strategy.estimate(at: 0.35)
        XCTAssertNil(estimate.rawPoint)
        XCTAssertEqual(estimate.beaconsUsed, 0)
    }

    func testValidRSSIObservationsAreUsed() throws {
        let strategy = try make()
        // -66 dBm at four beacons: the sample buffer feeds the store at the tick (RSSI path).
        for name in ["B1", "B2", "B3", "B4"] {
            for offset in 0..<3 {
                strategy.observe(BeaconObservation(t: 0.1 + 0.05 * Double(offset), beacon: name, source: .rssi, rssi: -66, txPower: -59))
            }
        }
        let estimate = strategy.estimate(at: 0.35)
        XCTAssertEqual(estimate.beaconsUsed, 4)
        XCTAssertNotNil(estimate.point)
    }

    func testRangingObservationIsStoredWithRangingQuality() throws {
        let strategy = try make()
        let observation = BeaconObservation(t: 1, beacon: "B1", source: .ranging, rssi: -64, accuracy: 3.5, proximity: .near)
        strategy.observe(observation)
        let reading = try XCTUnwrap(strategy.beaconReadings(at: 1.2)["B1"])
        let expected = PositioningPipeline.rangingQuality(rssi: -64, accuracy: 3.5, proximity: .near, config: StabilizedNavigationConfig.default.beacon)
        XCTAssertEqual(reading.quality, expected)
        XCTAssertEqual(reading.rssi, -64)
        XCTAssertEqual(reading.distanceMeters, 3.5, accuracy: 1e-9)
        XCTAssertEqual(reading.lastSeenAt, 1)
        XCTAssertNil(reading.txPower)
        // Older than the stale age: no reading.
        XCTAssertNil(strategy.beaconReadings(at: 4)["B1"])
    }

    func testRSSIReadingCarriesTxPower() throws {
        let strategy = try make()
        strategy.observe(BeaconObservation(t: 1, beacon: "B2", source: .rssi, rssi: -70, txPower: -61))
        // Without a ranging measurement the RSSI value only reaches the store at the tick.
        SquareRoom.ranging(at: SquareRoom.centre, t: 1, only: ["B1", "B3", "B4"]).forEach { strategy.observe($0) }
        _ = strategy.estimate(at: 1.1)
        let reading = try XCTUnwrap(strategy.beaconReadings(at: 1.1)["B2"])
        XCTAssertEqual(reading.txPower, -61)
        XCTAssertEqual(reading.rssi, -70)
    }

    func testFourBeaconSquareRoomLocatesTheCentre() throws {
        let estimate = run(try make(), at: SquareRoom.centre, ticks: 8)
        let point = try XCTUnwrap(estimate.point)
        XCTAssertLessThan(simd_length(point - SquareRoom.centre), 0.5)
        XCTAssertEqual(estimate.beaconsUsed, 4)
        XCTAssertGreaterThan(estimate.confidence, 0)
        XCTAssertNotNil(estimate.rawPoint)
        XCTAssertFalse(estimate.wasHeld)
    }

    func testBaselineLeavesOptionalUncertaintyFieldsEmpty() throws {
        let strategy = try make()
        for index in 0..<6 {
            let t = Double(index) * 0.35
            SquareRoom.ranging(at: SquareRoom.centre, t: t).forEach { strategy.observe($0) }
            let estimate = strategy.estimate(at: t + 0.05)
            XCTAssertNil(estimate.spreadMeters)
            XCTAssertNil(estimate.aisleID)
            XCTAssertNil(estimate.aisleProbability)
        }
    }

    func testCalibrateEqualsPipelineCalibrate() throws {
        let context = try SquareRoom.context()
        let strategy = TrilaterationStrategy(context: context)
        let store = BeaconMeasurementStore(config: context.config.beacon)
        store.syncBeacons(context.beacons)
        let pipeline = PositioningPipeline(store: store, graph: context.graph, bounds: context.bounds, config: context.config)
        for target in [SIMD2<Float>(5.5, 5.5), SIMD2(3.2, 7.9), SIMD2(0.1, 0.1)] {
            XCTAssertEqual(strategy.calibrate(to: target, at: 10), pipeline.calibrate(to: target, at: 10))
        }
    }

    func testEstimateAfterCalibrateStartsFromTheCalibratedPoint() throws {
        let strategy = try make()
        let effective = strategy.calibrate(to: SquareRoom.centre, at: 0)
        // Observations of a device 2 m away: the filtered estimate stays between the calibrated point and the solve.
        let target = SquareRoom.centre + SIMD2(2, 0)
        let estimate = run(strategy, at: target, ticks: 1, from: 0.2)
        let point = try XCTUnwrap(estimate.point)
        XCTAssertLessThan(simd_length(point - effective), simd_length(target - effective))
    }

    func testResetClearsSamplesMeasurementsAndSeed() throws {
        let strategy = try make()
        run(strategy, at: SquareRoom.centre, ticks: 4)
        XCTAssertFalse(strategy.beaconReadings(at: 1.4).isEmpty)
        strategy.reset()
        XCTAssertTrue(strategy.beaconReadings(at: 1.4).isEmpty)
        let estimate = strategy.estimate(at: 1.4)
        XCTAssertNil(estimate.point)
        XCTAssertEqual(estimate.beaconsUsed, 0)
    }

    func testReconfigureKeepsMeasurementsAndResetsFilterState() throws {
        let context = try SquareRoom.context()
        let reconfigured = TrilaterationStrategy(context: context)
        let fresh = TrilaterationStrategy(context: context)
        let observations = SquareRoom.ranging(at: SIMD2(4, 6), t: 0)
        observations.forEach { reconfigured.observe($0); fresh.observe($0) }
        // Warm the filter state of one strategy up with two ticks, then rebuild it.
        _ = reconfigured.estimate(at: 0.35)
        _ = reconfigured.estimate(at: 0.7)
        reconfigured.reconfigure(context)
        XCTAssertEqual(reconfigured.beaconReadings(at: 1.0).count, 4, "stored measurements survive")
        XCTAssertEqual(reconfigured.estimate(at: 1.0).beaconsUsed, 4)
        // A strategy that never ticked starts the same way: pose estimator and solver seed are fresh.
        let again = TrilaterationStrategy(context: context)
        observations.forEach { again.observe($0) }
        let rebuilt = TrilaterationStrategy(context: context)
        observations.forEach { rebuilt.observe($0) }
        _ = rebuilt.estimate(at: 0.35)
        rebuilt.reconfigure(context)
        XCTAssertEqual(rebuilt.estimate(at: 1.0), again.estimate(at: 1.0))
        XCTAssertEqual(fresh.estimate(at: 1.0).beaconsUsed, 4)
    }

    func testReconfigureAppliesNewBeaconsAndDropsRemovedOnes() throws {
        let strategy = try make()
        SquareRoom.ranging(at: SquareRoom.centre, t: 0).forEach { strategy.observe($0) }
        let full = try SquareRoom.context()
        let reduced = PositioningStrategyContext(
            beacons: full.beacons.filter { $0.name != "B4" }, graph: full.graph, bounds: full.bounds, config: full.config
        )
        strategy.reconfigure(reduced)
        XCTAssertNil(strategy.beaconReadings(at: 0.1)["B4"])
        XCTAssertEqual(strategy.beaconReadings(at: 0.1).count, 3)
    }

    // MARK: Motion

    private func trace(motionAided: Bool, feedMotion: Bool) throws -> [PositionEstimate] {
        var config = StabilizedNavigationConfig.default
        config.motion.motionAided = motionAided
        let strategy = try make(config: config)
        var estimates: [PositionEstimate] = []
        for index in 0..<24 {
            let t = Double(index) * 0.35
            // Stand at A, then move 3 m to B at tick 12 while the step counter keeps standing still.
            let point = index < 12 ? SIMD2<Float>(4, 5.5) : SIMD2<Float>(7, 5.5)
            if feedMotion {
                strategy.observe(MotionObservation.steps(cumulative: 0, t: t))
                strategy.observe(MotionObservation.heading(degrees: 90, accuracy: 8, t: t))
            }
            SquareRoom.ranging(at: point, t: t).forEach { strategy.observe($0) }
            estimates.append(strategy.estimate(at: t + 0.05))
        }
        return estimates
    }

    func testMotionObservationsAreIgnoredWhenMotionAidIsOff() throws {
        XCTAssertEqual(try trace(motionAided: false, feedMotion: true), try trace(motionAided: false, feedMotion: false))
    }

    func testMotionObservationsReachTheTrackerWhenMotionAidIsOn() throws {
        // Standing (no new steps for 1.5 s) damps the smoothing and raises the jump confirmations: the trace changes.
        let withMotion = try trace(motionAided: true, feedMotion: true)
        let withoutMotion = try trace(motionAided: true, feedMotion: false)
        XCTAssertNotEqual(withMotion, withoutMotion)
    }
}
