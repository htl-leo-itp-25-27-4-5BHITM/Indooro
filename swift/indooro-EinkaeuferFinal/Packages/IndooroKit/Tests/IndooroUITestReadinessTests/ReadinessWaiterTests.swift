import XCTest
@testable import IndooroUITestReadiness

/// Fake clock: `sleep` advances it by the requested pause, every evaluation advances it by `evaluationCost`
/// (one value per call, the last one repeats). Nothing here touches the real time.
private final class FakeClock {
    var now: TimeInterval = 1000
    var evaluations = 0
}

final class ReadinessWaiterTests: XCTestCase {
    private func makeWaiter(
        _ policy: ReadinessPolicy = ReadinessPolicy(),
        clock: FakeClock,
        advancing: Bool = true
    ) -> ReadinessWaiter {
        ReadinessWaiter(
            policy: policy,
            now: { clock.now },
            sleep: { pause in if advancing { clock.now += pause } }
        )
    }

    /// Runs the waiter with evaluations that cost `costs[i]` seconds (last cost repeats) and return `results[i]`
    /// (last result repeats).
    private func run(
        _ waiter: ReadinessWaiter,
        clock: FakeClock,
        costs: [TimeInterval],
        results: [Bool],
        advancing: Bool = true
    ) -> ReadinessOutcome {
        waiter.wait {
            let i = clock.evaluations
            clock.evaluations += 1
            if advancing { clock.now += costs[min(i, costs.count - 1)] }
            return results[min(i, results.count - 1)]
        }
    }

    func testReturnsReadyAtOnceWhenFirstEvaluationIsTrue() {
        let clock = FakeClock()
        let outcome = run(makeWaiter(clock: clock), clock: clock, costs: [0.4], results: [true])
        guard case .ready(let trace) = outcome else { return XCTFail("expected ready, got \(outcome)") }
        XCTAssertEqual(trace.count, 1)
        XCTAssertTrue(trace.first?.satisfied ?? false)
        XCTAssertEqual(clock.now, 1000.4, accuracy: 0.001, "no pause after a satisfied evaluation")
    }

    func testSlowFirstEvaluationDoesNotEndTheWait() {
        let clock = FakeClock()
        // First evaluation takes 29 s and is false; second is true.
        let outcome = run(makeWaiter(clock: clock), clock: clock, costs: [29, 1], results: [false, true])
        guard case .ready(let trace) = outcome else { return XCTFail("expected ready, got \(outcome)") }
        XCTAssertEqual(trace.count, 2)
        guard trace.count == 2 else { return }
        XCTAssertFalse(trace[0].satisfied)
        XCTAssertEqual(trace[0].duration, 29, accuracy: 0.001)
        XCTAssertTrue(trace[1].satisfied)
    }

    func testSlowEvaluationPastBudgetStillGetsTheMinimumNumberOfLooks() {
        // The old helper stopped after one evaluation of 30 s or more. Here 31 s per look must give 3 looks.
        let clock = FakeClock()
        let outcome = run(makeWaiter(clock: clock), clock: clock, costs: [31], results: [false, false, true])
        guard case .ready(let trace) = outcome else { return XCTFail("expected ready, got \(outcome)") }
        XCTAssertEqual(trace.count, 3)
    }

    func testNeverTrueEndsByBudgetAfterMinimumEvaluations() {
        let clock = FakeClock()
        let outcome = run(makeWaiter(clock: clock), clock: clock, costs: [1], results: [false])
        guard case .timedOut(let reason, let trace) = outcome else { return XCTFail("expected timedOut, got \(outcome)") }
        XCTAssertEqual(reason, .budgetAfterMinimum)
        XCTAssertGreaterThanOrEqual(trace.count, 3)
        guard trace.count >= 2 else { return }
        let last = trace[trace.count - 1]
        XCTAssertGreaterThanOrEqual(last.startedAt + last.duration, 30, "stops at the first evaluation that ends at or after the budget")
        let beforeLast = trace[trace.count - 2]
        XCTAssertLessThan(beforeLast.startedAt + beforeLast.duration, 30)
    }

    func testSlowEvaluationsEndByHardCapAfterThree() {
        let clock = FakeClock()
        let outcome = run(makeWaiter(clock: clock), clock: clock, costs: [60], results: [false])
        guard case .timedOut(let reason, let trace) = outcome else { return XCTFail("expected timedOut, got \(outcome)") }
        XCTAssertEqual(reason, .hardCap)
        XCTAssertEqual(trace.count, 3, "cap of 150 s is reached after the third 60 s look, a fourth never starts")
        XCTAssertEqual(clock.evaluations, 3)
    }

    func testStoppedClockEndsAfterTwoHundredEvaluations() {
        let clock = FakeClock()
        let outcome = run(makeWaiter(clock: clock, advancing: false), clock: clock, costs: [0], results: [false], advancing: false)
        guard case .timedOut(let reason, let trace) = outcome else { return XCTFail("expected timedOut, got \(outcome)") }
        XCTAssertEqual(reason, .hardCap)
        XCTAssertEqual(trace.count, 200)
        XCTAssertEqual(clock.evaluations, 200)
    }

    func testMinimumEvaluationsZeroIsTreatedAsOne() {
        let clock = FakeClock()
        var policy = ReadinessPolicy()
        policy.minimumEvaluations = 0
        policy.budget = 5
        let outcome = run(makeWaiter(policy, clock: clock), clock: clock, costs: [10], results: [false])
        guard case .timedOut(let reason, let trace) = outcome else { return XCTFail("expected timedOut, got \(outcome)") }
        XCTAssertEqual(reason, .budgetAfterMinimum)
        XCTAssertEqual(trace.count, 1)
    }

    func testBackwardsClockIsClampedToZeroElapsed() {
        let clock = FakeClock()
        var calls = 0
        let waiter = ReadinessWaiter(
            policy: ReadinessPolicy(),
            now: { clock.now },
            sleep: { _ in }
        )
        let outcome = waiter.wait {
            calls += 1
            clock.now -= 50 // the clock jumps backwards on every look
            return calls >= 5
        }
        guard case .ready(let trace) = outcome else { return XCTFail("expected ready, got \(outcome)") }
        XCTAssertEqual(trace.count, 5)
        for entry in trace {
            XCTAssertGreaterThanOrEqual(entry.startedAt, 0)
            XCTAssertGreaterThanOrEqual(entry.duration, 0)
        }
    }

    func testSummaryContainsCountAndDurationsAndNoMockHint() {
        let trace = [
            ReadinessEvaluation(startedAt: 0, duration: 29.1, satisfied: false),
            ReadinessEvaluation(startedAt: 29.6, duration: 33.0, satisfied: false),
            ReadinessEvaluation(startedAt: 63.1, duration: 31.5, satisfied: false),
        ]
        let outcome = ReadinessOutcome.timedOut(reason: .hardCap, trace: trace)
        let text = outcome.summary(policy: ReadinessPolicy())
        XCTAssertTrue(text.contains("3 Auswertungen"), text)
        XCTAssertTrue(text.contains("29.1 s"), text)
        XCTAssertTrue(text.contains("33.0 s"), text)
        XCTAssertTrue(text.contains("31.5 s"), text)
        XCTAssertTrue(text.contains("150 s"), "the hard cap is named: \(text)")
        XCTAssertFalse(text.contains("Mock läuft"), text)
        XCTAssertFalse(outcome.summary.contains("Mock läuft"))
    }

    func testTraceLineForReadyAndTimedOut() {
        let ready = ReadinessOutcome.ready(trace: [
            ReadinessEvaluation(startedAt: 0, duration: 2.5, satisfied: true),
        ])
        XCTAssertEqual(
            ready.traceLine(label: "karte-filialkarte"),
            "READINESS karte-filialkarte ready evaluations=1 total=2.5s [start=0.0s dur=2.5s ok=1]"
        )
        let timedOut = ReadinessOutcome.timedOut(reason: .budgetAfterMinimum, trace: [
            ReadinessEvaluation(startedAt: 0, duration: 20.0, satisfied: false),
            ReadinessEvaluation(startedAt: 20.5, duration: 12.0, satisfied: false),
        ])
        XCTAssertEqual(
            timedOut.traceLine(label: "karte-filialkarte"),
            "READINESS karte-filialkarte timedOut evaluations=2 total=32.5s [start=0.0s dur=20.0s ok=0; start=20.5s dur=12.0s ok=0]"
        )
    }
}
