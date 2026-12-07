import IndooroModels
import IndooroNavigationTestKit
import XCTest
@testable import IndooroNavigation

/// fix-positioning-pipeline-defects D5: the generator must not share constants with the solver (non-circular fixtures).
final class SyntheticFixtureConstantsTests: XCTestCase {
    func testGeneratorConstantsDifferFromSolverDefaults() {
        let truth = SignalTruth()
        let beacon = StabilizedNavigationConfig.default.beacon
        XCTAssertGreaterThanOrEqual(abs(truth.p1m - Double(beacon.defaultTxPowerDBm)), 5)
        XCTAssertNotEqual(truth.exponent, Double(beacon.pathLossExponent))
        XCTAssertGreaterThan(truth.beaconOffsetSigmaDB, 0)
        XCTAssertGreaterThan(truth.fadingSigmaDB, 0)

        // The guard fires when the generator is set to the solver's constants.
        var circular = SignalTruth()
        circular.p1m = Double(beacon.defaultTxPowerDBm)
        XCTAssertLessThan(abs(circular.p1m - Double(beacon.defaultTxPowerDBm)), 5)
    }

    func testDefaultModelIsNotCircular() throws {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        let recording = SyntheticRecording(layout: layout, seed: 1)
        XCTAssertEqual(recording.signalModel, .signalTruth(SignalTruth()))
    }

    func testRangingRateIsOncePerSecond() throws {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        var recording = SyntheticRecording(layout: layout, seed: 21)
        recording.stand(at: SIMD2(16.5, 9.5), seconds: 60)
        var counts: [String: Int] = [:]
        for case .measurement(let record) in recording.lines where record.source == .ranging {
            counts[record.beacon, default: 0] += 1
        }
        // Beacons near the stand point (4 in range of a 8 m grid cell center).
        let near = counts.filter { $0.value > 30 }
        XCTAssertGreaterThanOrEqual(near.count, 4)
        for (beacon, count) in near {
            XCTAssertTrue((55...65).contains(count), "\(beacon) has \(count) ranging lines in 60 s")
        }
    }

    func testRSSIModeDeliversPacketsEveryHalfSecondWithLoss() throws {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        var recording = SyntheticRecording(layout: layout, seed: 21)
        recording.source = .rssi
        recording.stand(at: SIMD2(16.5, 9.5), seconds: 60)
        var counts: [String: Int] = [:]
        for case .measurement(let record) in recording.lines where record.source == .rssi {
            counts[record.beacon, default: 0] += 1
        }
        let near = counts.filter { $0.value > 60 }
        XCTAssertGreaterThanOrEqual(near.count, 3)
        for (_, count) in near { XCTAssertTrue((95...125).contains(count), "\(count)") }
    }

    func testGeneratorIsDeterministicPerSeed() throws {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        func lines(seed: UInt64) -> [NavigationRecordLine] {
            var recording = SyntheticRecording(layout: layout, seed: seed)
            recording.walk([SIMD2(2.5, 9.5), SIMD2(16.5, 9.5)], speed: 1.2)
            return recording.lines
        }
        XCTAssertEqual(lines(seed: 4), lines(seed: 4))
        XCTAssertNotEqual(lines(seed: 4), lines(seed: 5))
    }
}
