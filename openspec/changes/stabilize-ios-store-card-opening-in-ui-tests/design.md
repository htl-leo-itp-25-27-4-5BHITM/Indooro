## Context

`openStoreLayout` opens the Karte tab and waits for either the store overview (card `storeCard-UITEST-001`) or an already active layout (`storeMap` plus the
header text). The wait is one `XCTNSPredicateExpectation` with a 30 s timeout (`UITestSupport.swift:126-132`). All other waits in the UI tests use
`UITestSupport.timeout = 15`. Data path: the app is launched with `-uiTesting` and `INDOORO_API_BASE_URL=http://127.0.0.1:18090/api`; `StoreMapPage.onAppear`
calls `beaconManager.refreshMobileStores()` when `mobileStores` is empty (`indooroApp/Views/Main/StoreMapPage.swift:104-107`), and the overview renders
`storeCard-<code>` (`StoreMapPage.swift:1386`) next to a MapKit `Map` (`StoreMapPage.swift:391`). The mock is `scripts/dev/mock_mobile_api.py`
(`ThreadingHTTPServer`, line 172) started by the workflow step "Start mobile API mock (ui-test-store)" with a 30 s curl readiness loop
(`.github/workflows/ios.yaml:114-128`); the test side probes it again in `UITestSupport.assertMockAvailable()` (3 tries, 10 s each).

## Evidence versus hypothesis

Evidence (read in the CI logs, quoted in the proposal):

- E1. Mock and data were available. The hierarchy dump at the failure lists `storeCard-UITEST-001` and `2 Filialen` (#479, #445).
- E2. The 30 s wait ran one evaluation. `Checking existence of "storeCard-UITEST-001" Button` appears once in the wait (#479: `t = 15.92 s` -> `25.01 s`), then the
  `storeMap` query (`t = 25.01 s` -> `45.14 s`), then the wait is over.
- E3. Single accessibility queries take 9 s (card, #479), 20 s (`storeMap`, #479), 29 s (card, #445) and 14-31 s (card inside `waitForNonExistence`, #387: a 15 s wait took 64 s,
  `t = 44.48 s` -> `108.58 s`) in the failing tests, against 1-3 s in passing ones. (In #387 the `storeMap` query itself took about 2 s.) `Find the Target Application` retries take
  30 s each.
- E4. All three failures are in tests in the middle of the suite (not the first test), in a suite that takes 706-955 s for 17 tests; the same helper passed in the other
  tests of the same runs and in the re-runs.
- E5. #445 shows a 60 s window in which the app did not report idle (`App event loop idle notification not received`).

Hypotheses (not proven by the logs; the diagnostics of this change are meant to prove or reject them):

- H1 (main). The runner is slow in bursts (CPU contention on the shared macOS VM, or the app main thread busy with MapKit rendering of the overview), each
  accessibility snapshot of the app tree costs 10-60 s during a burst, and the helper's wait is built so that one slow evaluation consumes the whole 30 s.
  Together with E2 this explains "card in the dump, helper failed": the card appeared after the first evaluation looked, and no second look came. Seen on cards,
  XXL and non-XXL tests alike, so text size is not the cause (the #479 failure is at default text size).
- H2 (rests on #479 only). The `descendants(matching: .any)` query for `storeMap` is what makes slow evaluations slow, because it is resolved against the whole overview hierarchy
  (a `Map` with 17 POI points and 2 annotations): 20.1 s against 9.1 s for the card in #479. #445 and #387 show slow card queries too (29 s, 14-31 s), so the map query is at most
  one of several slow parts; the trace (card part versus map part) decides.
- H3 (only #387). The tab switch to "Einkaufen" or the plan state was lost during a stall, so `Tour starten` was not in the hierarchy for 15 s. The button is in a
  `List` (`ShoppingFeatureViews.swift:1620`); at XXL a lazily built row can be outside the built range. The log gives no direct proof either way.
- H4. The first launch of a test on a cold simulator is slower (the first UI test of the run is also not the failing one, so a pure "cold simulator" cause is
  weak; E4 says the failing tests are in the middle of the run).

Rejected causes, with the evidence: mock not ready (E1, and the workflow readiness loop passed in attempt 2); wrong dataset (`assertMockAvailable` checks that the body
contains `"UITEST-001"` and passed); a fixed 30 s wait that is too short on its own (the same wait passes in about 3 s in healthy runs; making it 90 s would pass
these three runs but fails again once a single query takes 60 s, as in #387).

## Goals / Non-Goals

Goals:

- A slow evaluation must not count as "the card is absent": a readiness wait always gets a minimum number of evaluations.
- A failure states what happened (how many evaluations, how long each took, whether the late re-check saw the card) instead of "Mock läuft?".
- The helper and the XXL follow-up waits use the same waiter, so the next slow burst does not need a per-test patch.
- Logic that can be tested without Xcode is tested on Linux.

Non-goals:

- Making the macOS runner faster, changing the Xcode or simulator version, or splitting the UI test job (CI topology belongs to a `ci` lane change).
- Retrying whole tests by default (open question 2).
- Changing app behaviour or the mock.

## Decisions

### D1 Pure readiness waiter, injected clock

New file `MCindooroAppUITests/ReadinessWaiter.swift`, Foundation only, no XCTest import:

```swift
struct ReadinessPolicy: Equatable, Sendable {
    var minimumEvaluations = 3        // a slow wait still looks at least this often
    var budget: TimeInterval = 30     // time after which we may stop, once the minimum is reached
    var hardCap: TimeInterval = 150   // never wait longer, whatever the evaluations cost
    var pause: TimeInterval = 0.5     // between evaluations
}
struct ReadinessEvaluation: Equatable, Sendable { let startedAt: TimeInterval; let duration: TimeInterval; let satisfied: Bool }
enum ReadinessOutcome: Equatable, Sendable {
    case ready(trace: [ReadinessEvaluation])
    case timedOut(reason: TimeoutReason, trace: [ReadinessEvaluation])   // .budgetAfterMinimum or .hardCap
    var summary: String { ... }   // "3 Auswertungen in 91.4 s (29.1 s, 31.0 s, 31.3 s), Obergrenze 150 s"
}
struct ReadinessWaiter {
    init(policy: ReadinessPolicy, now: @escaping () -> TimeInterval, sleep: @escaping (TimeInterval) -> Void)
    func wait(for evaluate: () -> Bool) -> ReadinessOutcome
}
```

Rules, in this order after each evaluation that returned false: (1) elapsed >= `hardCap` -> `timedOut(.hardCap)`; (2) elapsed >= `budget` and evaluations >= `minimumEvaluations`
-> `timedOut(.budgetAfterMinimum)`; (3) `sleep(pause)` and evaluate again. A `true` evaluation returns `ready` at once. The clock is injected so the tests use a fake clock whose
evaluations advance it by chosen amounts. Worst case in the real run: 3 x 60 s evaluations hit the hard cap after 150 s, which is still inside the job timeout
(45 min, `ios.yaml:57`; the whole UI suite takes 12-16 min).

Alternative rejected: only raise the timeout to 90 s. It does not guarantee a second look (E2) and hides the slow burst instead of recording it.
Why a waiter type and not a simple loop of `card.waitForExistence(timeout: 10)` calls: a loop of fresh `waitForExistence` calls would also fix the single look (each call is a new
evaluation) and is the smaller change for the card alone. It is not enough here for three reasons: (a) the stall also hit a non-existence wait (`waitForNonExistence`, #387) and a
compound condition (`card || map && header`), which a per-element loop does not express; (b) there is no trace and no overall hard cap, so the next failure would again be a
guess (the point of the change is that a failing log says how many looks happened and how long each took); (c) the XXL test needs the same shape for three further waits, and the
termination rules (budget after minimum, hard cap, stuck clock) are logic that can be tested on Linux. If the team judges this too much machinery, the fallback is the simple loop in
`UITestSupport` with a printed per-iteration duration and no new target (open question 3).

Where it lives for Linux: SwiftPM cannot compile files of the Xcode UI test folder, and the UI test target has no package dependency (the project uses
synchronized folders, `project.pbxproj` `PBXFileSystemSynchronizedRootGroup`). Decision: a new portable target `IndooroUITestReadiness` in `Packages/IndooroKit/Package.swift`
whose single source file is a symlink to `MCindooroAppUITests/ReadinessWaiter.swift` (the repository already uses a symlink for `IndooroNetworking/openapi.yaml`). The Xcode
UI test target compiles the real file through its synchronized folder; Linux compiles the same file through the symlink. No `project.pbxproj` edit is needed, which keeps
the change checkable without Xcode. Alternative rejected: adding the package product as a dependency of the UI test target (a `project.pbxproj` edit that cannot be
checked on Linux). Open question 3 asks the team to confirm the symlink.

### D2 Same evaluation order, timed per part; all waits of the helper

The evaluation closure inside `openStoreLayout` keeps the current order (`card.exists`, query by `app.buttons.matching(identifier:)`; only when false, `map.exists && header.exists`; this is
what the code does today, `UITestSupport.swift:123-125`, so this is not the fix). What is new: it records the duration of each of the two parts separately in the trace, so H2 is answered by the next failing log
(card part versus map part). If the trace shows the map part dominates, a follow-up narrows `storeMap(in:)` to `app.otherElements["storeMap"]` (the element is a SwiftUI container
with `.accessibilityElement(children: .contain)`, `MapView.swift:250-255`); that narrowing is not done blindly here because it would change what the helper matches in the
nightly audit tests.

### D3 Late re-check and failure text

When the waiter times out, the helper first captures the diagnostics (screenshot and `app.debugDescription`, as today) and then evaluates `card.exists` once more. The failure
message becomes: `Filialkarte UITEST-001 nicht rechtzeitig sichtbar: <summary>; nach der Diagnose <vorhanden|weiterhin nicht vorhanden>.` ("Mock läuft?" is removed; the mock is
checked by `assertMockAvailable` before and its failure has its own message). A late "vorhanden" means a slow harness (H1); "weiterhin nicht vorhanden" with a fast trace means a
real defect. The test still fails in both cases: the change makes failures explainable and rarer, it does not turn a real failure green.

### D4 Waits after the tap, and XXL test follow-up waits

In `openStoreLayout` the two waits after the tap (`app.staticTexts[headerName].waitForExistence(timeout: timeout)` and `card.waitForNonExistence(timeout: timeout)`, `UITestSupport.swift:138-139`) use the
waiter with `minimumEvaluations: 3, budget: 15`, because #387 spent 64 s in the second one. `tapStoreCardUntilMapShown` keeps its retry loop.

`AccessibilityUITests.testMapSummaryAndTourPanelAtAccessibilityXXL` waits for `Tour starten`, `Route ab Eingang` and `mapSummary` with `waitForExistence(timeout: 15)`. These use the
waiter with a policy of `minimumEvaluations: 3, budget: 15`. On failure the test attaches a screenshot and the hierarchy, like the helper (new `UITestSupport.attachDiagnostics(named:in:)`).
H3 is then either confirmed (the button is in the dump later) or rejected. No change of the app layout is planned; if H3 is confirmed and the button sits below the built range of the
`List` at XXL, that is an app finding for a follow-up change, not part of this one.

### D5 Workflow diagnostics only

One step before "App unit and UI tests" in `ios.yaml` prints `xcrun simctl list devices booted`, `uptime` and `sysctl -n hw.ncpu` into the log, so the next failure comes with load figures.
The test command, the single boot retry and `timeout-minutes` stay as they are.

## Data shapes

Trace line printed by the helper on failure and, and on success (unconditionally, one line per readiness wait; the lines are few, and an environment variable would need the `TEST_RUNNER_` route to reach the simulator test runner, which the first CI run would have to prove):
`READINESS karte-filialkarte ready|timedOut evaluations=N total=S.s [start=S.s dur=S.s ok=0|1; ...]`. The label is a fixed string per call site; no store data, no user data.

## Error cases

- The clock stands still or goes backwards (`now()` not larger than the start): elapsed is clamped to 0. To guarantee termination the waiter also stops after 200 evaluations
  (`timedOut(.hardCap)`), whatever the clock says.
- `evaluate` itself blocks for minutes: nothing the waiter can do; XCTest's own per-test limits apply. The hard cap is checked after each evaluation.
- Waiter used with `minimumEvaluations: 0` or a negative budget: treated as 1 and 0.

## Risks

- A slower failure: a really missing card now takes up to 150 s instead of about 45 s before the test fails. Accepted; only broken runs pay it.
- The symlink target breaks if the file moves. The Linux test target fails then (loud), see tasks 5.2.
- N consecutive green runs do not prove the cause: the original flake rate is unknown (three failures in the runs of 2026-12-06 and 2026-12-07, each green on re-run). The proof
  statement therefore asks for the trace evidence, not only for green runs (task 6.2).

## Migration

None. Existing tests keep calling `UITestSupport.openStoreLayout(in:)` with the same signature.

## Open questions for the team

1. App side: should `-uiTesting` render a lightweight overview (no MapKit tiles and points of interest) so that snapshots of the Karte tab are cheap? It would remove H2 at the root, but it changes
   what UI tests see on the overview and is app code (`StoreMapPage.swift`); this change does not do it.
2. Should the `swift-tests` step retry a failed UI test once (`xcodebuild ... -retry-tests-on-failure -test-iterations 2`)? It would hide flakes, which conflicts with design decision 4 of
   `add-ios-app-test-target` quoted in the workflow comment ("echte Testfehler werden nicht wiederholt"); not done here.
3. Is the symlinked-source target `IndooroUITestReadiness` acceptable (or the simple per-element loop, see D1), or should the team prefer adding the package product to the UI test target (needs Xcode)?
4. How many consecutive green macOS runs count as proof? The original failure rate is not known (three failures in two days, each green on re-run), so no number proves the cause; task 6.2 records the runs it takes and the team sets the bar.
5. If after this change `Tour starten` still goes missing at XXL (H3), is a follow-up on the shopping list layout wanted?
