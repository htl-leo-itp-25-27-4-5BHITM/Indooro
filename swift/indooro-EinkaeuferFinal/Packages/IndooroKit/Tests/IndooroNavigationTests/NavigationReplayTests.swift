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

    // MARK: - add-positioning-outlier-and-stale-beacon-handling (group 4, simulated fixtures)

    private func gatedConfig(_ kind: BeaconFilterKind, flag: Bool) -> StabilizedNavigationConfig {
        var config = StabilizedNavigationConfig.default
        config.beacon.filterKind = kind
        config.beacon.outlierRejection = flag
        return config
    }

    /// `legacy`: distance plus Gaussian metres (`.legacyCircular`), i.e. consistent distances. The default
    /// `SignalTruth` generator converts RSSI with constants that differ from the solver's on purpose (EP-04 D5), so its
    /// distances are systematically biased and not "consistent data" in the sense of the spec scenarios.
    private func outlierRecording(outlierEvery: Int?, layout: LayoutData, legacy: Bool) throws -> [NavigationRecordLine] {
        var recording = SyntheticRecording(layout: layout, seed: 33)
        if legacy { recording.signalModel = .legacyCircular }
        recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        recording.walk([SIMD2(2.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2, outlierEvery: outlierEvery, outlierMeters: 6)
        return try roundTrip(recording.lines)
    }

    func testWalkOutliersGated() throws {
        let layout = try layout()
        let lines = try outlierRecording(outlierEvery: 9, layout: layout, legacy: true)
        for kind in BeaconFilterKind.allCases {
            let off = NavigationReplay.run(recording: lines, layout: layout, config: gatedConfig(kind, flag: false))
            let on = NavigationReplay.run(recording: lines, layout: layout, config: gatedConfig(kind, flag: true))
            let again = NavigationReplay.run(recording: lines, layout: layout, config: gatedConfig(kind, flag: true))
            report("walkOutliers.\(kind).off", off)
            report("walkOutliersGated.\(kind).on", on)
            print("REPLAY walkOutliersGated.\(kind) gated=\(on.gatedMeasurements) droppedTicks=\(on.droppedBeaconTicks) clockExpired=\(on.clockExpiredMeasurements)")
            XCTAssertEqual(on.rerouteCount, 0, "\(kind)")
            XCTAssertEqual(on.activeStopChangesWithoutEvent, 0, "\(kind)")
            XCTAssertLessThanOrEqual(on.projectedJumps, off.projectedJumps, "\(kind)")
            XCTAssertLessThanOrEqual(on.maxProjectedStepMeters, off.maxProjectedStepMeters + 1e-9, "\(kind)")
            XCTAssertGreaterThan(on.gatedMeasurements, 0, "\(kind)")
            XCTAssertEqual(on, again, "replaying twice gives equal metrics, gatedMeasurements included")
            XCTAssertEqual(off.gatedMeasurements, 0)
            XCTAssertEqual(off.droppedBeaconTicks, 0)
        }
    }

    func testWalkCleanGated() throws {
        let layout = try layout()
        let lines = try outlierRecording(outlierEvery: nil, layout: layout, legacy: true)
        for kind in BeaconFilterKind.allCases {
            let off = NavigationReplay.run(recording: lines, layout: layout, config: gatedConfig(kind, flag: false))
            let on = NavigationReplay.run(recording: lines, layout: layout, config: gatedConfig(kind, flag: true))
            report("walkClean.\(kind).on", on)
            XCTAssertEqual(on, off, "clean recording: the flag changes no metric, \(kind)")
            XCTAssertEqual(on.gatedMeasurements, 0)
            XCTAssertEqual(on.droppedBeaconTicks, 0)
            XCTAssertEqual(on.clockExpiredMeasurements, 0)
        }
    }

    /// Simulated A/B on the `SignalTruth` recordings (biased RSSI distances, EP-04 D5): not a pass/fail comparison of
    /// the flag, a regression guard with the values printed for BASELINE.md. Both flag settings stay free of reroutes
    /// and stop changes and are deterministic; the numbers are reported, not asserted as improvements.
    func testSignalTruthAbReportsFlagOffAndOn() throws {
        let layout = try layout()
        for (name, outlierEvery) in [("walkClean", Int?.none), ("walkOutliers", 9)] {
            let lines = try outlierRecording(outlierEvery: outlierEvery, layout: layout, legacy: false)
            for kind in BeaconFilterKind.allCases {
                for flag in [false, true] {
                    let metrics = NavigationReplay.run(recording: lines, layout: layout, config: gatedConfig(kind, flag: flag))
                    let again = NavigationReplay.run(recording: lines, layout: layout, config: gatedConfig(kind, flag: flag))
                    print("REPLAY signalTruth.\(name).\(kind).flag=\(flag) jumps=\(metrics.projectedJumps) maxStep=\(String(format: "%.2f", metrics.maxProjectedStepMeters)) "
                        + "reroutes=\(metrics.rerouteCount) gated=\(metrics.gatedMeasurements) droppedTicks=\(metrics.droppedBeaconTicks) ticks=\(metrics.tickCount)")
                    XCTAssertEqual(metrics.rerouteCount, 0)
                    XCTAssertEqual(metrics.activeStopChangesWithoutEvent, 0)
                    XCTAssertEqual(metrics, again)
                }
            }
        }
    }

    /// All beacons step by +6 m at one tick (dense layout, legacy ranging generator): every beacon is gated for
    /// `outlierConfirmations` readings, then accepted. The position is live again within confirmations ticks plus the
    /// stale age, and no reroute happens.
    func testAllBeaconsStep() throws {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 4)
        for kind in BeaconFilterKind.allCases {
            var recording = SyntheticRecording(layout: layout, seed: 61)
            recording.source = .ranging
            recording.signalModel = .legacyCircular
            recording.noiseSigmaMeters = 0.1
            recording.event(.startTour, plan: [stop("A", 30.5, 9.5)])
            recording.stand(at: SIMD2(12, 10), seconds: 12)
            let stepAt = recording.clock
            recording.stand(at: SIMD2(12, 10), seconds: 12)
            let stepped = try roundTrip(recording.lines).map { line -> NavigationRecordLine in
                guard case .measurement(var record) = line, record.t >= stepAt, let accuracy = record.accuracy else { return line }
                record.accuracy = accuracy + 6
                return .measurement(record)
            }
            var ticks: [ReplayTick] = []
            let metrics = NavigationReplay.run(recording: stepped, layout: layout, config: gatedConfig(kind, flag: true)) { ticks.append($0) }
            let ungated = NavigationReplay.run(recording: stepped, layout: layout, config: gatedConfig(kind, flag: false))
            report("allBeaconsStep.\(kind).on", metrics)
            report("allBeaconsStep.\(kind).off", ungated)
            print("REPLAY allBeaconsStep.\(kind) gated=\(metrics.gatedMeasurements) unknownSeconds=\(metrics.unknownSeconds)")
            let interval = StabilizedNavigationConfig.default.beacon.updateIntervalSeconds
            let allowed = Double(StabilizedNavigationConfig.default.beacon.outlierConfirmations) * interval
                + StabilizedNavigationConfig.default.beacon.staleMeasurementSeconds
            XCTAssertEqual(metrics.rerouteCount, 0, "\(kind)")
            XCTAssertGreaterThan(metrics.gatedMeasurements, 0, "\(kind): the step is gated first")
            XCTAssertLessThanOrEqual(metrics.unknownSeconds, allowed, "\(kind)")
            let afterStep = ticks.filter { $0.t >= stepAt + allowed }
            XCTAssertFalse(afterStep.isEmpty)
            XCTAssertTrue(afterStep.allSatisfy { if case .live = $0.display { return true } else { return false } }, "\(kind): live again after the step")
            XCTAssertTrue(ticks.allSatisfy { ($0.projected?.x.isFinite ?? true) && ($0.projected?.y.isFinite ?? true) })
        }
    }

    /// The replay driver sorts the timeline, so it cannot carry a non-monotonic clock. This scenario therefore drives
    /// the strategy directly with a wall clock that steps back by 30 s halfway (observation and tick use the same clock).
    func testClockBackStep() throws {
        let layout = try layout()
        var recording = SyntheticRecording(layout: layout, seed: 62)
        recording.signalModel = .legacyCircular
        recording.source = .ranging
        recording.stand(at: SIMD2(16.5, 9.5), seconds: 7)
        let stepAt = recording.clock
        // Silence right after the step: the held measurements (old stamps) are the only ones the tick can see.
        recording.blackout(seconds: 2, truth: SIMD2(16.5, 9.5))
        recording.stand(at: SIMD2(16.5, 9.5), seconds: 7)
        let lines = try roundTrip(recording.lines)
        func clock(_ t: TimeInterval) -> TimeInterval { t >= stepAt ? t - 30 : t }
        for kind in BeaconFilterKind.allCases {
            let strategy = TrilaterationStrategy(context: PositioningStrategyContext(layout: layout, config: gatedConfig(kind, flag: true)))
            var next = (lines.first?.timestamp ?? 0) + 0.35
            var index = 0
            var displays: [(t: TimeInterval, display: PositionDisplay, expired: Int)] = []
            let sorted = lines.sorted { $0.timestamp < $1.timestamp }
            while index < sorted.count {
                while index < sorted.count, sorted[index].timestamp <= next {
                    if case .measurement(var record) = sorted[index] {
                        record.t = clock(record.t)
                        strategy.observe(BeaconObservation(record))
                    }
                    index += 1
                }
                let estimate = strategy.estimate(at: clock(next))
                displays.append((clock(next), estimate.display ?? .unknown, strategy.lastTickDiagnostics.clockExpired.count))
                XCTAssertTrue(estimate.point?.x.isFinite ?? true)
                XCTAssertTrue(estimate.point?.y.isFinite ?? true)
                next += 0.35
            }
            let expired = displays.reduce(0) { $0 + $1.expired }
            print("REPLAY clockBackStep.\(kind) clockExpired=\(expired)")
            // During the silence after the step the held readings are 30 s in the future: expired by the clock rule.
            XCTAssertGreaterThan(expired, 0, "\(kind): old measurements expire at the step")
            let last = try XCTUnwrap(displays.last)
            if case .live = last.display {} else { XCTFail("\(kind): position recovers after the step, got \(last.display)") }
        }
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
