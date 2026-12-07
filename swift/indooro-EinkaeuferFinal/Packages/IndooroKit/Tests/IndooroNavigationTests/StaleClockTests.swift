import XCTest
import IndooroModels
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Requirement "Measurement age is validated against clock steps" (add-positioning-outlier-and-stale-beacon-handling).
/// Always on: independent of `outlierRejection`.
final class StaleClockTests: XCTestCase {
    private let beacons: [(name: String, point: SIMD2<Float>)] = [
        (name: "B1", point: SIMD2(0, 0)), (name: "B2", point: SIMD2(10, 0)),
        (name: "B3", point: SIMD2(0, 10)), (name: "B4", point: SIMD2(10, 10)),
    ]

    private func makeStore(kind: BeaconFilterKind = .kalman) -> BeaconMeasurementStore {
        var config = StabilizedNavigationConfig.default.beacon
        config.filterKind = kind
        let store = BeaconMeasurementStore(config: config)
        store.syncBeacons(beacons)
        return store
    }

    func testBackwardStepExpiresAllMeasurements() {
        for kind in BeaconFilterKind.allCases {
            let store = makeStore(kind: kind)
            for beacon in beacons {
                store.recordRanging(beaconName: beacon.name, accuracy: 5, rssi: -70, quality: 0.9, timestamp: 1000.0)
            }
            XCTAssertEqual(store.activeMeasurements(at: 1000.0).count, 4)
            let solved = store.solveTick(at: 990.0) { $0 }
            XCTAssertTrue(solved.isEmpty, "\(kind)")
            XCTAssertTrue(store.activeMeasurements(at: 990.0).isEmpty)
            for beacon in beacons {
                XCTAssertNil(store.measurement(beaconName: beacon.name, source: .ranging), "\(kind)")
            }
            XCTAssertEqual(store.takeDiagnostics().clockExpired, ["B1", "B2", "B3", "B4"])
        }
    }

    func testBackwardStepExpiredMeasurementsDoNotReachTheSolverEvenBeforeTheExpiryCall() {
        let store = makeStore()
        store.recordRanging(beaconName: "B1", accuracy: 5, rssi: -70, quality: 0.9, timestamp: 1000.0)
        XCTAssertFalse(store.hasFreshMeasurement(beaconName: "B1", source: .ranging, at: 990.0))
        XCTAssertTrue(store.activeMeasurements(at: 990.0).isEmpty)
    }

    func testSampleStampedSlightlyAfterTheTickIsFreshWithAgeZero() {
        let store = makeStore()
        store.recordRanging(beaconName: "B1", accuracy: 5, rssi: -70, quality: 0.9, timestamp: 100.1)
        let active = store.activeMeasurements(at: 100.0)
        XCTAssertEqual(active.count, 1)
        XCTAssertEqual(active.first?.ageSeconds, 0)
        XCTAssertEqual(store.solveTick(at: 100.0) { $0 }.first?.ageSeconds, 0)
        XCTAssertTrue(store.takeDiagnostics().clockExpired.isEmpty)
    }

    func testSkewToleranceBoundary() {
        let store = makeStore()
        store.recordRanging(beaconName: "B1", accuracy: 5, rssi: -70, quality: 0.9, timestamp: 100.25)
        XCTAssertTrue(store.hasFreshMeasurement(beaconName: "B1", source: .ranging, at: 100.0), "age -0.25 is fresh")
        XCTAssertFalse(store.hasFreshMeasurement(beaconName: "B1", source: .ranging, at: 99.99), "age below -0.25 is expired")
    }

    func testMonotonicClockBehavesAsBefore() {
        let store = makeStore()
        store.recordRanging(beaconName: "B1", accuracy: 5, rssi: -70, quality: 0.9, timestamp: 100.1)
        store.recordRanging(beaconName: "B2", accuracy: 5, rssi: -70, quality: 0.9, timestamp: 100.0)
        let solved = store.solveTick(at: 102.0) { $0 }
        XCTAssertEqual(solved.map(\.beaconName), ["B1"], "1.9 s old is fresh, 2.0 s old is expired")
        XCTAssertEqual(solved.first?.ageSeconds ?? -1, 1.9, accuracy: 1e-4)
        XCTAssertNil(store.measurement(beaconName: "B2", source: .ranging))
        XCTAssertTrue(store.takeDiagnostics().clockExpired.isEmpty, "a monotonic expiry is not a clock expiry")
    }

    func testClockRulesAreIndependentOfTheFlag() {
        var config = StabilizedNavigationConfig.default.beacon
        config.outlierRejection = true
        let store = BeaconMeasurementStore(config: config)
        store.syncBeacons(beacons)
        store.recordRanging(beaconName: "B1", accuracy: 5, rssi: -70, quality: 0.9, timestamp: 1000.0)
        XCTAssertTrue(store.solveTick(at: 990.0) { $0 }.isEmpty)
    }
}
