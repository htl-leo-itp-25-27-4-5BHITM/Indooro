import Foundation

// Portable readiness waiter for the UI tests (stabilize-ios-store-card-opening-in-ui-tests).
//
// Foundation only: no XCTest, no os. The file is compiled by the Xcode UI test target through its
// synchronized folder and, on Linux, by the SwiftPM target `IndooroUITestReadiness` through a symlink in
// `Packages/IndooroKit/Sources/IndooroUITestReadiness/`. Do not move or rename it without fixing the symlink.

struct ReadinessPolicy: Equatable, Sendable {
    /// A slow wait still looks at least this often before it may report a timeout (values below 1 count as 1).
    var minimumEvaluations = 3
    /// Time after which the wait may stop, once the minimum number of evaluations has run (negative counts as 0).
    var budget: TimeInterval = 30
    /// Never wait longer than this, whatever one evaluation costs.
    var hardCap: TimeInterval = 150
    /// Pause between two evaluations.
    var pause: TimeInterval = 0.5
}

struct ReadinessEvaluation: Equatable, Sendable {
    /// Seconds since the wait started.
    let startedAt: TimeInterval
    let duration: TimeInterval
    let satisfied: Bool
}

enum ReadinessTimeoutReason: Equatable, Sendable {
    case budgetAfterMinimum
    case hardCap
}

enum ReadinessOutcome: Equatable, Sendable {
    case ready(trace: [ReadinessEvaluation])
    case timedOut(reason: ReadinessTimeoutReason, trace: [ReadinessEvaluation])

    var trace: [ReadinessEvaluation] {
        switch self {
        case .ready(let trace), .timedOut(_, let trace): return trace
        }
    }

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }

    /// Seconds from the start of the wait to the end of its last evaluation.
    var totalDuration: TimeInterval {
        guard let last = trace.last else { return 0 }
        return last.startedAt + last.duration
    }

    /// Failure text part, e.g. `3 Auswertungen in 91.4 s (29.1 s, 31.0 s, 31.3 s), Obergrenze 150 s`.
    /// It states what happened and does not guess a cause.
    func summary(policy: ReadinessPolicy) -> String {
        let durations = trace.map { Self.seconds($0.duration) + " s" }.joined(separator: ", ")
        let cap = String(format: "%.0f", policy.hardCap)
        return "\(trace.count) Auswertungen in \(Self.seconds(totalDuration)) s (\(durations)), Obergrenze \(cap) s"
    }

    /// Same text with the default policy.
    var summary: String { summary(policy: ReadinessPolicy()) }

    /// One CI log line: `READINESS <label> ready|timedOut evaluations=N total=S.s [start=S.s dur=S.s ok=0|1; ...]`.
    func traceLine(label: String) -> String {
        let state = isReady ? "ready" : "timedOut"
        let parts = trace.map {
            "start=\(Self.seconds($0.startedAt))s dur=\(Self.seconds($0.duration))s ok=\($0.satisfied ? 1 : 0)"
        }.joined(separator: "; ")
        return "READINESS \(label) \(state) evaluations=\(trace.count) total=\(Self.seconds(totalDuration))s [\(parts)]"
    }

    private static func seconds(_ value: TimeInterval) -> String {
        String(format: "%.1f", value)
    }
}

struct ReadinessWaiter {
    /// Safety net: whatever the clock says, the wait ends after this many evaluations.
    static let maximumEvaluations = 200

    let policy: ReadinessPolicy
    let now: () -> TimeInterval
    let sleep: (TimeInterval) -> Void

    init(policy: ReadinessPolicy = ReadinessPolicy(), now: @escaping () -> TimeInterval, sleep: @escaping (TimeInterval) -> Void) {
        self.policy = policy
        self.now = now
        self.sleep = sleep
    }

    /// Evaluates `evaluate` until it returns true. After every false result, in this order:
    /// hard cap reached (or 200 evaluations) -> `timedOut(.hardCap)`; budget used up and the minimum number of
    /// evaluations done -> `timedOut(.budgetAfterMinimum)`; otherwise pause and look again.
    func wait(for evaluate: () -> Bool) -> ReadinessOutcome {
        let minimum = max(1, policy.minimumEvaluations)
        let budget = max(0, policy.budget)
        let start = now()
        var trace: [ReadinessEvaluation] = []
        while true {
            let began = now()
            let satisfied = evaluate()
            let ended = now()
            trace.append(ReadinessEvaluation(
                startedAt: max(0, began - start),
                duration: max(0, ended - began),
                satisfied: satisfied
            ))
            if satisfied { return .ready(trace: trace) }
            let elapsed = max(0, ended - start)
            if elapsed >= policy.hardCap || trace.count >= Self.maximumEvaluations {
                return .timedOut(reason: .hardCap, trace: trace)
            }
            if elapsed >= budget && trace.count >= minimum {
                return .timedOut(reason: .budgetAfterMinimum, trace: trace)
            }
            sleep(policy.pause)
        }
    }
}
