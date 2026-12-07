import Foundation
import IndooroNavigationTestKit
import XCTest
@testable import IndooroNavigation

/// F1: `KalmanFilter` (legacy distance filter, kept selectable for replay comparison).
enum KalmanFilterProperties {
    static func f1(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("F1", iterations: 200, environment: environment) { rng, index in
            let process = rng.nextDouble(in: 0.0001...1)
            let measurement = rng.nextDouble(in: 0.01...10)
            let filter = KalmanFilter(processNoise: process, measurementNoise: measurement)
            let inputs = (0..<rng.nextInt(in: 1...growingSize(caseIndex: index, minimum: 1, maximum: 80))).map { _ in
                rng.nextDouble(in: -1000...1000)
            }
            if filter.isInitialized { return "a new filter is initialised" }
            var low = Double.infinity, high = -Double.infinity
            var outputs: [Double] = []
            for (position, value) in inputs.enumerated() {
                low = min(low, value)
                high = max(high, value)
                let output = filter.filter(value)
                outputs.append(output)
                if position == 0, output != value { return "first output \(output) differs from first input \(value)" }
                let slack = 1e-9 * max(1, abs(low), abs(high))
                if !(output >= low - slack && output <= high + slack) {
                    return "output \(output) outside [\(low), \(high)] at step \(position) (R \(process), Q \(measurement))"
                }
                if !filter.isInitialized { return "filter not initialised after input \(position)" }
            }

            // reset() behaves like a fresh filter on the same follow-up sequence.
            filter.reset()
            if filter.isInitialized { return "isInitialized after reset" }
            let fresh = KalmanFilter(processNoise: process, measurementNoise: measurement)
            for value in inputs.reversed() where filter.filter(value) != fresh.filter(value) {
                return "after reset the filter differs from a fresh filter for input \(value)"
            }
            return nil
        }
    }

    /// Monotonic convergence to a constant. Process noise has a lower bound here: the gain of this filter decays
    /// towards `sqrt(R / Q)` (about `1 / n` when R is tiny), so 400 updates reach 1e-3 only for R >= 0.01.
    /// The monotone part (the error is scaled by `1 - K` with K in (0, 1)) holds for every R > 0 and is checked in F1.
    static func f1Convergence(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("F1.convergence", iterations: 200, environment: environment) { rng, _ in
            let filter = KalmanFilter(processNoise: rng.nextDouble(in: 0.01...1), measurementNoise: rng.nextDouble(in: 0.1...10))
            let target = rng.nextDouble(in: -50...50)
            let start = target + rng.element(of: [-1.0, 1.0]) * rng.nextDouble(in: 1...100)
            _ = filter.filter(start)
            var previousError = abs(start - target)
            var output = start
            for step in 0..<400 {
                output = filter.filter(target)
                let error = abs(output - target)
                if error > previousError + 1e-12 { return "error grew from \(previousError) to \(error) at update \(step)" }
                previousError = error
            }
            return previousError < 1e-3 ? nil : "error \(previousError) after 400 updates"
        }
    }

    /// Monotone clause for the whole documented range, including tiny process noise.
    static func f1Monotone(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("F1.monotone", iterations: 200, environment: environment) { rng, _ in
            let filter = KalmanFilter(processNoise: rng.nextDouble(in: 1e-6...1), measurementNoise: rng.nextDouble(in: 0.01...10))
            _ = filter.filter(10)
            var previous = 6.0
            for step in 0..<400 {
                let error = abs(filter.filter(4) - 4)
                if error > previous + 1e-12 { return "error grew from \(previous) to \(error) at update \(step)" }
                previous = error
            }
            return nil
        }
    }
}

final class KalmanFilterPropertyTests: XCTestCase {
    func testF1OutputStaysInsideInputRangeAndResetEqualsFreshFilter() {
        assertProperty(KalmanFilterProperties.f1())
    }

    func testF1ConstantInputConvergesMonotonically() {
        assertProperty(KalmanFilterProperties.f1Convergence())
        assertProperty(KalmanFilterProperties.f1Monotone())
    }

    func testConstantInputScenarioOfTheSpec() {
        let filter = KalmanFilter()
        XCTAssertEqual(filter.filter(10), 10)
        var previous = 6.0
        var last = 10.0
        for _ in 0..<400 {
            last = filter.filter(4)
            XCTAssertLessThanOrEqual(abs(last - 4), previous + 1e-12)
            previous = abs(last - 4)
        }
        XCTAssertLessThan(abs(last - 4), 0.001)
    }

    /// Documents current behaviour, not a requirement: non-finite input is not rejected. NaN yields NaN once and the
    /// next input re-initialises the filter; an infinite input is stored, and the next finite input turns it into NaN
    /// (inf - inf) before the filter re-initialises.
    func testNonFiniteInputCharacterisation() {
        let afterNaN = KalmanFilter()
        XCTAssertEqual(afterNaN.filter(5), 5)
        XCTAssertTrue(afterNaN.filter(.nan).isNaN)
        XCTAssertFalse(afterNaN.isInitialized)
        XCTAssertEqual(afterNaN.filter(7), 7, "the next input re-initialises the filter")
        XCTAssertTrue(afterNaN.isInitialized)

        let firstNaN = KalmanFilter()
        XCTAssertTrue(firstNaN.filter(.nan).isNaN)
        XCTAssertFalse(firstNaN.isInitialized)
        XCTAssertEqual(firstNaN.filter(3), 3)

        let afterInfinity = KalmanFilter()
        XCTAssertEqual(afterInfinity.filter(5), 5)
        XCTAssertEqual(afterInfinity.filter(.infinity), .infinity)
        XCTAssertTrue(afterInfinity.isInitialized)
        XCTAssertTrue(afterInfinity.filter(2).isNaN, "inf - inf")
        XCTAssertFalse(afterInfinity.isInitialized)
        XCTAssertEqual(afterInfinity.filter(2), 2)
    }
}
