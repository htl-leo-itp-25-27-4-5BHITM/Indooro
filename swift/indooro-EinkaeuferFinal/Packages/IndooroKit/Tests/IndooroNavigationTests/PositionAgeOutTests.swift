import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// fix-positioning-pipeline-defects D1: a position without a solution ages out to `lastKnown` and then `unknown`.
/// Inputs are synthetic (simulated), not measurements. Hold time 6.0 s is provisional.
final class PositionAgeOutTests: XCTestCase {
    private let pointA = SIMD2<Float>(2.5, 9.5)
    private let pointB = SIMD2<Float>(30.5, 9.5)

    private struct Rig {
        let pipeline: PositioningPipeline
        let store: BeaconMeasurementStore
        let beacons: [(name: String, point: SIMD2<Float>)]
        let names: [String]
    }

    private func makeRig(config: StabilizedNavigationConfig = .default) throws -> Rig {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        let context = PositioningStrategyContext(layout: layout, config: config)
        let store = BeaconMeasurementStore(config: config.beacon)
        store.syncBeacons(context.beacons)
        let pipeline = PositioningPipeline(store: store, graph: context.graph, bounds: context.bounds, config: config)
        return Rig(pipeline: pipeline, store: store, beacons: context.beacons, names: context.beacons.map(\.name))
    }

    private func feed(_ rig: Rig, truth: SIMD2<Float>, at t: TimeInterval) {
        for beacon in rig.beacons {
            let distance = simd_length(beacon.point - truth)
            guard distance <= 10.5 else { continue }
            rig.store.recordRanging(beaconName: beacon.name, accuracy: Double(max(0.4, distance)), rssi: -60, quality: 0.9, timestamp: t)
        }
    }

    private func tick(_ rig: Rig, at t: TimeInterval) -> PositioningTick {
        rig.pipeline.tick(beaconNames: rig.names, samples: RSSISampleBuffer(), at: t)
    }

    /// Live ticks until `t0` (inclusive), then all measurements vanish. Returns the last live point.
    private func warmUp(_ rig: Rig, truth: SIMD2<Float>, from start: TimeInterval, to t0: TimeInterval) throws -> SIMD2<Float> {
        var t = start
        var last: SIMD2<Float>?
        while t <= t0 + 1e-9 {
            feed(rig, truth: truth, at: t)
            let result = tick(rig, at: t)
            if case .live(let point) = result.display { last = point }
            t += 0.35
        }
        return try XCTUnwrap(last)
    }

    func testShortDropoutStaysLastKnownWithAge() throws {
        let rig = try makeRig()
        let livePoint = try warmUp(rig, truth: pointA, from: 90, to: 100)
        // All beacons fall silent right after the last live tick (measurements are dropped at once).
        rig.store.clearMeasurements()
        var t = 100.0 + 0.35
        var count = 0
        while t <= 105.0 {
            let result = tick(rig, at: t)
            guard case let .lastKnown(point, age) = result.display else {
                return XCTFail("tick at \(t) is \(result.display), expected lastKnown")
            }
            XCTAssertEqual(point, livePoint)
            XCTAssertLessThanOrEqual(age, 6.0)
            XCTAssertNil(result.projectedPoint, "lastKnown must not feed the session")
            count += 1
            t += 0.35
        }
        XCTAssertGreaterThan(count, 10)
    }

    func testLongDropoutBecomesUnknownAfterHoldTime() throws {
        let rig = try makeRig()
        _ = try warmUp(rig, truth: pointA, from: 90, to: 100)
        rig.store.clearMeasurements()
        var states: [(t: TimeInterval, display: PositionDisplay)] = []
        var t = 100.0 + 0.35
        while t <= 108.0 {
            states.append((t, tick(rig, at: t).display))
            t += 0.35
        }
        let firstUnknown = try XCTUnwrap(states.firstIndex { $0.display == .unknown })
        XCTAssertGreaterThan(firstUnknown, 0)
        // Before: only lastKnown with age <= hold time. After: only unknown.
        var maxAge: TimeInterval = 0
        for entry in states[..<firstUnknown] {
            guard case let .lastKnown(_, age) = entry.display else { return XCTFail("expected lastKnown before unknown") }
            maxAge = max(maxAge, age)
        }
        XCTAssertLessThanOrEqual(maxAge, 6.0)
        XCTAssertGreaterThan(maxAge, 5.5)
        XCTAssertTrue(states[firstUnknown...].allSatisfy { $0.display == .unknown })
        XCTAssertGreaterThan(states[firstUnknown].t, 99.8 + 6.0)
    }

    func testRecoveryAfterUnknownAcceptsFirstSolutionWithoutCrawl() throws {
        let rig = try makeRig()
        _ = try warmUp(rig, truth: pointA, from: 90, to: 100)
        rig.store.clearMeasurements()
        var t = 100.0 + 0.35
        while t <= 108.0 {
            _ = tick(rig, at: t)
            t += 0.35
        }
        XCTAssertEqual(tick(rig, at: t).display, .unknown)

        // Four or more beacons become audible around point B, 28 m from the stale estimate.
        t += 0.35
        feed(rig, truth: pointB, at: t)
        let result = tick(rig, at: t)
        let solved = try XCTUnwrap(result.solvedPoint)
        let projected = try XCTUnwrap(result.projectedPoint)
        XCTAssertEqual(result.display, .live(projected))
        XCTAssertFalse(result.wasHeld)
        XCTAssertLessThan(simd_length(projected - solved), 1.0, "no smoothing from the stale estimate")
        XCTAssertLessThan(simd_length(projected - pointB), 2.0)
    }

    func testStaleEstimateWouldHoldWithoutTheEdgeReset() throws {
        // Control: within the hold time a far jump is still gated by the estimator (edge rule not yet fired).
        let rig = try makeRig()
        _ = try warmUp(rig, truth: pointA, from: 90, to: 100)
        rig.store.clearMeasurements()
        var t = 100.0 + 0.35
        while t <= 102.0 {
            _ = tick(rig, at: t)
            t += 0.35
        }
        feed(rig, truth: pointB, at: t)
        let result = tick(rig, at: t)
        XCTAssertTrue(result.wasHeld, "jump gate holds the far solution inside the hold time")
    }

    func testNeverLiveIsUnknownAndResetClearsState() throws {
        let rig = try makeRig()
        XCTAssertEqual(tick(rig, at: 50).display, .unknown)
        _ = try warmUp(rig, truth: pointA, from: 60, to: 62)
        rig.store.clearMeasurements()
        rig.pipeline.clearSolverSeed()
        XCTAssertEqual(tick(rig, at: 62.35).display, .unknown)
    }

    func testHoldTimeIsConfigurable() throws {
        var config = StabilizedNavigationConfig.default
        config.beacon.positionHoldSeconds = 1.0
        let rig = try makeRig(config: config)
        _ = try warmUp(rig, truth: pointA, from: 90, to: 100)
        rig.store.clearMeasurements()
        // The last live tick is at 99.8 (90 + 28 * 0.35 = 99.8): age < 1.0 is last known.
        XCTAssertTrue(tick(rig, at: 100.4).display.isLastKnown)
        XCTAssertEqual(tick(rig, at: 101.4).display, .unknown)
    }
}

extension PositionDisplay {
    var isLastKnown: Bool {
        if case .lastKnown = self { return true }
        return false
    }
}
