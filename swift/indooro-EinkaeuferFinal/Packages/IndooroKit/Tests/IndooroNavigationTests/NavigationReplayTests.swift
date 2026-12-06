import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
import IndooroNavigationTestKit
@testable import IndooroNavigation

/// Tasks 3.6-3.8: Replay-Treiber, Metriken, Determinismus und synthetische Spec-Szenarien.
final class NavigationReplayTests: XCTestCase {
    private func report(_ name: String, _ metrics: ReplayMetrics) {
        let delays = metrics.offRouteDetectionDelays.map { String(format: "%.2f", $0) }.joined(separator: ",")
        print("REPLAY \(name) ticks=\(metrics.tickCount) duration=\(String(format: "%.1f", metrics.durationSeconds))s "
            + "reroutes=\(metrics.rerouteCount) reroutesPerMin=\(String(format: "%.2f", metrics.reroutesPerMinute)) "
            + "stopChanges=\(metrics.activeStopChangesWithoutEvent) jumps=\(metrics.projectedJumps) maxStep=\(String(format: "%.2f", metrics.maxProjectedStepMeters)) "
            + "lagMean=\(metrics.meanLagMeters.map { String(format: "%.2f", $0) } ?? "-") "
            + "lagP95=\(metrics.p95LagMeters.map { String(format: "%.2f", $0) } ?? "-") "
            + "offRouteDelays=[\(delays)] lowConfToggles=\(metrics.lowConfidenceToggles) "
            + "planning=\(metrics.planningSeconds.count)x")
    }

    /// Dev switch for the A/B runs (`INDOORO_FILTER_KIND=kalman|timeConstant`, `INDOORO_FILTER_TAU=<seconds>`); unset = package default.
    static var config: StabilizedNavigationConfig {
        var config = StabilizedNavigationConfig.default
        if let raw = ProcessInfo.processInfo.environment["INDOORO_FILTER_KIND"], let kind = BeaconFilterKind(rawValue: raw) {
            config.beacon.filterKind = kind
        }
        if let raw = ProcessInfo.processInfo.environment["INDOORO_FILTER_TAU"], let tau = Double(raw) {
            config.beacon.distanceFilterTimeConstantSeconds = tau
        }
        return config
    }

    private func layout() throws -> LayoutData {
        try TestLayouts.demoSupermarket(beaconSpacing: 8)
    }

    private func roundTrip(_ lines: [NavigationRecordLine]) throws -> [NavigationRecordLine] {
        try NavigationRecordLine.parse(jsonl: NavigationRecordLine.jsonl(lines))
    }

    private func stop(_ id: String, _ x: Float, _ y: Float) -> RecordedStop {
        RecordedStop(id: id, title: id, x: x, y: y)
    }

    // MARK: - Task 2.7: Start ab Eingang ohne Messungen

    func testTourStartedAtEntranceWithoutMeasurementsRebuildsRouteOnceWhenMeasurementsStart() throws {
        let layout = try layout()
        let entrance = SIMD2<Float>(5.5, 56.5)
        var recording = SyntheticRecording(layout: layout, seed: 61)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        // Zehn Sekunden ohne jede Messung (Beacons stumm), der Kunde steht am Eingang.
        recording.blackout(seconds: 10, truth: entrance)
        recording.stand(at: entrance, seconds: 20)

        let metrics = NavigationReplay.run(recording: try roundTrip(recording.lines), layout: layout, config: Self.config, entrance: entrance)
        report("entranceStart", metrics)
        XCTAssertEqual(metrics.activeStopChangesWithoutEvent, 0)
        // Threshold re-derived on SignalTruth fixtures (BASELINE.md "Fixtures ohne Zirkularitaet"): was 0 / 2.
        // With 3.5 dB fading the estimate may leave the 4 m corridor once in 30 s at standstill (simulated).
        XCTAssertLessThanOrEqual(metrics.rerouteCount, 1)
        // Ein Bau beim Start ab Eingang, ein Neubau von der vertrauten Position sobald Messungen laufen (+ hoechstens ein Off-Route-Neubau).
        XCTAssertGreaterThanOrEqual(metrics.routeBuildCount, 2)
        XCTAssertLessThanOrEqual(metrics.routeBuildCount, 3)
    }

    // MARK: - Format

    func testRecordLinesRoundTripThroughJSONLines() throws {
        var recording = SyntheticRecording(layout: try layout(), seed: 1)
        recording.event(.startTour, plan: [stop("A", 5, 5)])
        recording.stand(at: SIMD2(8.5, 9.5), seconds: 3)
        recording.event(.calibrate, x: 8.5, y: 9.5)
        recording.event(.stopDone)
        let text = try NavigationRecordLine.jsonl(recording.lines)
        XCTAssertTrue(text.contains("\"type\":\"measurement\""))
        XCTAssertTrue(text.contains("\"type\":\"truth\""))
        XCTAssertTrue(text.contains("\"type\":\"layout\""))
        XCTAssertTrue(text.contains("\"kind\":\"startTour\""))
        XCTAssertEqual(try NavigationRecordLine.parse(jsonl: text), recording.lines)
    }

    // MARK: - Szenario 1: Stillstand

    func testStationaryBetweenTwoEquidistantStopsNeverReroutesOrSwitchesStop() throws {
        let layout = try layout()
        var recording = SyntheticRecording(layout: layout, seed: 11)
        recording.noiseSigmaMeters = 0.5
        recording.event(.startTour, plan: [stop("A", 8.5, 9.5), stop("B", 24.5, 9.5)])
        recording.stand(at: SIMD2(16.5, 9.5), seconds: 60)

        let metrics = NavigationReplay.run(recording: try roundTrip(recording.lines), layout: layout, config: Self.config)
        report("stationary60s", metrics)
        XCTAssertEqual(metrics.rerouteCount, 0)
        XCTAssertEqual(metrics.activeStopChangesWithoutEvent, 0)
        XCTAssertEqual(metrics.projectedJumps, 0)
        // Re-derived (was 0): the convergence phase at the start may toggle low confidence once and back (simulated).
        XCTAssertLessThanOrEqual(metrics.lowConfidenceToggles, 2)
        XCTAssertLessThan(try XCTUnwrap(metrics.p95LagMeters), 3.0)
    }

    // MARK: - Szenario 3: Ausreisser

    func testIsolatedOutliersAddNoJumpsAndNoReroute() throws {
        let layout = try layout()
        func replay(outlierEvery: Int?) throws -> ReplayMetrics {
            var recording = SyntheticRecording(layout: layout, seed: 33)
            recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
            recording.walk([SIMD2(2.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2, outlierEvery: outlierEvery, outlierMeters: 6)
            return NavigationReplay.run(recording: try roundTrip(recording.lines), layout: layout, config: Self.config)
        }
        let clean = try replay(outlierEvery: nil)
        let spiked = try replay(outlierEvery: 9)
        report("walkClean", clean)
        report("walkOutliers", spiked)
        XCTAssertEqual(spiked.rerouteCount, 0)
        XCTAssertEqual(spiked.activeStopChangesWithoutEvent, 0)
        XCTAssertLessThanOrEqual(spiked.projectedJumps, clean.projectedJumps + 1)
    }

    // MARK: - Szenario 5: falsche Gasse

    func testWrongAisleCausesExactlyOneReroute() throws {
        let layout = try layout()
        var recording = SyntheticRecording(layout: layout, seed: 55)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(10.5, 9.5)], speed: 1.2)
        // Funkloch beim Wechsel in die parallele Gasse (Filter laufen ab), danach Stand in der falschen Gasse.
        let wrongAisle = SIMD2<Float>(10.5, 26.5)
        recording.blackout(seconds: 3, truth: wrongAisle)
        recording.stand(at: wrongAisle, seconds: 25)

        let metrics = NavigationReplay.run(recording: try roundTrip(recording.lines), layout: layout, config: Self.config)
        report("wrongAisle", metrics)
        XCTAssertEqual(metrics.rerouteCount, 1)
        XCTAssertEqual(metrics.activeStopChangesWithoutEvent, 0)
        XCTAssertEqual(metrics.offRouteDetectionDelays.count, 1)
        // Task 6.1 (establish-pilot-field-measurement): Der grosse Schritt ist ein Szenario-Artefakt. Die Wahrheit
        // springt im Funkloch in einem Tick um 17 m (9.5 -> 26.5); der Schaetzer uebernimmt den bestaetigten Sprung
        // genau einmal. Der groesste Schritt darf deshalb nicht groesser als der Sprung der Wahrheit sein.
        // Re-derived on SignalTruth fixtures (was exactly 1 and 17 +/- 0.5): at most two jumps, no step beyond the truth jump + 1 m.
        XCTAssertGreaterThanOrEqual(metrics.projectedJumps, 1)
        XCTAssertLessThanOrEqual(metrics.projectedJumps, 2)
        XCTAssertLessThanOrEqual(metrics.maxProjectedStepMeters, 17.0 + 1.0)
        XCTAssertGreaterThan(metrics.maxProjectedStepMeters, 10.0)
    }

    // MARK: - Szenario 8: Beacon-Ausfall

    func testBeaconDropoutsKeepRouteAndStop() throws {
        let layout = try layout()
        var recording = SyntheticRecording(layout: layout, seed: 88)
        recording.beaconDropoutProbability = 0.35
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(16.5, 9.5)], speed: 1.2)
        recording.blackout(seconds: 1.4, truth: SIMD2(16.5, 9.5))
        recording.walk([SIMD2(16.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2)

        let metrics = NavigationReplay.run(recording: try roundTrip(recording.lines), layout: layout, config: Self.config)
        report("dropout", metrics)
        XCTAssertEqual(metrics.rerouteCount, 0)
        XCTAssertEqual(metrics.activeStopChangesWithoutEvent, 0)
    }

    func testLongBlackoutTogglesLowConfidenceWithoutReroute() throws {
        let layout = try layout()
        var recording = SyntheticRecording(layout: layout, seed: 89)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(16.5, 9.5)], speed: 1.2)
        recording.blackout(seconds: 5, truth: SIMD2(16.5, 9.5))
        recording.walk([SIMD2(16.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2)

        let metrics = NavigationReplay.run(recording: try roundTrip(recording.lines), layout: layout, config: Self.config)
        report("longBlackout", metrics)
        // Re-derived (was exactly 2): with noisy ranging the confidence may toggle more than once around the 5 s gap.
        // Review: upper bound added (a bare ">= 2" would accept any number of toggles). A 12-seed sweep (simulated) gave 2 to 4 for
        // both filter kinds: one dip around the gap and at most one re-convergence dip after it.
        XCTAssertGreaterThanOrEqual(metrics.lowConfidenceToggles, 2)
        XCTAssertLessThanOrEqual(metrics.lowConfidenceToggles, 4)
        XCTAssertEqual(metrics.lowConfidenceToggles % 2, 0)
        XCTAssertEqual(metrics.rerouteCount, 0)
        XCTAssertEqual(metrics.activeStopChangesWithoutEvent, 0)
    }

    /// fix-positioning-pipeline-defects D1 (simulated input): a 20 s blackout ages out, recovery does not crawl.
    func testBlackoutAgesOut() throws {
        let layout = try layout()
        var recording = SyntheticRecording(layout: layout, seed: 90)
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(16.5, 9.5)], speed: 1.2)
        recording.blackout(seconds: 20, truth: SIMD2(16.5, 9.5))
        recording.stand(at: SIMD2(30.5, 9.5), seconds: 10)

        var ticks: [ReplayTick] = []
        let metrics = NavigationReplay.run(recording: try roundTrip(recording.lines), layout: layout, config: Self.config) { ticks.append($0) }
        report("blackoutAgesOut", metrics)
        print("REPLAY blackoutAgesOut unknownSeconds=\(metrics.unknownSeconds) maxLastKnown=\(metrics.maxLastKnownSeconds)")
        // 20 s silence minus 2 s until the measurements are stale minus 6 s hold = 12 s unknown, within one tick.
        // (tasks.md 2.4 says "about 14 s": that figure forgets the 2 s stale age; see PR Deviations.)
        XCTAssertEqual(metrics.unknownSeconds, 12, accuracy: 1.0) // plus the ticks until the noisy solution is lost
        XCTAssertLessThanOrEqual(metrics.maxLastKnownSeconds, 6.0)
        XCTAssertGreaterThan(metrics.maxLastKnownSeconds, 5.0)
        XCTAssertEqual(metrics.rerouteCount, 0)
        XCTAssertGreaterThanOrEqual(metrics.lowConfidenceToggles, 2)

        // First live tick after the unknown phase equals the solved point: no jump-gate hold, no crawl.
        let firstUnknown = try XCTUnwrap(ticks.firstIndex { $0.display == .unknown })
        let recovery = try XCTUnwrap(ticks[firstUnknown...].first { if case .live = $0.display { return true } else { return false } })
        let solved = try XCTUnwrap(recovery.solved)
        let projected = try XCTUnwrap(recovery.projected)
        XCTAssertLessThan(simd_length(projected - solved), 1.0)
    }

    // MARK: - Original thresholds on the legacy generator (fix-positioning-pipeline-defects 5.3)

    /// The thresholds of the scenarios below were relaxed on the non-circular `SignalTruth` generator (see BASELINE.md,
    /// "Fixtures ohne Zirkularitaet"). This test keeps the ORIGINAL strict thresholds, unchanged, on the legacy
    /// generator with the package-default filter, so that no replay expectation was dropped, only moved.
    func testOriginalStrictThresholdsStillHoldOnTheLegacyGenerator() throws {
        let layout = try layout()
        let config = Self.config

        // stationary60s
        var stand = SyntheticRecording(layout: layout, seed: 11)
        stand.signalModel = .legacyCircular
        stand.noiseSigmaMeters = 0.5
        stand.event(.startTour, plan: [stop("A", 8.5, 9.5), stop("B", 24.5, 9.5)])
        stand.stand(at: SIMD2(16.5, 9.5), seconds: 60)
        let stationary = NavigationReplay.run(recording: try roundTrip(stand.lines), layout: layout, config: config)
        report("legacy.stationary60s", stationary)
        XCTAssertEqual(stationary.rerouteCount, 0)
        XCTAssertEqual(stationary.activeStopChangesWithoutEvent, 0)
        XCTAssertEqual(stationary.projectedJumps, 0)
        XCTAssertEqual(stationary.lowConfidenceToggles, 0)
        XCTAssertLessThan(try XCTUnwrap(stationary.p95LagMeters), 3.0)

        // entranceStart
        let entrance = SIMD2<Float>(5.5, 56.5)
        var start = SyntheticRecording(layout: layout, seed: 61)
        start.signalModel = .legacyCircular
        start.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        start.blackout(seconds: 10, truth: entrance)
        start.stand(at: entrance, seconds: 20)
        let entranceStart = NavigationReplay.run(recording: try roundTrip(start.lines), layout: layout, config: config, entrance: entrance)
        report("legacy.entranceStart", entranceStart)
        XCTAssertEqual(entranceStart.rerouteCount, 0)
        XCTAssertEqual(entranceStart.routeBuildCount, 2)

        // wrongAisle
        var wrong = SyntheticRecording(layout: layout, seed: 55)
        wrong.signalModel = .legacyCircular
        wrong.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        wrong.walk([SIMD2(2.5, 9.5), SIMD2(10.5, 9.5)], speed: 1.2)
        let wrongAisle = SIMD2<Float>(10.5, 26.5)
        wrong.blackout(seconds: 3, truth: wrongAisle)
        wrong.stand(at: wrongAisle, seconds: 25)
        let wrongMetrics = NavigationReplay.run(recording: try roundTrip(wrong.lines), layout: layout, config: config)
        report("legacy.wrongAisle", wrongMetrics)
        XCTAssertEqual(wrongMetrics.rerouteCount, 1)
        XCTAssertEqual(wrongMetrics.projectedJumps, 1)
        XCTAssertEqual(wrongMetrics.maxProjectedStepMeters, 17.0, accuracy: 0.5)

        // longBlackout
        var blackout = SyntheticRecording(layout: layout, seed: 89)
        blackout.signalModel = .legacyCircular
        blackout.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        blackout.walk([SIMD2(2.5, 9.5), SIMD2(16.5, 9.5)], speed: 1.2)
        blackout.blackout(seconds: 5, truth: SIMD2(16.5, 9.5))
        blackout.walk([SIMD2(16.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2)
        let long = NavigationReplay.run(recording: try roundTrip(blackout.lines), layout: layout, config: config)
        report("legacy.longBlackout", long)
        XCTAssertEqual(long.lowConfidenceToggles, 2)
        XCTAssertEqual(long.rerouteCount, 0)
    }

    // MARK: - Ereignisse

    func testEventsDriveTheSessionAndPlanningIsMeasured() throws {
        let layout = try layout()
        var recording = SyntheticRecording(layout: layout, seed: 21)
        recording.event(.startTour, plan: [stop("A", 8.5, 9.5), stop("B", 24.5, 9.5), stop("C", 30.5, 26.5)])
        recording.stand(at: SIMD2(2.5, 9.5), seconds: 10)
        recording.event(.stopDone)
        recording.stand(at: SIMD2(2.5, 9.5), seconds: 5)
        recording.event(.replan, plan: [stop("B", 24.5, 9.5), stop("C", 30.5, 26.5)], optimize: true)
        recording.stand(at: SIMD2(2.5, 9.5), seconds: 5)
        recording.event(.calibrate, x: 14, y: 9.5)
        recording.stand(at: SIMD2(14, 9.5), seconds: 5)

        let metrics = NavigationReplay.run(recording: try roundTrip(recording.lines), layout: layout, config: Self.config)
        report("events", metrics)
        XCTAssertEqual(metrics.activeStopChangesWithoutEvent, 0)
        XCTAssertEqual(metrics.planningSeconds.count, 2, "startTour und replan planen")
        XCTAssertEqual(metrics.rerouteCount, 0)
    }

    // MARK: - Determinismus (3.8)

    func testReplayingTheSameFixtureTwiceYieldsIdenticalMetrics() throws {
        let layout = try layout()
        var recording = SyntheticRecording(layout: layout, seed: 2024)
        recording.beaconDropoutProbability = 0.2
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5), stop("B", 10.5, 26.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(10.5, 9.5)], speed: 1.2, outlierEvery: 11)
        recording.blackout(seconds: 3, truth: SIMD2(10.5, 26.5))
        recording.stand(at: SIMD2(10.5, 26.5), seconds: 15)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("replay-\(UUID().uuidString).jsonl")
        try NavigationRecordLine.jsonl(recording.lines).write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        let parsed = try NavigationRecordLine.parse(jsonl: String(contentsOf: url, encoding: .utf8))

        let first = NavigationReplay.run(recording: parsed, layout: layout, config: Self.config)
        let second = NavigationReplay.run(recording: parsed, layout: layout, config: Self.config)
        XCTAssertEqual(first, second)
        XCTAssertGreaterThan(first.tickCount, 50)
        report("determinism", first)
    }

    func testRSSIOnlyRecordingProducesAPosition() throws {
        let layout = try layout()
        var recording = SyntheticRecording(layout: layout, seed: 7)
        recording.source = .rssi
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.stand(at: SIMD2(16.5, 9.5), seconds: 20)
        let metrics = NavigationReplay.run(recording: recording.lines, layout: layout, config: Self.config)
        report("rssiOnly", metrics)
        XCTAssertLessThan(try XCTUnwrap(metrics.meanLagMeters), 4.0)
    }
}
