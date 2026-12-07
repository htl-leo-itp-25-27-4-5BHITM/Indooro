## 0. Preconditions

- [ ] 0.1 Confirm the EP-121 code is on `eng/integration`: `test -f swift/indooro-EinkaeuferFinal/MCindooroAppUITests/ReadinessWaiter.swift && grep -n "nach der Diagnose" swift/indooro-EinkaeuferFinal/MCindooroAppUITests/UITestSupport.swift` prints a line.
- [ ] 0.2 Confirm there is no hook yet: `grep -rn "uiTestingDelayStoreCard\|storeCardDelay" swift/indooro-EinkaeuferFinal` prints nothing.
- [ ] 0.3 Check conflicts: `git log --oneline -5 origin/eng/integration -- swift/indooro-EinkaeuferFinal/MCindooroAppUITests/UITestSupport.swift swift/indooro-EinkaeuferFinal/indooroApp/Managers/BeaconManager.swift` and open PRs touching them; rebase if needed.
- [ ] 0.4 Create branch `eng/prove-late-store-card-recheck-with-ui-test-delay-hook` from `eng/integration`.

## 1. Tests first (Linux)

- [ ] 1.1 In `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroUITestReadinessTests/ReadinessWaiterTests.swift` add `testStoreCardFailureMessageLate` (late `true`: contains `3 Auswertungen`, `nach der Diagnose vorhanden`, not `weiterhin`, not `Mock läuft`), `testStoreCardFailureMessageStillAbsent` (ends with `weiterhin nicht vorhanden.`), `testStoreCardFailureMessageNamesStoreCode`.
- [ ] 1.2 Add a stub `storeCardFailureMessage` to `MCindooroAppUITests/ReadinessWaiter.swift` returning an empty string, run `docker run --rm -v "$PWD":/src -w /src/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test --filter IndooroUITestReadinessTests`; the three new tests must fail for the right reason.
- [ ] 1.3 (CI: macOS, test names in the `swift-tests` log) Write `swift/indooro-EinkaeuferFinal/MCindooroAppTests/UITestLaunchArgumentTests.swift` with the cases of design D2.1 (argument without `-uiTesting`; with both; `isDebugBuild: false`; `0`, `-3`, `abc`, `nan`, `inf`, missing value; `600` clamps to 60; argument given twice).

## 2. Portable failure text (Linux)

- [ ] 2.1 Implement `ReadinessOutcome.storeCardFailureMessage(storeCode:policy:lateCardPresent:)` in `swift/indooro-EinkaeuferFinal/MCindooroAppUITests/ReadinessWaiter.swift` (Foundation only; text as in EP-121 design D3: `Filialkarte <code> nicht rechtzeitig sichtbar: <summary>; nach der Diagnose <vorhanden|weiterhin nicht vorhanden>.`).
- [ ] 2.2 Run the command of 1.2 until green, then the full set: `docker run --rm -v "$PWD":/src -w /src/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test`; record the counts in the PR.

## 3. App hook (DEBUG only)

- [ ] 3.1 (CI: macOS build) In `swift/indooro-EinkaeuferFinal/indooroApp/UITestSupport.swift` add `static func storeCardDelay(arguments:isDebugBuild:) -> TimeInterval?` (rules of design D1) and the DEBUG-only wrapper `storeCardDelay`.
- [ ] 3.2 (CI: macOS build) In `swift/indooro-EinkaeuferFinal/indooroApp/Managers/BeaconManager.swift` `refreshMobileStores()`: inside `#if DEBUG`, when the wrapper returns a value, assign `mobileStores` through `DispatchQueue.main.asyncAfter`; otherwise unchanged; `isLoadingMobileStores = false` stays immediate.
- [ ] 3.3 Source guard: `grep -rn "storeCardDelay" swift/indooro-EinkaeuferFinal/indooroApp` shows every use outside `UITestSupport.swift` between `#if DEBUG` and `#endif`; `grep -rln "uiTestingDelayStoreCard" swift/indooro-EinkaeuferFinal` lists only `indooroApp/UITestSupport.swift` and files under `MCindooroAppUITests/`.

## 4. UI test

- [ ] 4.1 (CI: macOS build) In `MCindooroAppUITests/UITestSupport.swift`: `launchApp(... delayStoreCard: TimeInterval? = nil)` appends `-uiTestingDelayStoreCard`, `String(Int(seconds))`; `openStoreLayout(in:storeCode:headerName:policy:lateGrace:)` with defaults `ReadinessPolicy()` and `0`; the re-check is `card.exists || (lateGrace > 0 && card.waitForExistence(timeout: lateGrace))`; the failure uses `storeCardFailureMessage`.
- [ ] 4.2 (CI: macOS build) Create `MCindooroAppUITests/StoreCardLateRecheckUITests.swift`: `testLateCardIsReportedAsLate` (delay 20, policy minimum 1, budget 2, hardCap 8, `lateGrace: 40`, `XCTExpectFailure` with an `issueMatcher` for `nach der Diagnose vorhanden` and no `weiterhin`) and `testDefaultLaunchOpensStoreOnFirstLook` (no argument; the card is there; no failure). Same `setUpWithError` as `StoreSwitchUITests` (`assertMockAvailable`).

## 5. Verification

- [ ] 5.1 Linux: the full `swift test` command of 2.2 is green; `npx -y @fission-ai/openspec@1.3.1 validate prove-late-store-card-recheck-with-ui-test-delay-hook --strict` and `... validate --all --strict` pass.
- [ ] 5.2 `git diff --stat origin/eng/integration...HEAD` shows only the files of the proposal "Impact"; no change to `.github/workflows/`, `project.pbxproj` or `scripts/dev/mock_mobile_api.py`.
- [ ] 5.3 CI-provable (job `swift-tests` of `.github/workflows/ios.yaml`, macOS, runs on non-draft pull requests): mark the PR ready once. Tick only with the run and job id of a green job and these log excerpts: the step "Release build for iOS devices" succeeded; `UITestLaunchArgumentTests` cases passed; `StoreCardLateRecheckUITests` both tests passed; a `READINESS karte-filialkarte timedOut evaluations=` line from the late test and a `READINESS karte-filialkarte ready evaluations=1` line from the control test.
- [ ] 5.4 CI-provable: one more green run of `swift-tests` (re-run via `gh api -X POST repos/htl-leo-itp-25-27-4-5bhitm/indooro/actions/runs/<id>/rerun`) to show the 20 s delay test is not flaky; record the two run ids. How many runs count is the team's call (open question below).
- [ ] 5.5 (Lokal: macOS/Xcode) Optional on a Mac: `sh scripts/ios/run-ui-tests.sh` with `UI_TEST_ONLY=MCindooroAppUITests/StoreCardLateRecheckUITests`; paste the `READINESS` lines. Not ticked by the cloud session.
- [ ] 5.6 (Mensch: team) Answer the open questions of `design.md` (hook location, nightly versus PR suite).
