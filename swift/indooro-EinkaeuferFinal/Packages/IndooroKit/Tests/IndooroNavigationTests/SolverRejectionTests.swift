import XCTest
import IndooroModels
import IndooroNavigationTestKit
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Requirement "Solver rejects one inconsistent beacon only with redundancy"
/// (add-positioning-outlier-and-stale-beacon-handling). Pattern of `LayoutAndGraphTests`: solver built directly.
final class SolverRejectionTests: XCTestCase {
    private let bounds = CGRect(x: 0, y: 0, width: 40, height: 60)

    private func solver(flag: Bool) -> BeaconPositionSolver {
        var config = BeaconPositioningConfig()
        config.outlierRejection = flag
        return BeaconPositionSolver(bounds: bounds, config: config)
    }

    private func measurement(_ name: String, _ anchor: SIMD2<Float>, truth: SIMD2<Float>, extra: Float = 0) -> BeaconAnchorMeasurement {
        BeaconAnchorMeasurement(
            beaconName: name, anchorPoint: anchor,
            distanceMeters: simd_length(anchor - truth) + extra, quality: 1, ageSeconds: 0
        )
    }

    private let truth = SIMD2<Float>(15, 15)
    /// B1 is 2.9 m from the truth, so +8 m stays inside the 11 m usable range.
    private lazy var anchors: [(String, SIMD2<Float>)] = [
        ("B1", SIMD2(12.1, 15)), ("B2", SIMD2(8, 12)), ("B3", SIMD2(22, 12)), ("B4", SIMD2(12, 22)), ("B5", SIMD2(19, 8)),
    ]

    private func error(_ estimate: BeaconPositionEstimate?) -> Float {
        simd_length((estimate?.point ?? SIMD2(.infinity, .infinity)) - truth)
    }

    func testFiveBeaconsOneReadsEightMetresTooFar() {
        let input = anchors.map { measurement($0.0, $0.1, truth: truth, extra: $0.0 == "B1" ? 8 : 0) }
        let on = solver(flag: true).solve(measurements: input)
        let off = solver(flag: false).solve(measurements: input)
        XCTAssertEqual(on?.droppedBeaconName, "B1")
        XCTAssertEqual(on?.usedBeaconCount, 4)
        XCTAssertNil(off?.droppedBeaconName)
        XCTAssertEqual(off?.usedBeaconCount, 5)
        XCTAssertLessThan(error(on), error(off), "on \(error(on)) off \(error(off))")
        XCTAssertLessThan(error(on), 0.1)
    }

    func testExactlyThreeBeaconsAreNeverReduced() {
        let input = anchors.prefix(3).map { measurement($0.0, $0.1, truth: truth, extra: $0.0 == "B1" ? 8 : 0) }
        let on = solver(flag: true).solve(measurements: Array(input))
        XCTAssertNotNil(on)
        XCTAssertNil(on?.droppedBeaconName)
        XCTAssertEqual(on?.usedBeaconCount, 3)
    }

    func testCleanDataIsIdenticalOnAndOff() {
        for noiseSeed in 0..<20 {
            var rng = SplitMix64(seed: UInt64(noiseSeed))
            let input = anchors.map { measurement($0.0, $0.1, truth: truth, extra: Float(rng.nextDouble(in: -0.3...0.3))) }
            let on = solver(flag: true).solve(measurements: input)
            let off = solver(flag: false).solve(measurements: input)
            XCTAssertNil(on?.droppedBeaconName)
            XCTAssertEqual(on?.point, off?.point)
            XCTAssertEqual(on?.residualMeters, off?.residualMeters)
            XCTAssertEqual(on?.confidence, off?.confidence)
            XCTAssertEqual(on?.usedBeaconCount, off?.usedBeaconCount)
        }
    }

    /// Two beacons share one anchor and both read 8 m too far: equal residuals, the lowest name is dropped,
    /// independent of the order of the input. The improvement factor is set to 1 for this test only: dropping one of
    /// two equally bad beacons never reaches the production factor 0.6, and the test is about the tie-break.
    func testEqualResidualsAreBrokenByLowestBeaconName() {
        let doubled: [(String, SIMD2<Float>)] = [("B6", anchors[0].1), ("B1", anchors[0].1)] + Array(anchors.dropFirst())
        let input = doubled.map { measurement($0.0, $0.1, truth: truth, extra: $0.1 == anchors[0].1 ? 8 : 0) }
        for order in [input, Array(input.reversed()), Array(input.shuffled(using: &seeded))] {
            var tieConfig = BeaconPositioningConfig()
            tieConfig.outlierRejection = true
            tieConfig.solverRejectImprovementFactor = 1
            let result = BeaconPositionSolver(bounds: bounds, config: tieConfig).solve(measurements: order)
            XCTAssertEqual(result?.droppedBeaconName, "B1")
        }
    }

    private var seeded = SplitMix64(seed: 5)

    /// Four measurements whose largest residual exceeds 3.0 m but where leaving that beacon out does not reduce the
    /// weighted residual to 0.6 times or less: the original solution is kept.
    func testReducedSolutionThatIsNotClearlyBetterIsNotUsed() throws {
        let input = Self.notClearlyBetter.map {
            BeaconAnchorMeasurement(beaconName: $0.0, anchorPoint: SIMD2($0.1, $0.2), distanceMeters: $0.3, quality: 1, ageSeconds: 0)
        }
        let on = solver(flag: true).solve(measurements: input)
        let off = solver(flag: false).solve(measurements: input)
        let point = try XCTUnwrap(on?.point)
        let largest = input.map { abs(simd_length(point - $0.anchorPoint) - $0.distanceMeters) }.max() ?? 0
        XCTAssertGreaterThan(largest, 3.0, "the case must reach the residual limit, else it proves nothing")
        XCTAssertNil(on?.droppedBeaconName)
        XCTAssertEqual(on?.usedBeaconCount, 4)
        XCTAssertEqual(on?.point, off?.point)
    }

    /// name, anchor x, anchor y, measured distance. Symmetric construction: four anchors on the corners of a 10 m square
    /// all read 3 m (the centre is 7.07 m away from each), so every residual is about 4 m and no beacon is the culprit:
    /// leaving one out leaves a similarly bad fit.
    static let notClearlyBetter: [(String, Float, Float, Float)] = [
        ("B1", 10, 10, 3), ("B2", 20, 10, 3), ("B3", 10, 20, 3), ("B4", 20, 20, 3),
    ]
}
