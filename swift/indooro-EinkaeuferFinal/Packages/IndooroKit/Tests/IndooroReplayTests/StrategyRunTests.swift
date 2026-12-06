import IndooroModels
import IndooroNavigationTestKit
import XCTest
@testable import IndooroNavigation
@testable import IndooroReplay

final class StrategyRunTests: XCTestCase {
    private func lines() throws -> [NavigationRecordLine] {
        try NavigationRecordLine.parse(jsonl: ReplayFixtures.recordingText())
    }

    func testTickScheduleStartsAfterOneIntervalAndMarksTheWarmup() throws {
        let plan = ReplayPlan(recording: try lines(), config: .default)
        let interval = StabilizedNavigationConfig.default.beacon.updateIntervalSeconds
        let warmup = StabilizedNavigationConfig.default.beacon.warmupSeconds
        XCTAssertEqual(plan.ticks.first?.time ?? 0, plan.start + interval, accuracy: 1e-9)
        for (index, tick) in plan.ticks.enumerated() {
            XCTAssertEqual(tick.time, plan.start + Double(index + 1) * interval, accuracy: 1e-3)
            XCTAssertEqual(tick.isWarmup, tick.time - plan.start < warmup)
        }
        XCTAssertTrue(plan.ticks.first?.isWarmup == true)
        XCTAssertTrue(plan.ticks.contains { !$0.isWarmup })
    }

    func testNoEpochInsideTheWarmup() throws {
        let layout = try ReplayFixtures.layout()
        let plan = ReplayPlan(recording: try lines(), config: .default)
        let epochs = try StrategyRun.run(plan: plan, layout: layout, config: .default, strategyID: .trilateration)
        let first = try XCTUnwrap(epochs.first)
        XCTAssertGreaterThanOrEqual(first.t - plan.start, StabilizedNavigationConfig.default.beacon.warmupSeconds)
        XCTAssertEqual(epochs.count, plan.ticks.filter { !$0.isWarmup }.count)
    }

    func testStepAndHeadingLinesAreDroppedWithoutMotionAid() throws {
        var recording = try lines()
        recording.append(.step(StepRecord(t: 1_792_000_001, steps: 3, source: "pedometer")))
        recording.append(.heading(HeadingRecord(t: 1_792_000_001, degrees: 10, accuracy: 5, source: "compass")))
        let without = ReplayPlan(recording: recording, config: .default)
        XCTAssertEqual(without.lines.count, ReplayPlan(recording: try lines(), config: .default).lines.count)
        var aided = StabilizedNavigationConfig.default
        aided.motionAided = true
        XCTAssertEqual(ReplayPlan(recording: recording, config: aided).lines.count, without.lines.count + 2)
    }

    func testTwoStrategiesSeeTheSameObservations() throws {
        let layout = try ReplayFixtures.layout()
        let plan = ReplayPlan(recording: try lines(), config: .default)
        let registry = NearestBeaconStrategy.registry()
        let a = try StrategyRun.run(plan: plan, layout: layout, config: .default, strategyID: .trilateration, registry: registry)
        let b = try StrategyRun.run(plan: plan, layout: layout, config: .default, strategyID: NearestBeaconStrategy.strategyID, registry: registry)
        XCTAssertEqual(a.count, b.count)
        XCTAssertEqual(a.map(\.t), b.map(\.t))
        // The nearest-beacon strategy returns the position of an anchor; trilateration does not.
        let anchors = NavigationReplay.layoutBeacons(layout).map(\.point)
        let nearestPoints = b.compactMap(\.estimate.point)
        XCTAssertFalse(nearestPoints.isEmpty)
        XCTAssertTrue(nearestPoints.allSatisfy { anchors.contains($0) })
        XCTAssertNotEqual(a.map(\.estimate.point), b.map(\.estimate.point))
        XCTAssertTrue(b.allSatisfy { $0.estimate.spreadMeters == nil })
    }

    func testUnknownStrategyThrowsAndListsKnownIDs() throws {
        let layout = try ReplayFixtures.layout()
        let plan = ReplayPlan(recording: try lines(), config: .default)
        XCTAssertThrowsError(
            try StrategyRun.run(plan: plan, layout: layout, config: .default, strategyID: PositioningStrategyID("kalman2"))
        ) { error in
            XCTAssertEqual(error as? PositioningStrategyError, .unknown(id: "kalman2", known: ["trilateration", "weightedCentroid", "gridBayes"]))
        }
    }
}

/// Replaces `PipelineAgreementTests` of the removed comparison: the strategy loop and `NavigationReplay` must give
/// the same estimates tick for tick (warm-up 0), so the replay library cannot drift from the replay of the field tests.
final class StrategyAgreementTests: XCTestCase {
    func testStrategyRunMatchesNavigationReplayTickForTick() throws {
        var config = StabilizedNavigationConfig.default
        config.beacon.warmupSeconds = 0
        let lines = try NavigationRecordLine.parse(jsonl: ReplayFixtures.recordingText())
        let layout = try ReplayFixtures.layout()

        var replayTicks: [ReplayTick] = []
        _ = NavigationReplay.run(recording: lines, layout: layout, config: config) { replayTicks.append($0) }
        let plan = ReplayPlan(recording: lines, config: config)
        let epochs = try StrategyRun.run(plan: plan, layout: layout, config: config, strategyID: .trilateration)

        XCTAssertGreaterThan(replayTicks.count, 100)
        XCTAssertEqual(epochs.count, replayTicks.count)
        for (expected, actual) in zip(replayTicks, epochs) {
            XCTAssertEqual(actual.t, expected.t, accuracy: 1e-9)
            XCTAssertEqual(actual.estimate.point, expected.projected, "projected at t=\(expected.t)")
            XCTAssertEqual(actual.estimate.rawPoint, expected.solved, "solved at t=\(expected.t)")
            XCTAssertEqual(actual.estimate.beaconsUsed, expected.beaconsUsed, "measurements at t=\(expected.t)")
            XCTAssertEqual(actual.estimate.confidence, expected.confidence, "confidence at t=\(expected.t)")
        }
        XCTAssertGreaterThan(epochs.filter { $0.estimate.point != nil }.count, 100)
    }

    func testWarmupTicksProduceNoEpochs() throws {
        let result = try ReplayFixtures.run()
        let noWarmup = try ReplayFixtures.run(warmupSeconds: 0)
        XCTAssertGreaterThan(noWarmup.epochCount, result.epochCount)
    }
}
