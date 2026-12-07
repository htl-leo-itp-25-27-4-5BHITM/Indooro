import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Spec `map-matching`: flag off keeps the pipeline unchanged, flag on uses the matcher, resets clear it.
/// Inputs are synthetic (simulated).
final class PositioningPipelineMapMatchingTests: XCTestCase {
    private struct Rig {
        let pipeline: PositioningPipeline
        let store: BeaconMeasurementStore
        let beacons: [(name: String, point: SIMD2<Float>)]
        let names: [String]
        let graph: IndoorGraph
    }

    private func makeRig(mapMatching: Bool?) throws -> Rig {
        var config = StabilizedNavigationConfig.default
        if let mapMatching { config.mapMatching.enabled = mapMatching }
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        let context = PositioningStrategyContext(layout: layout, config: config)
        let store = BeaconMeasurementStore(config: config.beacon)
        store.syncBeacons(context.beacons)
        let pipeline = PositioningPipeline(store: store, graph: context.graph, bounds: context.bounds, config: config)
        return Rig(pipeline: pipeline, store: store, beacons: context.beacons, names: context.beacons.map(\.name), graph: context.graph)
    }

    private func feed(_ rig: Rig, truth: SIMD2<Float>, at t: TimeInterval) {
        for beacon in rig.beacons {
            let distance = simd_length(beacon.point - truth)
            guard distance <= 10.5 else { continue }
            rig.store.recordRanging(beaconName: beacon.name, accuracy: Double(max(0.4, distance)), rssi: -60, quality: 0.9, timestamp: t)
        }
    }

    private func run(_ rig: Rig, truth: SIMD2<Float>, from start: TimeInterval, ticks: Int) -> [PositioningTick] {
        (0..<ticks).map { index in
            let t = start + Double(index) * 0.35
            feed(rig, truth: truth, at: t)
            return rig.pipeline.tick(beaconNames: rig.names, samples: RSSISampleBuffer(), at: t)
        }
    }

    private let truthA = SIMD2<Float>(10.5, 8.5)

    func testFlagOffHasNoStatusAndTheSameProjectionAsBefore() throws {
        let implicit = try makeRig(mapMatching: nil)
        let explicitOff = try makeRig(mapMatching: false)
        let a = run(implicit, truth: truthA, from: 100, ticks: 12)
        let b = run(explicitOff, truth: truthA, from: 100, ticks: 12)
        XCTAssertTrue(a.allSatisfy { $0.mapMatch == nil })
        XCTAssertEqual(a.map(\.projectedPoint), b.map(\.projectedPoint))
        let projector = WalkableProjector(graph: implicit.graph)
        for tick in a {
            guard let point = tick.projectedPoint else { continue }
            XCTAssertEqual(projector.project(point)?.projectedPoint, point, "flag off: output is the memoryless projection")
        }
        XCTAssertTrue(a.contains { $0.projectedPoint != nil })
        XCTAssertNil(implicit.pipeline.mapMatcher)
    }

    func testFlagOnReportsAStatusAndMatchesTheProjectorOnOrdinaryWalking() throws {
        let on = try makeRig(mapMatching: true)
        let off = try makeRig(mapMatching: false)
        let a = run(on, truth: truthA, from: 100, ticks: 12)
        let b = run(off, truth: truthA, from: 100, ticks: 12)
        for (x, y) in zip(a, b) {
            if x.projectedPoint != nil { XCTAssertEqual(x.mapMatch, .free) }
            XCTAssertEqual(x.projectedPoint, y.projectedPoint)
        }
        XCTAssertTrue(a.contains { $0.mapMatch != nil })
    }

    func testCalibrateResetsTheMatcherToTheEffectivePoint() throws {
        let rig = try makeRig(mapMatching: true)
        _ = run(rig, truth: SIMD2(33.5, 55.5), from: 100, ticks: 8)
        let before = try XCTUnwrap(rig.pipeline.mapMatcher?.location)
        XCTAssertEqual(before.projectedPoint.y, 55.5, accuracy: 0.6)
        let effective = rig.pipeline.calibrate(to: SIMD2(33.5, 59.4), at: 110)
        let location = try XCTUnwrap(rig.pipeline.mapMatcher?.location)
        XCTAssertEqual(location.projectedPoint, effective)
        XCTAssertEqual(effective.y, 59.5, accuracy: 0.01)
        let after = run(rig, truth: SIMD2(33.5, 59.5), from: 110.35, ticks: 6)
        XCTAssertFalse(after.contains { $0.mapMatch == .relocated }, "calibration is not a relocation")
        XCTAssertFalse(after.contains { $0.mapMatch == .held })
        for tick in after {
            if let point = tick.projectedPoint { XCTAssertEqual(point.y, 59.5, accuracy: 0.6) }
        }
    }

    func testClearSolverSeedClearsTheMatcher() throws {
        let rig = try makeRig(mapMatching: true)
        _ = run(rig, truth: truthA, from: 100, ticks: 8)
        XCTAssertNotNil(rig.pipeline.mapMatcher?.location)
        rig.pipeline.clearSolverSeed()
        XCTAssertNil(rig.pipeline.mapMatcher?.location)
        XCTAssertEqual(rig.pipeline.mapMatcher?.voteCount, 0)
    }
}
