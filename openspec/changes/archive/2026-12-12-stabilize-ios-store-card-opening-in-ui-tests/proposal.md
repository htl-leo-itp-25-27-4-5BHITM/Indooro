## Why

The macOS job `swift-tests` of `.github/workflows/ios.yaml` failed three times in 24 hours in the same helper, `UITestSupport.openStoreLayout`
(`swift/indooro-EinkaeuferFinal/MCindooroAppUITests/UITestSupport.swift:119-141`), and each time passed on re-run with no code change.
Every UI test that opens a store goes through this helper (8 call sites in 7 PR-CI test files: `AccessibilityUITests` 1, `AnchorScanUITests` 2,
`ArrivalSuggestionUITests` 1, `OfflineStartUITests` 1, `PositionUITests` 1, `StoreSwitchUITests` 1, `TourFlowUITests` 1; plus 7 in the nightly
`AccessibilityAuditUITests`), so a fix per test would miss the next one.
This change covers the queue ideas EP-121 (the helper) and EP-116 (`AccessibilityUITests.testMapSummaryAndTourPanelAtAccessibilityXXL`), because
the evidence below shows one shared cause for the failures of both.

Evidence (CI logs read with `gh api .../actions/jobs/<id>/logs`, 2026-12-07; every timestamp is from those logs):

| Failure | Job | Test | Message | Time in test |
|---|---|---|---|---|
| #479 | 146284278863 (run 47713180692, head 8b3b0225) | `AnchorScanUITests.testAnchorPayloadSetsPositionAndClosesScanner` | `UITestSupport.swift:137: error: ... Filialkarte UITEST-001 erscheint nicht (Mock läuft?)` | failed after 132.927 s |
| #445 | 146211068313 (run 47690319301 attempt 1, head 8520d701) | `AccessibilityUITests.testMapSummaryAndTourPanelAtAccessibilityXXL` | same message, same line 137 | failed after 196.054 s |
| #387 | 146113304283 (run 47659425868 attempt 1, head a437f0cc) | `AccessibilityUITests.testMapSummaryAndTourPanelAtAccessibilityXXL` | `AccessibilityUITests.swift:75: error: XCTAssertTrue failed - „Tour starten“ fehlt` | failed after 133.495 s |

What the logs show (evidence, not interpretation):

1. The mock was up in all three runs. The step "Start mobile API mock (ui-test-store)" printed `Mock antwortet nach 2 Versuch(en).` (#479), the
   in-simulator probe `assertMockAvailable()` in `setUpWithError` passed (the test reached `openStoreLayout`), and the 16 other UI tests of the same
   run used the same mock and passed. The hierarchy dump the helper prints at the failure (`DIAG karte-ohne-filialkarte`) **contains** the card:
   `Button ... identifier: 'storeCard-UITEST-001', label: 'UI-Testmarkt, Poststraße 10, 4060 Leonding, UITEST-001'` and `StaticText ... label: '2 Filialen'`
   (#479 at 23:27:15, #445 at 19:43:29). So the failure text "Mock läuft?" points to the wrong cause: the data had loaded; the helper did not see it in time.
2. The 30 s wait was evaluated **once**. The helper waits with `XCTNSPredicateExpectation` and a 30 s timeout on `card.exists || (map.exists && header.exists)`.
   In #479 the log shows (test time `t`): predicate check starts at `t = 15.92 s`; `Checking existence of "storeCard-UITEST-001" Button` takes until
   `t = 25.01 s` (9.1 s for one query); `Checking existence of "storeMap" Any` takes until `t = 45.14 s` (20.1 s for one query); then `retry 1`, `retry 2`,
   `Capturing element debug description`, and the wait is over at `t = 45.9 s`. No second evaluation of the card happened. In #445 the first evaluation starts at
   `t = 87.10 s`, the card query alone runs until `t = 116.26 s` (29.2 s), the 30 s are used up. In a healthy run the same card query returns in about 1-3 s
   (passing XXL test of the same #479 run: `t = 32.61 s` to `t = 35.19 s`, then the tap at `t = 37.80 s`).
3. The simulator and the XCUITest runner are slow in all runs, not only in the failing test. `Find the Target Application` retries take 30 s each
   (#479 `t = 45.39 s` -> `76.47 s` -> `107.77 s` -> `129.72 s`; #445 `t = 116.31 s` -> `147.35 s` -> `178.42 s`). The suite `MCindooroAppUITests.xctest`
   took 815.8 s (#479), 706.6 s (#387) and 955.2 s (#445) for 17 tests. #445 also printed `App event loop idle notification not received, will attempt to continue.`
   at `t = 85.92 s` after a 60 s `Wait for ... to idle` that started at `t = 25.84 s` (the app or simulator did not settle for a minute). In #387 the same stall shows
   in a later wait of the helper: `Checking existence of "storeMap" Any` returned in about 2 s (`t = 41.22 s` -> `43.23 s`), then
   `card.waitForNonExistence(timeout: 15)` (`UITestSupport.swift:139`, log line `Waiting 15.0s for "storeCard-UITEST-001" Button to not exist`) started at `t = 44.48 s`
   and its card checks ran at `t = 45.57 s`, `59.89 s`, `90.95 s` (`retry 1`) and `108.58 s`, i.e. a 15 s wait took 64 s because single card queries took 14-31 s.
4. In #479 the `storeMap` query is the expensive one (20.1 s against 9.1 s for the card). `UITestSupport.storeMap` is `app.descendants(matching: .any).matching(identifier: "storeMap").firstMatch`.
   On the overview the Karte tab shows a MapKit `Map` with 17 `VKPointFeature` points of interest plus 2 store annotations (dump in #479), so each such query
   resolves a large hierarchy. The helper evaluates it in every poll, even when the cheap card query is the only one that can succeed on the overview.

EP-116 (the XXL test) fits the same pattern for #445 (identical message and line) and for #387 in its signature (the `waitForNonExistence` of the card in `openStoreLayout`
ran 64 s for a 15 s timeout, with single card queries of 14-31 s), but #387 ended one step later, at the 15 s wait for `Tour starten` after `UITestSupport.openTab("Einkaufen")`
(`AccessibilityUITests.swift:75`). The log of #387 has 15 `Capturing element debug description` lines at 1 s spacing for that wait, i.e. the polls were fast
there and the button was not in the hierarchy. The log does not say why (hypothesis H3 below).

## What Changes

1. Diagnostics first: the helper records every readiness evaluation (start, duration, result) and prints them with the failure; the failure text drops the
   misleading "Mock läuft?" and states poll count, durations and whether the mock answered; on failure it re-checks the card once after the diagnostics
   (the dumps above show it can be there by then) and reports "late" instead of "absent". The `swift-tests` step additionally prints the simulator-side load
   (`xcrun simctl list devices booted`, `uptime`) before the UI tests so a slow runner can be told from a stuck app.
2. A pure Foundation readiness waiter (`ReadinessWaiter`, Linux-testable) replaces the single `XCTNSPredicateExpectation` wait: it guarantees a minimum number
   of evaluations, stops on a wall-clock budget measured between evaluations, has a hard cap, and returns the trace.
3. `openStoreLayout` uses the waiter for all of its waits: the readiness wait, and the two waits after the tap (`Kopfzeile` exists, card does not exist,
   `UITestSupport.swift:138-139`), because #387 stalled in the second one. The existing evaluation order stays (card query first, `storeMap` only when the card is absent);
   what changes is the number of looks, the budget and the trace.
4. The XXL test gets the same treatment for its follow-up waits (`Tour starten`, `Route ab Eingang`, `mapSummary`) and attaches screenshot and hierarchy when
   one of them fails, so the open case of #387 becomes diagnosable.
5. Proof is CI evidence on macOS: green runs of `swift-tests` with the helper's trace lines in the log (the number of runs is an open question), or a local run `(Lokal: macOS/Xcode)`.

## Capabilities

- `ios-client-architecture` (ADDED requirement "UI test readiness waits cope with slow simulator runs"). The existing requirement "Pilot flows are covered by UI
  tests in fixture mode" is not changed; this is why the delta is ADDED and not MODIFIED.

## Impact

- Files (all under `swift/indooro-EinkaeuferFinal/` unless stated): `MCindooroAppUITests/UITestSupport.swift` (shared by every UI test; conflicts with any change
  that edits it: EP-78 `add-ios-guidance-banner-ui` and EP-80 `add-ios-offer-stop-in-route` are merged with open human tasks and the open changes
  `extend-ios-ui-verification` and `add-ios-shopping-list-sync-client` list `MCindooroAppUITests` in their tasks; a rebase is cheap, the helper is one block),
  new `MCindooroAppUITests/ReadinessWaiter.swift`, `AccessibilityUITests.swift` (the XXL test only), new SwiftPM target `IndooroUITestReadiness` with a symlinked
  source and tests in `Packages/IndooroKit/Package.swift` and `Packages/IndooroKit/Tests/IndooroUITestReadinessTests/`, `.github/workflows/ios.yaml` (one
  diagnostic step, no change of the test command unless open question 2 is decided for it).
- No app code (`indooroApp/**`) changes in the planned scope; open question 1 names the one app-side option and does not decide it.
- API, migrations, dependencies: none. Cloud class 2: the waiter and its tests run on Linux, the proof of the fix needs macOS CI or `(Lokal: macOS/Xcode)`.
- Depends on: nothing. Soft: EP-78, EP-80.
- Not in this change: raising the global timeouts (`UITestSupport.timeout = 15`, the 30 s wait) as the only measure, retrying whole tests
  (`-retry-tests-on-failure`, open question 2), changing the mock (`scripts/dev/mock_mobile_api.py` is not the cause, see evidence 1), `AccessibilityAuditUITests`
  (nightly workflow), any Android work.
