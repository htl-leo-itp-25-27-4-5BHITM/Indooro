import XCTest
import IndooroModels
import IndooroNavigationTestKit

/// Unit tests of the `assertClose` helper family of `IndooroNavigationTestKit`.
final class ReplayToleranceTests: XCTestCase {
    private func metrics(lag: Double = 1.0, jumps: Int = 0) -> ReplayMetricValues {
        ReplayMetricValues(
            tickCount: 100, rerouteCount: 1, projectedJumps: jumps, lowConfidenceToggles: 2,
            maxProjectedStepMeters: 1.5, meanLagMeters: lag, p95LagMeters: 2 * lag, reroutesPerMinute: 0.5
        )
    }

    func testEqualAndWithinTolerancePass() {
        assertClose(1.0 as Double, 1.0, accuracy: 0)
        assertClose(1.0 as Double, 1.0005, accuracy: 1e-3)
        assertClose(2.0 as Float, 2.00005, accuracy: 1e-4)
        assertClose(SIMD2<Float>(1, 2), SIMD2<Float>(1.0004, 1.9996), accuracy: 1e-3)
        assertClose(Double.nan, Double.nan, accuracy: 1e-3)
        assertReplayMetricsClose(metrics(), metrics())
        assertReplayMetricsClose(metrics(lag: 1.0), metrics(lag: 1.0005))
    }

    func testOutsideToleranceIsReportedWithToleranceClass() {
        XCTAssertFalse(isClose(1.0, 1.01, accuracy: 1e-3))
        XCTAssertTrue(isClose(1.0, 1.0005, accuracy: 1e-3))
        XCTAssertTrue(isClose(.nan, .nan, accuracy: 1e-3))

        let relative = replayMetricDeviations(metrics(lag: 1.0), metrics(lag: 1.5))
        XCTAssertEqual(relative.count, 2)
        XCTAssertTrue(relative.allSatisfy { $0.hasPrefix("[relative metric]") }, "\(relative)")

        let counts = replayMetricDeviations(metrics(jumps: 0), metrics(jumps: 1))
        XCTAssertEqual(counts.count, 1)
        XCTAssertTrue(counts[0].hasPrefix("[count] projectedJumps"), "\(counts)")

        var shifted = metrics()
        shifted.maxProjectedStepMeters += 0.01
        let position = replayMetricDeviations(shifted, metrics())
        XCTAssertEqual(position.count, 1)
        XCTAssertTrue(position[0].hasPrefix("[position]"), "\(position)")

        XCTAssertEqual(replayMetricDeviations(metrics(), metrics()), [])
    }
}
