## Why

`openspec/changes/stabilize-ios-store-card-opening-in-ui-tests/` (EP-121, PR #524, merged) added a late re-check to `UITestSupport.openStoreLayout`
(`swift/indooro-EinkaeuferFinal/MCindooroAppUITests/UITestSupport.swift`, the block after `guard outcome.isReady`): after the waiter timed out and the diagnostics were
captured, the helper looks at the card once more and the failure text says `nach der Diagnose vorhanden` or `weiterhin nicht vorhanden`. The scenario
"A late card is reported as late" of that change is `fehlt` in `docs/engineering/routine/SCENARIO-MATRIX.md` (EP-121 rows): the re-check runs only when a UI test fails,
and no test makes the card appear late on purpose. The reason a test cannot do it today: `swift/indooro-EinkaeuferFinal/indooroApp/UITestSupport.swift` knows only
`-uiTesting` (read in `BeaconManager.isUITesting`) and `-uiTestingDarkAppearance`; the card comes from `BeaconManager.refreshMobileStores()` the moment the mock answers
(grep `delay` in `indooroApp/`, 2026-12-07: no launch-argument hook).

Without this proof the re-check text could be wrong (for example always `weiterhin nicht vorhanden`) and nobody would see it until a real slow run, which is exactly the
case the text is meant to explain.

## What Changes

- A DEBUG-only launch argument `-uiTestingDelayStoreCard <seconds>` that is honoured only together with `-uiTesting`: `BeaconManager.refreshMobileStores()` publishes the
  loaded stores that many seconds late (so `storeCard-UITEST-001` appears late). Parsing is a pure function in `indooroApp/UITestSupport.swift` with the build flavour passed
  in, so "inert outside `-uiTesting` and in Release" is a unit test, not only a code comment.
- `UITestSupport.openStoreLayout` gets two optional parameters (`policy`, `lateGrace`, defaults keep today's behaviour) and the failure text moves into the portable
  `ReadinessWaiter.swift` as a pure function, so the text is tested on Linux.
- One UI test `StoreCardLateRecheckUITests` launches with a 20 s delay and a short policy and asserts, with `XCTExpectFailure`, that the failure text contains `vorhanden` and
  not `weiterhin nicht vorhanden`; a second test without the argument asserts that the card opens normally (the hook does not change the default path).
- CI evidence: job `swift-tests` of `.github/workflows/ios.yaml` (runs on non-draft pull requests) shows the test results and the `READINESS karte-filialkarte timedOut` line.

## Capabilities

- Modified capability: `ios-client-architecture` (ADDED requirement "A late store card is proven reported as late by a UI test hook"; the existing EP-121 requirement stays unchanged).

## Impact

- Files: `swift/indooro-EinkaeuferFinal/indooroApp/UITestSupport.swift` (parser), `indooroApp/Managers/BeaconManager.swift` (apply the delay in `refreshMobileStores`, DEBUG only),
  `MCindooroAppUITests/UITestSupport.swift` (`launchApp` parameter, `openStoreLayout` parameters), `MCindooroAppUITests/ReadinessWaiter.swift` (failure text function),
  new `MCindooroAppUITests/StoreCardLateRecheckUITests.swift`, `MCindooroAppTests/UITestLaunchArgumentTests.swift`,
  `Packages/IndooroKit/Tests/IndooroUITestReadinessTests/ReadinessWaiterTests.swift` (more tests). No `project.pbxproj` edit (synchronized folders), no workflow edit.
- Shared files that can conflict: `MCindooroAppUITests/UITestSupport.swift` (every UI test change, soft EP-78, EP-80), `BeaconManager.swift` (positioning lane changes); lane `swift`, one writing session.
  The positioning-spread stop of CLOUD-ROUTINE 3h does not apply (UI-test infrastructure, no positioning behaviour).
- Dependency: EP-121 (merged). No API, no migration, no new dependency.
- Cloud class 2 (Linux part: waiter failure text; the UI test, the unit tests and the Release compile run only on macOS CI). About 250-350 changed lines.
- Not in the change: a MapKit-free overview, test retries, delays for other data (layout, products), a settings screen or any user-visible control, Android.
