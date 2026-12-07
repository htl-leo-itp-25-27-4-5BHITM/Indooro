import XCTest
import IndooroModels
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Spec "Each beacon uses one measurement source at a time" und
/// "Position is solved only on the update tick" (Task 5.6).
final class BeaconMeasurementStoreTests: XCTestCase {
    /// Legacy Kalman filter pinned explicitly: these cases cover the `.kalman` kind (the default is `.timeConstant`).
    private let config: BeaconPositioningConfig = {
        var config = StabilizedNavigationConfig.default.beacon
        config.filterKind = .kalman
        return config
    }()

    private func makeStore() -> BeaconMeasurementStore {
        let store = BeaconMeasurementStore(config: config)
        store.syncBeacons([
            (name: "B1", point: SIMD2<Float>(0, 0)),
            (name: "B2", point: SIMD2<Float>(10, 0)),
            (name: "B3", point: SIMD2<Float>(0, 10))
        ])
        return store
    }

    func testBothSourcesFreshUsesRangingOnly() {
        let store = makeStore()
        store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 0.9, timestamp: 100)
        XCTAssertFalse(store.shouldUseRSSI(for: "B1", at: 100.2))

        let selection = store.selection(for: "B1", at: 100.2)
        XCTAssertEqual(selection?.source, .ranging)
        XCTAssertEqual(selection?.measurement.distanceMeters ?? 0, 2.0, accuracy: 1e-9)

        // RSSI-Samples werden nicht verarbeitet; der RSSI-Filter bleibt unberuehrt.
        XCTAssertNil(store.measurement(beaconName: "B1", source: .rssi))
        let measurements = store.activeMeasurements(at: 100.2)
        XCTAssertEqual(measurements.count, 1)
        XCTAssertEqual(measurements.first?.distanceMeters ?? 0, 2.0, accuracy: 1e-5)
    }

    func testRSSIFilterIsNeverFedFromRanging() {
        let store = makeStore()
        // Ranging liefert 2 m; danach (Ranging stale) liefert RSSI 6 m. Der RSSI-Filter
        // muss bei 6 m starten und nicht von 2 m beeinflusst sein.
        store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 0.9, timestamp: 100)
        let rssiDistance = store.recordRSSI(beaconName: "B1", rawDistance: 6.0, rssi: -75, quality: 0.5, timestamp: 102.5)
        XCTAssertEqual(rssiDistance, 6.0, accuracy: 1e-9)
    }

    func testRangingStaleForTwoAndAHalfSecondsFallsBackToRSSI() {
        let store = makeStore()
        store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 0.9, timestamp: 100)
        store.recordRSSI(beaconName: "B1", rawDistance: 5.0, rssi: -75, quality: 0.6, timestamp: 102.5)

        XCTAssertTrue(store.shouldUseRSSI(for: "B1", at: 102.5))
        let selection = store.selection(for: "B1", at: 102.5)
        XCTAssertEqual(selection?.source, .rssi)
        XCTAssertEqual(selection?.measurement.distanceMeters ?? 0, 5.0, accuracy: 1e-9)
    }

    func testRangingAndRSSIFiltersAreIndependent() {
        let store = makeStore()
        for index in 0..<10 {
            store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 1, timestamp: 100 + Double(index) * 0.1)
        }
        // Erster RSSI-Wert initialisiert seinen eigenen Filter exakt.
        let first = store.recordRSSI(beaconName: "B1", rawDistance: 9.0, rssi: -80, quality: 1, timestamp: 101)
        XCTAssertEqual(first, 9.0, accuracy: 1e-9)
    }

    func testRangingJumpHasNoStepLimitOrSecondBlend() {
        let store = makeStore()
        let reference = KalmanFilter(processNoise: 0.02, measurementNoise: 4.0)
        var expected = 0.0
        var time = 100.0
        for _ in 0..<30 {
            store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 1, timestamp: time)
            expected = reference.filter(2.0)
            time += 0.1
        }
        let stored = store.recordRanging(beaconName: "B1", accuracy: 8.0, rssi: -60, quality: 1, timestamp: time)
        expected = reference.filter(8.0)
        XCTAssertEqual(stored ?? -1, expected, accuracy: 1e-9)
    }

    func testInvalidRangingCallbackIsNotFresh() {
        let store = makeStore()
        XCTAssertNil(store.recordRanging(beaconName: "B1", accuracy: -1, rssi: 0, quality: 0.1, timestamp: 100))
        XCTAssertNil(store.selection(for: "B1", at: 100))
        XCTAssertTrue(store.shouldUseRSSI(for: "B1", at: 100))
    }

    func testThreeRangingCallbacksPerTickYieldOneSolution() {
        let store = makeStore()
        var solutions = 0
        // Drei Callbacks (je Constraint einer) innerhalb eines 0.35-s-Ticks.
        for name in ["B1", "B2", "B3"] {
            store.recordRanging(beaconName: name, accuracy: 4.0, rssi: -65, quality: 1, timestamp: 100.1)
        }
        XCTAssertEqual(store.callbacksSinceLastTick, 3)
        XCTAssertEqual(store.solveCount, 0, "Callbacks duerfen nicht loesen")

        let measurementCount = store.solveTick(at: 100.35) { measurements -> Int in
            solutions += 1
            return measurements.count
        }
        XCTAssertEqual(solutions, 1)
        XCTAssertEqual(measurementCount, 3)
        XCTAssertEqual(store.solveCount, 1)
        XCTAssertEqual(store.callbacksSinceLastTick, 0)
    }

    func testStaleMeasurementsExpireAndResetFilter() {
        let store = makeStore()
        store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 1, timestamp: 100)
        store.expireStaleMeasurements(at: 102.1)
        XCTAssertNil(store.measurement(beaconName: "B1", source: .ranging))
        // Neuer Wert initialisiert den zurueckgesetzten Filter exakt.
        let value = store.recordRanging(beaconName: "B1", accuracy: 7.0, rssi: -60, quality: 1, timestamp: 103)
        XCTAssertEqual(value ?? -1, 7.0, accuracy: 1e-9)
    }
}


/// Same selection and expiry cases for the default `.timeConstant` filter, plus the spec numbers.
final class BeaconMeasurementStoreTimeConstantTests: XCTestCase {
    private let config: BeaconPositioningConfig = {
        var config = StabilizedNavigationConfig.default.beacon
        config.filterKind = .timeConstant
        return config
    }()

    private func makeStore() -> BeaconMeasurementStore {
        let store = BeaconMeasurementStore(config: config)
        store.syncBeacons([
            (name: "B1", point: SIMD2<Float>(0, 0)),
            (name: "B2", point: SIMD2<Float>(10, 0)),
            (name: "B3", point: SIMD2<Float>(0, 10))
        ])
        return store
    }

    func testTimeConstantDefaults() {
        XCTAssertEqual(config.distanceFilterTimeConstantSeconds, 2.0)
    }

    /// EP-04 "A tuning value is changed": the documented defaults stay pinned, so a change shows up as a test delta.
    func testDocumentedPositioningDefaultsArePinned() {
        let defaults = StabilizedNavigationConfig.default
        let beacon = defaults.beacon
        XCTAssertEqual(beacon.updateIntervalSeconds, 0.35)
        XCTAssertEqual(beacon.warmupSeconds, 1.2)
        XCTAssertEqual(beacon.staleMeasurementSeconds, 2.0)
        XCTAssertEqual(beacon.positionHoldSeconds, 6.0)
        XCTAssertEqual(beacon.minBeaconCountForSolution, 3)
        XCTAssertEqual(beacon.minDistanceMeters, 0.35)
        XCTAssertEqual(beacon.maxDistanceMeters, 11.0)
        XCTAssertEqual(beacon.pathLossExponent, 2.8)
        XCTAssertEqual(beacon.defaultTxPowerDBm, -72)
        XCTAssertEqual(beacon.distanceFilterTimeConstantSeconds, 2.0)
        XCTAssertEqual(defaults.confidence.minBeaconCountForTracking, 3)
    }

    func testRangingFirstSampleInitialisesAndSelectionPrefersRanging() {
        let store = makeStore()
        let stored = store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 0.9, timestamp: 100)
        XCTAssertEqual(stored ?? -1, 2.0, accuracy: 1e-9)
        XCTAssertFalse(store.shouldUseRSSI(for: "B1", at: 100.2))
        XCTAssertEqual(store.selection(for: "B1", at: 100.2)?.source, .ranging)
        XCTAssertNil(store.measurement(beaconName: "B1", source: .rssi))
    }

    func testRangingJumpFollowsTheLogDomainTimeConstant() {
        let store = makeStore()
        store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 1, timestamp: 100)
        let stored = store.recordRanging(beaconName: "B1", accuracy: 8.0, rssi: -60, quality: 1, timestamp: 101)
        let gain = 1 - exp(-0.5)
        let expected = pow(10, (10 * log10(2.0) + gain * (10 * log10(8.0) - 10 * log10(2.0))) / 10)
        XCTAssertEqual(stored ?? -1, expected, accuracy: 1e-9)
        XCTAssertEqual(stored ?? -1, 3.45, accuracy: 0.01)
    }

    func testRSSIStepIsFilteredInDecibelThenConverted() {
        let store = makeStore()
        store.recordRSSI(beaconName: "B1", averageRSSI: -70, referenceRSSI: -59, quality: 1, timestamp: 100)
        let distance = store.recordRSSI(beaconName: "B1", averageRSSI: -80, referenceRSSI: -59, quality: 1, timestamp: 102)
        let smoothed = -70 - 10 * (1 - exp(-1.0))
        XCTAssertEqual(smoothed, -76.32, accuracy: 0.01)
        XCTAssertEqual(distance, pow(10, (-59 - smoothed) / 28.0), accuracy: 1e-5)
        XCTAssertEqual(store.measurement(beaconName: "B1", source: .rssi)?.rssi, -80)
    }

    func testRangingFallsBackToRSSIAfterStaleAge() {
        let store = makeStore()
        store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 0.9, timestamp: 100)
        store.recordRSSI(beaconName: "B1", rawDistance: 5.0, rssi: -75, quality: 0.6, timestamp: 102.5)
        XCTAssertTrue(store.shouldUseRSSI(for: "B1", at: 102.5))
        XCTAssertEqual(store.selection(for: "B1", at: 102.5)?.source, .rssi)
        XCTAssertEqual(store.selection(for: "B1", at: 102.5)?.measurement.distanceMeters ?? 0, 5.0, accuracy: 1e-9)
    }

    func testFiltersAreIndependentPerSource() {
        let store = makeStore()
        for index in 0..<10 {
            store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 1, timestamp: 100 + Double(index) * 0.1)
        }
        let first = store.recordRSSI(beaconName: "B1", rawDistance: 9.0, rssi: -80, quality: 1, timestamp: 101)
        XCTAssertEqual(first, 9.0, accuracy: 1e-9)
    }

    func testStaleMeasurementsExpireAndResetFilter() {
        let store = makeStore()
        store.recordRanging(beaconName: "B1", accuracy: 2.0, rssi: -60, quality: 1, timestamp: 100)
        store.expireStaleMeasurements(at: 102.1)
        XCTAssertNil(store.measurement(beaconName: "B1", source: .ranging))
        let value = store.recordRanging(beaconName: "B1", accuracy: 7.0, rssi: -60, quality: 1, timestamp: 103)
        XCTAssertEqual(value ?? -1, 7.0, accuracy: 1e-9)
    }

    func testInvalidRangingCallbackIsNotFresh() {
        let store = makeStore()
        XCTAssertNil(store.recordRanging(beaconName: "B1", accuracy: -1, rssi: 0, quality: 0.1, timestamp: 100))
        XCTAssertNil(store.selection(for: "B1", at: 100))
    }
}
