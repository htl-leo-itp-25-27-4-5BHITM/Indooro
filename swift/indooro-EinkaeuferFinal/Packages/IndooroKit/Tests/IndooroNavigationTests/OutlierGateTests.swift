import XCTest
import IndooroModels
import IndooroNavigationTestKit
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Requirement "Single-beacon spikes are gated before filtering" (add-positioning-outlier-and-stale-beacon-handling).
final class OutlierGateTests: XCTestCase {
    private let beacons: [(name: String, point: SIMD2<Float>)] = [
        (name: "B1", point: SIMD2(0, 0)), (name: "B2", point: SIMD2(10, 0)),
        (name: "B3", point: SIMD2(0, 10)), (name: "B4", point: SIMD2(10, 10)),
    ]

    private func makeStore(flag: Bool = true, kind: BeaconFilterKind = .kalman) -> BeaconMeasurementStore {
        var config = StabilizedNavigationConfig.default.beacon
        config.filterKind = kind
        config.outlierRejection = flag
        let store = BeaconMeasurementStore(config: config)
        store.syncBeacons(beacons)
        return store
    }

    private func record(_ store: BeaconMeasurementStore, _ source: BeaconMeasurementSource, _ distance: Double, at t: TimeInterval, beacon: String = "B1") {
        switch source {
        case .ranging:
            store.recordRanging(beaconName: beacon, accuracy: distance, rssi: -70, quality: 0.9, timestamp: t)
        case .rssi:
            store.recordRSSI(beaconName: beacon, rawDistance: distance, rssi: -70, quality: 0.9, timestamp: t)
        }
    }

    private func held(_ store: BeaconMeasurementStore, _ source: BeaconMeasurementSource, beacon: String = "B1") -> BeaconSourceMeasurement? {
        store.measurement(beaconName: beacon, source: source)
    }

    func testOneIsolatedSpikeNeverEntersTheFilter() {
        for kind in BeaconFilterKind.allCases {
            for source in BeaconMeasurementSource.allCases {
                let store = makeStore(kind: kind)
                record(store, source, 3.0, at: 100.0)
                record(store, source, 9.5, at: 100.35)
                XCTAssertEqual(held(store, source)?.distanceMeters ?? 0, 3.0, accuracy: 1e-6, "\(kind) \(source)")
                XCTAssertEqual(held(store, source)?.lastSeenAt, 100.0, "the spike does not refresh the held measurement")
                XCTAssertEqual(store.takeDiagnostics().gatedMeasurements, ["B1/\(source.rawValue)"])
                record(store, source, 3.1, at: 100.7)
                let distance = held(store, source)?.distanceMeters ?? 0
                XCTAssertGreaterThanOrEqual(distance, 3.0 - 1e-6, "\(kind) \(source)")
                XCTAssertLessThanOrEqual(distance, 3.1 + 1e-6, "9.5 m never entered the filter: \(kind) \(source)")
                XCTAssertEqual(held(store, source)?.lastSeenAt, 100.7)
                XCTAssertTrue(store.takeDiagnostics().gatedMeasurements.isEmpty)
            }
        }
    }

    func testPersistentStepIsAcceptedAfterConfirmationAndReseedsTheFilter() {
        for kind in BeaconFilterKind.allCases {
            for source in BeaconMeasurementSource.allCases {
                let store = makeStore(kind: kind)
                record(store, source, 3.0, at: 100.0)
                record(store, source, 9.5, at: 100.35)
                XCTAssertEqual(held(store, source)?.distanceMeters ?? 0, 3.0, accuracy: 1e-6, "pending only")
                record(store, source, 9.4, at: 100.7)
                XCTAssertEqual(held(store, source)?.distanceMeters ?? 0, 9.4, accuracy: 1e-6, "re-seeded at 9.4 \(kind) \(source)")
                XCTAssertEqual(held(store, source)?.lastSeenAt, 100.7)
            }
        }
    }

    func testInconsistentSpikesDoNotConfirmEachOther() {
        let store = makeStore()
        record(store, .ranging, 1.0, at: 100.0)
        record(store, .ranging, 3.6, at: 100.1) // spike against 1.0
        record(store, .ranging, 9.5, at: 100.2) // spike against 1.0 and against the pending 3.6 (ratio 2.64)
        XCTAssertEqual(held(store, .ranging)?.distanceMeters ?? 0, 1.0, accuracy: 1e-6)
        XCTAssertEqual(held(store, .ranging)?.lastSeenAt, 100.0)
        record(store, .ranging, 9.4, at: 100.3) // consistent with the latest pending 9.5: confirmed
        XCTAssertEqual(held(store, .ranging)?.distanceMeters ?? 0, 9.4, accuracy: 1e-6)
    }

    func testWalkingSpeedIsNeverGated() {
        for cadence in [0.35, 1.0] {
            for source in BeaconMeasurementSource.allCases {
                let store = makeStore()
                // Triangle wave between 2 m and 10 m with slope 1.5 m/s.
                func distance(at t: Double) -> Double {
                    let period = 2 * 8.0 / 1.5
                    let phase = t.truncatingRemainder(dividingBy: period)
                    return phase < period / 2 ? 2 + 1.5 * phase : 10 - 1.5 * (phase - period / 2)
                }
                var t = 0.0
                while t <= 20.0 {
                    record(store, source, distance(at: t), at: 1000 + t)
                    XCTAssertTrue(store.takeDiagnostics().gatedMeasurements.isEmpty, "cadence \(cadence) t \(t) \(source)")
                    t += cadence
                }
            }
        }
    }

    func testFirstReadingAndExpiredMeasurementAreAccepted() {
        for source in BeaconMeasurementSource.allCases {
            let store = makeStore()
            record(store, source, 9.5, at: 100.0)
            XCTAssertEqual(held(store, source)?.distanceMeters ?? 0, 9.5, accuracy: 1e-6, "first reading")
            record(store, source, 2.0, at: 102.5) // held one is 2.5 s old: stale, no gating
            XCTAssertEqual(held(store, source)?.lastSeenAt, 102.5, "accepted after the stale age, not gated")
            XCTAssertLessThan(held(store, source)?.distanceMeters ?? 99, 9.5)
            XCTAssertTrue(store.takeDiagnostics().gatedMeasurements.isEmpty)
        }
    }

    func testPendingSpikeAgesOut() {
        for source in BeaconMeasurementSource.allCases {
            let store = makeStore()
            for beacon in ["B1", "B2", "B3"] { record(store, source, 3.0, at: 100.0, beacon: beacon) }
            record(store, source, 9.5, at: 100.35)
            _ = store.takeDiagnostics()
            let active = store.solveTick(at: 102.0) { $0 }
            XCTAssertTrue(active.isEmpty, "the held measurement expired, the spike did not refresh it")
            XCTAssertNil(held(store, source))
            // The pending value is gone: a new 9.4 starts as a first reading and is accepted.
            record(store, source, 9.4, at: 102.1)
            XCTAssertEqual(held(store, source)?.distanceMeters ?? 0, 9.4, accuracy: 1e-6)
        }
    }

    func testFlagOffAcceptsTheSpikeDirectly() {
        for source in BeaconMeasurementSource.allCases {
            let store = makeStore(flag: false)
            record(store, source, 3.0, at: 100.0)
            record(store, source, 9.5, at: 100.35)
            XCTAssertEqual(held(store, source)?.lastSeenAt, 100.35)
            XCTAssertGreaterThan(held(store, source)?.distanceMeters ?? 0, 3.5)
            XCTAssertTrue(store.takeDiagnostics().gatedMeasurements.isEmpty)
        }
    }

    func testIsSpikeIsPureAndNeedsBothConditions() {
        let config = StabilizedNavigationConfig.default.beacon
        // margin and ratio both exceeded
        XCTAssertTrue(BeaconMeasurementStore.isSpike(9.5, held: 3.0, dt: 0.35, config: config))
        // large absolute change but ratio 1.6: no spike
        XCTAssertFalse(BeaconMeasurementStore.isSpike(9.5, held: 6.0, dt: 0.35, config: config))
        // ratio 5 but absolute change 0.4 m (near field): no spike
        XCTAssertFalse(BeaconMeasurementStore.isSpike(0.5, held: 0.1, dt: 0.35, config: config))
        // a long gap widens the margin: 6.5 m in 2 s is allowed
        XCTAssertFalse(BeaconMeasurementStore.isSpike(9.5, held: 3.0, dt: 2.0, config: config))
    }

    // MARK: Pipeline diagnostics (task 3.3)

    func testSpikedTickSequenceReportsDiagnostics() throws {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        var config = StabilizedNavigationConfig.default
        config.beacon.outlierRejection = true
        let layoutBeacons = NavigationReplay.layoutBeacons(layout)
        let store = BeaconMeasurementStore(config: config.beacon)
        store.syncBeacons(layoutBeacons)
        let pipeline = PositioningPipeline(
            store: store, graph: NavigationReplay.makeGraph(layout),
            bounds: CGRect(x: 0, y: 0, width: 40, height: 60), config: config
        )
        // Stand 1.2 m from one beacon: its +6 m spike (7.2 m against 1.2 m) is a spike by ratio and by margin.
        let anchor = try XCTUnwrap(layoutBeacons.min { simd_length($0.point - SIMD2(20, 12)) < simd_length($1.point - SIMD2(20, 12)) })
        let truth = anchor.point + SIMD2<Float>(1.2, 0)
        let near = layoutBeacons.filter { simd_length($0.point - truth) <= 10 }
        XCTAssertGreaterThanOrEqual(near.count, 4)
        let nearest = near.min { simd_length($0.point - truth) < simd_length($1.point - truth) }!.name
        let samples = RSSISampleBuffer()
        var t = 1000.0
        for tickIndex in 0..<8 {
            t += 0.35
            for beacon in near {
                var distance = Double(simd_length(beacon.point - truth))
                if tickIndex == 4, beacon.name == nearest { distance += 6 }
                store.recordRanging(beaconName: beacon.name, accuracy: distance, rssi: -65, quality: 0.9, timestamp: t)
            }
            _ = pipeline.tick(beaconNames: layoutBeacons.map(\.name), samples: samples, at: t)
            if tickIndex == 4 {
                XCTAssertEqual(pipeline.lastTickDiagnostics.gatedMeasurements, ["\(nearest)/ranging"])
            } else {
                XCTAssertTrue(pipeline.lastTickDiagnostics.gatedMeasurements.isEmpty, "tick \(tickIndex)")
            }
            XCTAssertNil(pipeline.lastTickDiagnostics.droppedBeacon)
            XCTAssertTrue(pipeline.lastTickDiagnostics.clockExpired.isEmpty)
        }
    }
}
