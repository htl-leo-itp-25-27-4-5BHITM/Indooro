## ADDED Requirements

### Requirement: UI test readiness waits cope with slow simulator runs
The shared UI test helper `UITestSupport.openStoreLayout` and the waits that follow it in `AccessibilityUITests.testMapSummaryAndTourPanelAtAccessibilityXXL` SHALL use a readiness waiter (`ReadinessWaiter`, Foundation only) that evaluates the awaited condition at least `minimumEvaluations` times (default 3) before it may report a timeout, stops no later than a hard cap, and returns a trace of every evaluation (start time, duration, result). A timeout SHALL be reported only when the minimum number of evaluations has run and the budget (default 30 s) is used up, or when the hard cap (default 150 s) is reached. The failure message of the helper SHALL state the number of evaluations, their durations and the result of one re-check after the diagnostics, and SHALL NOT name the mock as the probable cause, because the mock is probed separately by `UITestSupport.assertMockAvailable()` before each test.

#### Scenario: One slow evaluation does not end the wait
- **GIVEN** a waiter with the default policy and a condition whose first evaluation takes 29 s and returns false
- **WHEN** the condition returns true on the second evaluation
- **THEN** the waiter returns `ready` with a trace of two evaluations

#### Scenario: A condition that never holds ends by budget after the minimum
- **GIVEN** a waiter with the default policy and a condition that always returns false and takes 1 s per evaluation
- **WHEN** the waiter runs
- **THEN** it returns `timedOut` with reason `budgetAfterMinimum` after the first evaluation that ends at or after 30 s, and the trace has at least 3 evaluations

#### Scenario: Slow evaluations end by the hard cap
- **GIVEN** a waiter with the default policy and a condition that always returns false and takes 60 s per evaluation
- **WHEN** the waiter runs
- **THEN** it returns `timedOut` with reason `hardCap` after 3 evaluations (180 s elapsed at the third check, cap 150 s reached after the third), and never starts a fourth

#### Scenario: Waiter terminates when the clock does not advance
- **GIVEN** a waiter whose clock always returns the same value and a condition that always returns false
- **WHEN** the waiter runs
- **THEN** it returns `timedOut` with reason `hardCap` after at most 200 evaluations

#### Scenario: Failure text carries the trace
- **GIVEN** a `timedOut` outcome with three evaluations of 29.1 s, 33.0 s and 31.5 s
- **WHEN** the helper builds its failure message
- **THEN** the message contains `3 Auswertungen`, the three durations and the hard cap, and does not contain `Mock läuft`

#### Scenario: A late card is reported as late
- **GIVEN** the store card appears after the waiter timed out but before the diagnostics finished
- **WHEN** the helper re-checks the card once after capturing the diagnostics
- **THEN** the test still fails, and the message says that the card was present after the diagnostics

#### Scenario: Readiness trace is visible in CI
- **GIVEN** the `swift-tests` job of `.github/workflows/ios.yaml` on a pull request that does not change app code
- **WHEN** the UI tests open a store through `UITestSupport.openStoreLayout`
- **THEN** the job log contains one `READINESS karte-filialkarte` trace line per call, with the number and durations of the evaluations, whether the wait succeeded or timed out
