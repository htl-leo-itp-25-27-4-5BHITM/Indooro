import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Requirement "Calibrating strategy wrapper" of device-rssi-calibration. The offsets are test values, not
/// measurements.
final class DeviceCalibratedStrategyTests: XCTestCase {
    private func table(_ entries: [(String, MeasurementSourceKind, Double)]) -> DeviceRSSIOffsetTable {
        DeviceRSSIOffsetTable(origin: .simulated, reference: "REF", entries: entries.map {
            DeviceRSSIOffsetEntry(receiver: $0.0, source: $0.1, offsetDb: $0.2, sigmaDb: 0, standardErrorDb: 0, pairs: 0, beacons: 0, cells: 0)
        })
    }

    private func wrapped(offset: Double?, source: MeasurementSourceKind = .rssi) -> (DeviceCalibratedStrategy, RecordingProbeStrategy) {
        let probe = RecordingProbeStrategy()
        let entries: [(String, MeasurementSourceKind, Double)] = offset.map { [("DEV", source, $0)] } ?? []
        return (DeviceCalibratedStrategy(wrapping: probe, offsets: table(entries), receiver: "DEV"), probe)
    }

    private func observation(_ rssi: Int, source: MeasurementSourceKind = .rssi) -> BeaconObservation {
        BeaconObservation(t: 5, beacon: "B1", source: source, rssi: rssi, accuracy: 2.5, proximity: .near, txPower: -59)
    }

    func testNegativeOffsetRaisesTheValue() {
        let (strategy, probe) = wrapped(offset: -8)
        strategy.observe(observation(-80))
        XCTAssertEqual(probe.observedRSSI, [-72])
    }

    func testFractionalOffsetRounds() {
        let (strategy, probe) = wrapped(offset: 4.4)
        strategy.observe(observation(-70))
        XCTAssertEqual(probe.observedRSSI, [-74])
    }

    func testRoundingIsAwayFromZeroOnHalves() {
        let (strategy, probe) = wrapped(offset: 0.5)
        strategy.observe(observation(-70))   // -70.5 -> -71
        strategy.observe(observation(-71))   // -71.5 -> -72
        XCTAssertEqual(probe.observedRSSI, [-71, -72])
    }

    func testInvalidReadingsPassThrough() {
        let (strategy, probe) = wrapped(offset: -8)
        for value in [0, 127, -111, -19] { strategy.observe(observation(value)) }
        XCTAssertEqual(probe.observedRSSI, [0, 127, -111, -19])
    }

    func testClampsIntoTheValidRange() {
        let (strategy, probe) = wrapped(offset: -8)
        strategy.observe(observation(-25))   // -17 -> clamp -20
        XCTAssertEqual(probe.observedRSSI, [-20])
        let (low, lowProbe) = wrapped(offset: 8)
        low.observe(observation(-105))       // -113 -> clamp -110
        XCTAssertEqual(lowProbe.observedRSSI, [-110])
    }

    func testSourceSpecificEntry() {
        let (strategy, probe) = wrapped(offset: -8, source: .ranging)
        strategy.observe(observation(-80, source: .rssi))
        strategy.observe(observation(-80, source: .ranging))
        XCTAssertEqual(probe.observedRSSI, [-80, -72])
    }

    func testNoEntryAndZeroOffsetForwardTheObservationUnchanged() {
        let none = wrapped(offset: nil)
        let zero = wrapped(offset: 0)
        let original = observation(-80)
        none.0.observe(original)
        zero.0.observe(original)
        XCTAssertEqual(none.1.observations, [original])
        XCTAssertEqual(zero.1.observations, [original])
    }

    func testOtherFieldsAreUnchanged() {
        let (strategy, probe) = wrapped(offset: -8)
        strategy.observe(observation(-80))
        let seen = probe.observations[0]
        XCTAssertEqual(seen, BeaconObservation(t: 5, beacon: "B1", source: .rssi, rssi: -72, accuracy: 2.5, proximity: .near, txPower: -59))
    }

    func testReceiverWithoutEntryIsUntouched() {
        let probe = RecordingProbeStrategy()
        let strategy = DeviceCalibratedStrategy(wrapping: probe, offsets: table([("DEV", .rssi, -8)]), receiver: "OTHER")
        strategy.observe(observation(-80))
        XCTAssertEqual(probe.observedRSSI, [-80])
    }

    func testEmptyAndMissingTableIsIdentity() {
        let probe = RecordingProbeStrategy()
        let strategy = DeviceCalibratedStrategy(wrapping: probe, offsets: nil, receiver: "DEV")
        strategy.observe(observation(-80))
        XCTAssertEqual(probe.observedRSSI, [-80])
    }

    func testOtherMembersAreForwarded() throws {
        let (strategy, probe) = wrapped(offset: -8)
        XCTAssertEqual(strategy.id, probe.id)
        strategy.observe(MotionObservation.steps(cumulative: 3, t: 1))
        strategy.observe(MotionObservation.heading(degrees: 90, accuracy: 5, t: 2))
        let estimate = strategy.estimate(at: 3)
        XCTAssertEqual(estimate, probe.estimateResult)
        let point = strategy.calibrate(to: SIMD2(4, 5), at: 6)
        XCTAssertEqual(point, SIMD2<Float>(7, 9))
        strategy.reconfigure(PositioningStrategyContext(layout: try TestLayouts.demoSupermarket(beaconSpacing: 8)))
        strategy.reset()
        probe.readings = ["B1": BeaconReading(rssi: -70, distanceMeters: 2, lastSeenAt: 1, quality: 0.5, txPower: nil)]
        XCTAssertEqual(strategy.beaconReadings(at: 9), probe.readings)
        XCTAssertEqual(probe.calls, [
            .motion(.steps(cumulative: 3, t: 1)),
            .motion(.heading(degrees: 90, accuracy: 5, t: 2)),
            .estimate(3),
            .calibrate(x: 4, y: 5, t: 6),
            .reconfigure,
            .reset,
            .beaconReadings(9),
        ])
    }
}
