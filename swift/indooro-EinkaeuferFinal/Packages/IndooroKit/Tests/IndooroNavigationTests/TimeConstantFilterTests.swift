import XCTest
@testable import IndooroNavigation

/// fix-positioning-pipeline-defects D4: time-constant filter. Numbers come from the spec scenarios (arithmetic on
/// synthetic input, not measurements).
final class TimeConstantFilterTests: XCTestCase {
    private func makeFilter(tau: TimeInterval = 2.0, maxDt: TimeInterval = 2.0) -> TimeConstantFilter {
        TimeConstantFilter(tau: tau, maxDt: maxDt)
    }

    func testFirstSampleInitialises() {
        var filter = makeFilter()
        XCTAssertFalse(filter.isInitialized)
        XCTAssertEqual(filter.update(-70, at: 10), -70)
        XCTAssertTrue(filter.isInitialized)
    }

    func testStepResponseIs632PercentAfterOneTau() {
        var filter = makeFilter()
        filter.update(-70, at: 0)
        let value = filter.update(-80, at: 2.0)
        XCTAssertEqual(value, -76.32, accuracy: 0.01)
        XCTAssertEqual(value, -70 - 10 * (1 - exp(-1.0)), accuracy: 1e-12)
    }

    func testRateIndependence() {
        var once = makeFilter()
        once.update(-70, at: 0)
        let single = once.update(-80, at: 2.0)

        var fourTimes = makeFilter()
        fourTimes.update(-70, at: 0)
        var last = 0.0
        for step in 1...4 { last = fourTimes.update(-80, at: 0.5 * Double(step)) }
        XCTAssertEqual(last, single, accuracy: 0.01)
        XCTAssertEqual(last, -76.32, accuracy: 0.01)
    }

    func testReset() {
        var filter = makeFilter()
        filter.update(-70, at: 0)
        filter.reset()
        XCTAssertFalse(filter.isInitialized)
        XCTAssertEqual(filter.update(-90, at: 5), -90)
    }

    func testDtIsClampedAtTheStaleAge() {
        var clamped = makeFilter(tau: 2.0, maxDt: 2.0)
        clamped.update(-70, at: 0)
        let afterLongGap = clamped.update(-80, at: 60)
        // dt is limited to 2.0 s: the gain is 1 - exp(-1), not (almost) 1.
        XCTAssertEqual(afterLongGap, -76.32, accuracy: 0.01)
    }

    func testNegativeDtAddsNoGain() {
        var filter = makeFilter()
        filter.update(-70, at: 10)
        XCTAssertEqual(filter.update(-80, at: 9), -70, accuracy: 1e-12)
    }

    func testDeterminism() {
        func run() -> [Double] {
            var filter = makeFilter()
            return stride(from: 0.0, to: 10.0, by: 0.35).enumerated().map { index, time in
                filter.update(-70 + Double(index % 5), at: time)
            }
        }
        XCTAssertEqual(run(), run())
    }

    func testStationaryDeviationFollowsTheArithmetic() {
        // 1 Hz samples, K = 1 - exp(-0.5) = 0.3935; deviation of the output = sigma * sqrt(K / (2 - K)).
        var rng = SplitMixLocal(seed: 7)
        var filter = makeFilter()
        var outputs: [Double] = []
        for step in 0..<4000 {
            outputs.append(filter.update(-70 + 4.0 * rng.gaussian(), at: Double(step)))
        }
        let tail = Array(outputs.dropFirst(100))
        let mean = tail.reduce(0, +) / Double(tail.count)
        let deviation = sqrt(tail.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(tail.count))
        let gain = 1 - exp(-0.5)
        XCTAssertEqual(deviation, 4.0 * sqrt(gain / (2 - gain)), accuracy: 0.15)
    }
}

/// Minimal seeded generator for this file (the shared one lives in IndooroNavigationTestKit).
private struct SplitMixLocal {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func gaussian() -> Double {
        let u1 = max(unit(), 1e-12), u2 = unit()
        return sqrt(-2 * log(u1)) * cos(2 * .pi * u2)
    }
}
