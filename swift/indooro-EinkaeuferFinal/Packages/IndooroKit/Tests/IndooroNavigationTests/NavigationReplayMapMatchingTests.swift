import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Spec `map-matching`: replay metrics `projectedShelfCrossings`, `mapMatchHeldTicks`, `mapMatchRelocations`.
/// Recordings are synthetic (simulated), not measurements.
final class NavigationReplayMapMatchingTests: XCTestCase {
    private func layout() throws -> LayoutData {
        try TestLayouts.demoSupermarket(beaconSpacing: 8)
    }

    func testMetricCountsAShelfCrossing() throws {
        let layout = try layout()
        let graph = NavigationReplay.makeGraph(layout)
        let width = layout.gridSize.columns, height = layout.gridSize.rows
        XCTAssertTrue(NavigationReplay.stepCrossesBlockedCell(
            from: SIMD2(33.5, 55.5), to: SIMD2(33.5, 59.5), graph: graph, gridWidth: width, gridHeight: height
        ))
        XCTAssertEqual(NavigationReplay.shelfCrossingCount(
            points: [SIMD2(33.5, 55.5), SIMD2(33.5, 59.5)], graph: graph, gridWidth: width, gridHeight: height
        ), 1)
        XCTAssertEqual(NavigationReplay.shelfCrossingCount(
            points: [SIMD2(33.5, 55.5), SIMD2(32.5, 55.5), SIMD2(31.5, 55.5)], graph: graph, gridWidth: width, gridHeight: height
        ), 0)
    }

    /// The truth oscillates by 0.5 m around the shelf midline y = 57.5 (period 6 s) for 25 s after a calibration in the upper
    /// aisle, with small range noise and the legacy Gaussian generator, so that the smoothed estimate stays on the
    /// midline (simulated; the SignalTruth generator makes the solved point wander by metres, see the PR).
    private func midlineRecording(seed: UInt64) throws -> (LayoutData, [NavigationRecordLine]) {
        let layout = try layout()
        var recording = SyntheticRecording(layout: layout, seed: seed)
        recording.signalModel = .legacyCircular
        recording.noiseSigmaMeters = 0.05
        recording.event(.calibrate, x: 33.5, y: 55.5)
        for index in 0..<72 {
            recording.stand(at: SIMD2(33.5, 57.5 + 0.5 * Float(sin(2 * Double.pi * Double(index) * 0.35 / 6))), seconds: 0.35)
        }
        return (layout, recording.lines)
    }

    func testWobbleOnTheShelfMidlineWithStageOffAndOn() throws {
        let (layout, lines) = try midlineRecording(seed: 11)
        var off = StabilizedNavigationConfig.default
        off.mapMatching.enabled = false
        var on = off
        on.mapMatching.enabled = true

        let metricsOff = NavigationReplay.run(recording: lines, layout: layout, config: off)
        let metricsOn = NavigationReplay.run(recording: lines, layout: layout, config: on)
        print("REPLAY simulated mapMatching midline off crossings=\(metricsOff.projectedShelfCrossings) held=\(metricsOff.mapMatchHeldTicks) reloc=\(metricsOff.mapMatchRelocations) | on crossings=\(metricsOn.projectedShelfCrossings) held=\(metricsOn.mapMatchHeldTicks) reloc=\(metricsOn.mapMatchRelocations)")
        XCTAssertGreaterThanOrEqual(metricsOff.projectedShelfCrossings, 1)
        XCTAssertEqual(metricsOff.mapMatchHeldTicks, 0)
        XCTAssertEqual(metricsOff.mapMatchRelocations, 0)
        XCTAssertEqual(metricsOn.projectedShelfCrossings, 0)
        XCTAssertEqual(metricsOn.mapMatchRelocations, 0)
    }

    func testFlagOffReplayEqualsTheDefaultConfigReplay() throws {
        let (layout, lines) = try midlineRecording(seed: 11)
        var explicitOff = StabilizedNavigationConfig.default
        explicitOff.mapMatching.enabled = false
        XCTAssertEqual(
            NavigationReplay.run(recording: lines, layout: layout, config: explicitOff),
            NavigationReplay.run(recording: lines, layout: layout)
        )
    }

    func testNewMetricsAreOutsideEquality() {
        var a = ReplayMetrics()
        var b = ReplayMetrics()
        a.projectedShelfCrossings = 3
        a.mapMatchHeldTicks = 2
        a.mapMatchRelocations = 1
        b.projectedShelfCrossings = 0
        XCTAssertEqual(a, b)
    }
}
