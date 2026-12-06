import Foundation
import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Golden traces of the replay (`add-positioning-strategy-interface`, design D9). They prove that the refactor behind
/// the `PositionEstimating` seam did not change a single tick. Inputs are synthetic (simulated), never measurements.
/// Re-recording needs a change note: see `TESTING.md`, "Golden traces".
final class GoldenTraceTests: XCTestCase {
    private func demoLayout() throws -> LayoutData {
        try TestLayouts.demoSupermarket(beaconSpacing: 8)
    }

    private func stop(_ id: String, _ x: Float, _ y: Float) -> RecordedStop {
        RecordedStop(id: id, title: id, x: x, y: y)
    }

    private func roundTrip(_ lines: [NavigationRecordLine]) throws -> [NavigationRecordLine] {
        try NavigationRecordLine.parse(jsonl: NavigationRecordLine.jsonl(lines))
    }

    private func fixtureDirectory() -> URL {
        GoldenTrace.directory.deletingLastPathComponent().appendingPathComponent("synthetic", isDirectory: true)
    }

    /// Records (or compares) one case and prints the summary used to judge whether the case is meaningful.
    private func check(
        _ name: String,
        _ recording: [NavigationRecordLine],
        layout: LayoutData,
        config: StabilizedNavigationConfig = .default,
        entrance: SIMD2<Float>? = nil
    ) throws {
        let lines = try GoldenTrace.record(name: name, recording: recording, layout: layout, config: config, entrance: entrance)
        let trace = try GoldenTrace.parse(lines)
        XCTAssertGreaterThan(trace.ticks.count, 20, "case \(name) must exercise the pipeline")
        let nilProjected = trace.ticks.filter { $0.projected == nil }.count
        // A held tick keeps the projected point although the solver moved on (`PositioningTick.wasHeld`); the tick
        // value does not expose the flag, so the summary counts "solver point present, projected point unchanged".
        var heldLike = 0
        for (previous, current) in zip(trace.ticks, trace.ticks.dropFirst())
        where current.solved != nil && current.solved != previous.solved && current.projected != nil && current.projected == previous.projected {
            heldLike += 1
        }
        let rebuilds = trace.ticks.filter(\.routeRebuild).count
        let stopChanges = trace.ticks.filter(\.stopChange).count
        print("GOLDEN \(name) ticks=\(trace.ticks.count) projectedNil=\(nilProjected) heldProxy=\(heldLike) routeRebuild=\(rebuilds) stopChange=\(stopChanges)")
        try GoldenTrace.assertMatchesGolden(name: name, lines: lines)
    }

    // MARK: Cases

    func testSyntheticTestraumFixture() throws {
        let directory = fixtureDirectory()
        let text = try String(contentsOf: directory.appendingPathComponent("synthetic-testraum-2026-10-19-1.jsonl"), encoding: .utf8)
        let layoutData = try Data(contentsOf: directory.appendingPathComponent("layout-synthetic-testraum.json"))
        let layout = try JSONDecoder().decode(LayoutData.self, from: layoutData)
        try check("synthetic-testraum-2026-10-19-1", try NavigationRecordLine.parse(jsonl: text), layout: layout)
    }

    private func walkRecording(seed: UInt64, layout: LayoutData) -> SyntheticRecording {
        var recording = SyntheticRecording(layout: layout, seed: seed)
        recording.signalModel = .legacyCircular // golden inputs stay on the old generator (re-baseline is separate)
        recording.noiseSigmaMeters = 0.3 + 0.1 * Double(seed)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2, outlierEvery: seed == 2 ? 9 : nil)
        recording.stand(at: SIMD2(30.5, 9.5), seconds: 3)
        return recording
    }

    func testDemoWalkSeed1() throws {
        let layout = try demoLayout()
        try check("demo-walk-seed-1", try roundTrip(walkRecording(seed: 1, layout: layout).lines), layout: layout)
    }

    func testDemoWalkSeed2WithOutliers() throws {
        let layout = try demoLayout()
        try check("demo-walk-seed-2", try roundTrip(walkRecording(seed: 2, layout: layout).lines), layout: layout)
    }

    func testDemoWalkSeed3() throws {
        let layout = try demoLayout()
        try check("demo-walk-seed-3", try roundTrip(walkRecording(seed: 3, layout: layout).lines), layout: layout)
    }

    func testWalkWithCalibrateEvent() throws {
        let layout = try demoLayout()
        var recording = SyntheticRecording(layout: layout, seed: 4)
        recording.signalModel = .legacyCircular // golden inputs stay on the old generator (re-baseline is separate)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(14.5, 9.5)], speed: 1.2)
        recording.event(.calibrate, x: 14.5, y: 9.5)
        recording.walk([SIMD2(14.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2)
        try check("walk-with-calibrate", try roundTrip(recording.lines), layout: layout)
    }

    func testWalkWithMotionAidOn() throws {
        let layout = try demoLayout()
        var recording = SyntheticRecording(layout: layout, seed: 5)
        recording.signalModel = .legacyCircular // golden inputs stay on the old generator (re-baseline is separate)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2)
        var lines = recording.lines
        let first = lines.first?.timestamp ?? 0
        let last = lines.last?.timestamp ?? 0
        var steps = 0
        var time = first
        while time <= last {
            steps += 2
            lines.append(.step(StepRecord(t: time, steps: steps, distance: Double(steps) * 0.7, source: "pedometer")))
            lines.append(.heading(HeadingRecord(t: time + 0.05, degrees: 90, accuracy: 8, source: "compass")))
            time += 1.5
        }
        var config = StabilizedNavigationConfig.default
        config.motion.motionAided = true
        try check("walk-motion-aided", try roundTrip(lines), layout: layout, config: config)
    }

    func testRangingOnlyRecording() throws {
        let layout = try demoLayout()
        var recording = SyntheticRecording(layout: layout, seed: 6)
        recording.signalModel = .legacyCircular // golden inputs stay on the old generator (re-baseline is separate)
        recording.source = .ranging
        recording.event(.startTour, plan: [stop("A", 30.5, 24.5)])
        recording.walk([SIMD2(8.5, 9.5), SIMD2(30.5, 9.5), SIMD2(30.5, 24.5)], speed: 1.1)
        try check("ranging-only", try roundTrip(recording.lines), layout: layout)
    }

    func testRSSIOnlyRecording() throws {
        let layout = try demoLayout()
        var recording = SyntheticRecording(layout: layout, seed: 7)
        recording.signalModel = .legacyCircular // golden inputs stay on the old generator (re-baseline is separate)
        recording.source = .rssi
        recording.event(.startTour, plan: [stop("A", 30.5, 24.5)])
        recording.walk([SIMD2(8.5, 9.5), SIMD2(30.5, 9.5), SIMD2(30.5, 24.5)], speed: 1.1)
        // RSSI values 0 and 127 must be dropped (same input in every run).
        var lines = recording.lines
        let anchor = lines.first?.timestamp ?? 0
        let beacon = recording.beacons.first?.name ?? "Indooro1"
        lines.append(.measurement(MeasurementRecord(t: anchor + 4, source: .rssi, beacon: beacon, rssi: 127)))
        lines.append(.measurement(MeasurementRecord(t: anchor + 4.1, source: .rssi, beacon: beacon, rssi: 0)))
        try check("rssi-only", try roundTrip(lines), layout: layout)
    }

    func testRecordingWithOneSilentBeaconAndBlackout() throws {
        let layout = try demoLayout()
        var recording = SyntheticRecording(layout: layout, seed: 8)
        recording.signalModel = .legacyCircular // golden inputs stay on the old generator (re-baseline is separate)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(16.5, 9.5)], speed: 1.2)
        recording.blackout(seconds: 4, truth: SIMD2(16.5, 9.5))
        recording.walk([SIMD2(16.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2)
        let silent = try XCTUnwrap(recording.beacons.dropFirst().first?.name)
        let lines = recording.lines.filter { line in
            if case .measurement(let record) = line { return record.beacon != silent }
            return true
        }
        try check("silent-beacon", try roundTrip(lines), layout: layout)
    }

    func testTourWithStopDoneEvents() throws {
        let layout = try demoLayout()
        var recording = SyntheticRecording(layout: layout, seed: 9)
        recording.signalModel = .legacyCircular // golden inputs stay on the old generator (re-baseline is separate)
        recording.noiseSigmaMeters = 0.5
        let plan = [stop("A", 8.5, 9.5), stop("B", 30.5, 9.5), stop("C", 30.5, 24.5)]
        recording.event(.startTour, plan: plan)
        recording.walk([SIMD2(2.5, 9.5), SIMD2(8.5, 9.5)], speed: 1.2)
        recording.stand(at: SIMD2(8.5, 9.5), seconds: 2)
        recording.event(.stopDone)
        recording.walk([SIMD2(8.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2)
        recording.event(.stopDone)
        recording.walk([SIMD2(30.5, 9.5), SIMD2(30.5, 24.5)], speed: 1.2)
        recording.event(.stopDone)
        try check("tour-stop-done", try roundTrip(recording.lines), layout: layout)
    }

    func testLargeOutliersEngageTheJumpGate() throws {
        let layout = try demoLayout()
        var recording = SyntheticRecording(layout: layout, seed: 10)
        recording.signalModel = .legacyCircular // golden inputs stay on the old generator (re-baseline is separate)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.0, outlierEvery: 4, outlierMeters: 25)
        try check("outliers-jump-gate", try roundTrip(recording.lines), layout: layout)
    }

    func testWalkingAwayFromTheRouteRebuildsIt() throws {
        let layout = try demoLayout()
        var recording = SyntheticRecording(layout: layout, seed: 11)
        recording.signalModel = .legacyCircular // golden inputs stay on the old generator (re-baseline is separate)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.stand(at: SIMD2(2.5, 9.5), seconds: 4)
        recording.walk([SIMD2(2.5, 9.5), SIMD2(2.5, 24.5), SIMD2(16.5, 24.5)], speed: 1.2)
        try check("off-route-reroute", try roundTrip(recording.lines), layout: layout)
    }

    // MARK: Helper self-checks

    func testComparisonReportsFirstDifferingTickAndField() throws {
        let layout = try demoLayout()
        let lines = try GoldenTrace.record(name: "self", recording: try roundTrip(walkRecording(seed: 1, layout: layout).lines), layout: layout)
        let original = try GoldenTrace.parse(lines)
        var changed = original
        let index = min(10, changed.ticks.count - 1)
        changed.ticks[index].confidence = (Float(bitPattern: changed.ticks[index].confidence) + 0.01).bitPattern
        let exactDifferences = GoldenTrace.differences(actual: changed, expected: original, exact: true)
        XCTAssertEqual(exactDifferences.count, 1)
        XCTAssertTrue(exactDifferences[0].hasPrefix("tick \(index) confidence"), exactDifferences[0])
        // 0.01 is above the probability class (1e-4), so tolerance mode reports it too.
        XCTAssertFalse(GoldenTrace.differences(actual: changed, expected: original, exact: false).isEmpty)
        // Below the class only exact mode complains.
        var tiny = original
        tiny.ticks[index].confidence = (Float(bitPattern: tiny.ticks[index].confidence) + 1e-6).bitPattern
        XCTAssertFalse(GoldenTrace.differences(actual: tiny, expected: original, exact: true).isEmpty)
        XCTAssertTrue(GoldenTrace.differences(actual: tiny, expected: original, exact: false).isEmpty)
    }

    func testTraceIsDeterministicWithinOneProcess() throws {
        let layout = try demoLayout()
        let recording = try roundTrip(walkRecording(seed: 2, layout: layout).lines)
        let first = try GoldenTrace.record(name: "same", recording: recording, layout: layout)
        let second = try GoldenTrace.record(name: "same", recording: recording, layout: layout)
        XCTAssertEqual(first, second)
    }
}
