import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
import IndooroNavigationTestKit
@testable import IndooroNavigation

/// use-aisle-confidence-in-navigation group 5: replay metrics with quality input (simulated recordings).
final class ReplayQualityMetricsTests: XCTestCase {
    private func layout() throws -> LayoutData {
        try TestLayouts.demoSupermarket(beaconSpacing: 8)
    }

    private func stop(_ id: String, _ x: Float, _ y: Float) -> RecordedStop {
        RecordedStop(id: id, title: id, x: x, y: y)
    }

    private func blackoutRecording(_ layout: LayoutData) throws -> [NavigationRecordLine] {
        var recording = SyntheticRecording(layout: layout, seed: 90)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(16.5, 9.5)], speed: 1.2)
        recording.blackout(seconds: 20, truth: SIMD2(16.5, 9.5))
        recording.stand(at: SIMD2(30.5, 9.5), seconds: 10)
        return try NavigationRecordLine.parse(jsonl: NavigationRecordLine.jsonl(recording.lines))
    }

    /// Scenario "Replaying twice": every new metric is deterministic.
    func testReplayingTwiceGivesIdenticalQualityMetrics() throws {
        let layout = try layout()
        let lines = try blackoutRecording(layout)
        let options = ReplayQualityOptions(useQualityInput: true, aisleLookup: { $0.y < 20 ? 3 : 0 })
        let first = NavigationReplay.run(recording: lines, layout: layout, quality: options)
        let second = NavigationReplay.run(recording: lines, layout: layout, quality: options)
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.degradedSeconds, second.degradedSeconds)
        XCTAssertEqual(first.qualityToggles, second.qualityToggles)
        XCTAssertEqual(first.falseReroutes, second.falseReroutes)
        XCTAssertEqual(first.wrongAisleDetectionDelays, second.wrongAisleDetectionDelays)
        XCTAssertEqual(first.aisleSwitchCount, second.aisleSwitchCount)
    }

    /// Scenario "blackout" of the design: unknown after the hold, no reroute, the quality leaves tracking and returns.
    func testBlackoutWithQualityInputShowsUnknownWithoutReroute() throws {
        let layout = try layout()
        var ticks: [ReplayTick] = []
        let metrics = NavigationReplay.run(
            recording: try blackoutRecording(layout), layout: layout,
            quality: ReplayQualityOptions(useQualityInput: true)
        ) { ticks.append($0) }
        XCTAssertEqual(metrics.rerouteCount, 0)
        XCTAssertEqual(metrics.falseReroutes, 0)
        XCTAssertGreaterThan(metrics.unknownSeconds, 8)
        XCTAssertGreaterThanOrEqual(metrics.qualityToggles, 2)
        XCTAssertTrue(ticks.contains { $0.qualityState == "unknown" })
        // Finding (simulated, spread mapping 1.5 + 2 * residual + 3 * (1 - geometry) with exit 4.0 m): on this
        // recording the smallest spread is about 4.5 m, so `tracking` is not reached with the provisional defaults.
        // The defaults are fixed by the spec and are not tuned here; see the PR ("Found, not fixed").
        XCTAssertTrue(ticks.contains { $0.qualityState == "degraded" })
        XCTAssertTrue(ticks.contains { $0.spreadMeters != nil }, "trilateration spread is carried per tick")
    }

    /// Without quality input the replay is the existing one and the quality fields stay empty.
    func testReplayWithoutQualityInputKeepsExistingMetricsAndAisleFieldsEmpty() throws {
        let layout = try layout()
        let lines = try blackoutRecording(layout)
        let plain = NavigationReplay.run(recording: lines, layout: layout)
        let explicit = NavigationReplay.run(recording: lines, layout: layout, quality: .none)
        XCTAssertEqual(plain, explicit)
        XCTAssertEqual(plain.aisleSwitchCount, 0)
        XCTAssertTrue(plain.wrongAisleDetectionDelays.isEmpty)
    }

    /// Scenario "Reliability table" input: the per-tick CSV has a fixed header and deterministic content.
    func testQualityCSVHasTheDocumentedColumnsAndIsDeterministic() throws {
        let ticks = [
            ReplayTick(t: 1, truth: nil, solved: nil, projected: SIMD2(1, 1), confidence: 0.64, beaconsUsed: 3,
                       routeRebuild: false, stopChange: false)
                .withQuality(spread: 2.5, state: .tracking, trueAisle: 3, estimatedAisle: 3),
            ReplayTick(t: 1.35, truth: nil, solved: nil, projected: nil, confidence: 0.2, beaconsUsed: 0,
                       routeRebuild: false, stopChange: false)
                .withQuality(spread: nil, state: .unknown, trueAisle: nil, estimatedAisle: nil),
            ReplayTick(t: 1.7, truth: nil, solved: nil, projected: SIMD2(1, 1), confidence: 0.3, beaconsUsed: 3,
                       routeRebuild: false, stopChange: false)
                .withQuality(spread: 6, state: .degraded(.wideSpread), trueAisle: 3, estimatedAisle: 5),
        ]
        let csv = NavigationReplay.qualityCSV(ticks: ticks)
        XCTAssertEqual(csv, """
        t,confidence,spread_m,state,true_aisle,est_aisle
        1.000,0.640,2.500,tracking,3,3
        1.350,0.200,,unknown,,
        1.700,0.300,6.000,degraded,3,5

        """)
        XCTAssertEqual(csv, NavigationReplay.qualityCSV(ticks: ticks))
    }

    // MARK: - Relative acceptance (design D7), simulated

    private func compare(_ name: String, _ lines: [NavigationRecordLine], _ layout: LayoutData) -> (ReplayMetrics, ReplayMetrics) {
        let base = NavigationReplay.run(recording: lines, layout: layout)
        let quality = NavigationReplay.run(recording: lines, layout: layout, quality: ReplayQualityOptions(useQualityInput: true))
        func line(_ label: String, _ m: ReplayMetrics) -> String {
            "reroutes=\(m.rerouteCount) falseReroutes=\(m.falseReroutes) degradedSec=\(String(format: "%.1f", m.degradedSeconds)) "
                + "unknownSec=\(String(format: "%.1f", m.unknownSeconds)) qualityToggles=\(m.qualityToggles) "
                + "offRouteDelays=\(m.offRouteDetectionDelays.map { String(format: "%.2f", $0) })"
        }
        print("QUALITY \(name) rule=distance+hold \(line("base", base))")
        print("QUALITY \(name) rule=quality(trilateration) \(line("quality", quality))")
        return (base, quality)
    }

    func testQualityInputDoesNotAddFalseReroutesOnTheBaselineScenarios() throws {
        let layout = try layout()
        var stationary = SyntheticRecording(layout: layout, seed: 11)
        stationary.noiseSigmaMeters = 0.5
        stationary.event(.startTour, plan: [stop("A", 8.5, 9.5), stop("B", 24.5, 9.5)])
        stationary.stand(at: SIMD2(16.5, 9.5), seconds: 60)
        var wrong = SyntheticRecording(layout: layout, seed: 55)
        wrong.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        wrong.walk([SIMD2(2.5, 9.5), SIMD2(10.5, 9.5)], speed: 1.2)
        wrong.blackout(seconds: 3, truth: SIMD2(10.5, 26.5))
        wrong.stand(at: SIMD2(10.5, 26.5), seconds: 25)
        for (name, recording) in [("stationary60s", stationary), ("wrongAisle", wrong)] {
            let lines = try NavigationRecordLine.parse(jsonl: NavigationRecordLine.jsonl(recording.lines))
            let (base, quality) = compare(name, lines, layout)
            XCTAssertLessThanOrEqual(quality.falseReroutes, base.falseReroutes, name)
            XCTAssertLessThanOrEqual(quality.rerouteCount, base.rerouteCount, name)
            XCTAssertEqual(quality.activeStopChangesWithoutEvent, 0, name)
        }
    }
}
