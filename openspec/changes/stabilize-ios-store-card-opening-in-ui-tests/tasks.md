## 0. Preconditions

- [ ] 0.1 Confirm the helper still has the single-wait shape: `grep -n "XCTNSPredicateExpectation(predicate: ready" swift/indooro-EinkaeuferFinal/MCindooroAppUITests/UITestSupport.swift` prints one line and `grep -n "erscheint nicht (Mock läuft?)" swift/indooro-EinkaeuferFinal/MCindooroAppUITests/UITestSupport.swift` prints one line. If both are gone, stop and re-read the log of the newest failure.
- [ ] 0.2 Check for conflicting edits: `git log --oneline -5 origin/eng/integration -- swift/indooro-EinkaeuferFinal/MCindooroAppUITests/UITestSupport.swift` and open PRs touching it (`gh api repos/htl-leo-itp-25-27-4-5bhitm/indooro/pulls --jq '.[]|.number'` then `.../pulls/<n>/files`). Rebase onto them; no other change writes the helper block.
- [ ] 0.3 Check that no `*.swift` file exists yet at `swift/indooro-EinkaeuferFinal/MCindooroAppUITests/ReadinessWaiter.swift` and no target `IndooroUITestReadiness` in `Packages/IndooroKit/Package.swift`.
- [ ] 0.4 Create branch `eng/stabilize-ios-store-card-opening-in-ui-tests` from `eng/integration`.

## 1. Tests first (Linux)

- [ ] 1.1 Add the SwiftPM test target `IndooroUITestReadinessTests` (`Packages/IndooroKit/Tests/IndooroUITestReadinessTests/ReadinessWaiterTests.swift`) with a fake clock (a `final class` holding `var now: TimeInterval`; `sleep` advances it by the requested pause, each `evaluate` call advances it by a configured duration). One test per spec scenario: `testSlowFirstEvaluationDoesNotEndTheWait`, `testNeverTrueEndsByBudgetAfterMinimumEvaluations`, `testSlowEvaluationsEndByHardCapAfterThree`, `testStoppedClockEndsAfterTwoHundredEvaluations`, `testSummaryContainsCountAndDurationsAndNoMockHint`, plus `testReturnsReadyAtOnceWhenFirstEvaluationIsTrue`, `testMinimumEvaluationsZeroIsTreatedAsOne`, `testBackwardsClockIsClampedToZeroElapsed`.
- [ ] 1.2 Add the target in `Packages/IndooroKit/Package.swift` under `portableTargets`: `.target(name: "IndooroUITestReadiness", path: "Sources/IndooroUITestReadiness")` and `.testTarget(name: "IndooroUITestReadinessTests", dependencies: ["IndooroUITestReadiness"])`; create the symlink `Packages/IndooroKit/Sources/IndooroUITestReadiness/ReadinessWaiter.swift -> ../../../../MCindooroAppUITests/ReadinessWaiter.swift` (`ln -s` with the relative path; verify with `ls -l` and that `git ls-files -s` shows mode 120000).
- [ ] 1.3 Create the empty-bodied `ReadinessWaiter.swift` (types and signatures from design D1, `wait` returning `.timedOut(reason: .hardCap, trace: [])`) so the tests compile and fail for the right reason. Run on Linux: `docker run --rm -v "$PWD":/src -w /src/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test --filter IndooroUITestReadinessTests`. Record the red result (assertion failures, not compile errors) in the PR description.

## 2. Waiter implementation (Linux)

- [ ] 2.1 Implement `ReadinessPolicy`, `ReadinessEvaluation`, `ReadinessOutcome` (with `summary`), `ReadinessWaiter.wait(for:)` in `swift/indooro-EinkaeuferFinal/MCindooroAppUITests/ReadinessWaiter.swift` as in design D1: rule order hard cap, then budget after minimum, then pause; 200-evaluation guard; `minimumEvaluations` below 1 treated as 1; elapsed clamped at 0. Foundation only, no `import XCTest`, no `import os`.
- [ ] 2.2 Run the Linux command of 1.3 until green, then the full portable set once: `docker run --rm -v "$PWD":/src -w /src/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test`. Both must pass; record the counts in the PR.

## 3. Diagnostics in the helper and the workflow

- [ ] 3.1 (Lokal: macOS/Xcode) In `UITestSupport.swift` add `attachDiagnostics(named:in:)` (screenshot attachment `lifetime = .keepAlways`, `print` of `app.debugDescription`, moved out of `openStoreLayout`) and `traceLine(label:outcome:)` that prints `READINESS <label> ready|timedOut evaluations=N total=S.s [...]` (design, Data shapes). Compile check without a Mac: none; the file only compiles with XCTest, so this task is done by the macOS CI build of the PR.
- [ ] 3.2 In `.github/workflows/ios.yaml`, before the step "App unit and UI tests (MCindooroAppTests, MCindooroAppUITests)", add a step "Runner load before UI tests" that runs `uptime`, `sysctl -n hw.ncpu`, `xcrun simctl list devices booted` and sets `INDOORO_UITEST_TRACE=1` through `$GITHUB_ENV`. Linux check: `python3 -c "import yaml;yaml.safe_load(open('.github/workflows/ios.yaml'))"` and `grep -n "INDOORO_UITEST_TRACE" .github/workflows/ios.yaml`. The test command, the boot retry and `timeout-minutes` stay unchanged (`git diff` shows only the new step).
- [ ] 3.3 (Lokal: macOS/Xcode) Make the test process read `INDOORO_UITEST_TRACE` (`ProcessInfo.processInfo.environment`) so the trace is printed on success only when set. If xcodebuild does not pass the variable to the test runner, pass it as `TEST_RUNNER_INDOORO_UITEST_TRACE=1` (Xcode forwards `TEST_RUNNER_`-prefixed variables to the test host); decide from the first CI log and record which one worked.

## 4. Use the waiter

- [ ] 4.1 (Lokal: macOS/Xcode) In `UITestSupport.openStoreLayout` replace the `XCTNSPredicateExpectation` wait by `ReadinessWaiter(policy: .init(), now: ProcessInfo.processInfo.systemUptime-based closure, sleep: Thread.sleep)`; the evaluation is `card.exists || (map.exists && header.exists)` with the card part timed separately from the map part (two trace fields). Signature of `openStoreLayout` unchanged.
- [ ] 4.2 (Lokal: macOS/Xcode) On timeout: `attachDiagnostics`, then one `card.exists` re-check, then `XCTFail("Filialkarte \(storeCode) nicht rechtzeitig sichtbar: \(outcome.summary); nach der Diagnose \(late ? "vorhanden" : "weiterhin nicht vorhanden").")`. The old text `Mock läuft?` must be gone: `grep -rn "Mock läuft" swift/indooro-EinkaeuferFinal/MCindooroAppUITests` prints nothing (Linux-checkable).
- [ ] 4.3 (Lokal: macOS/Xcode) In `AccessibilityUITests.testMapSummaryAndTourPanelAtAccessibilityXXL` use the waiter (`minimumEvaluations: 3, budget: 15`) for `Tour starten`, `Route ab Eingang` and `mapSummary`; on failure call `attachDiagnostics(named: "xxl-<step>", in: app)` before the assertion. No other test body changes.
- [ ] 4.4 Confirm `openStoreIfOverviewShown` and `tapStoreCardUntilMapShown` keep their behaviour; they are used by 4 other tests and by the nightly audit. If the trace of a later run shows they stall too, record it as a finding in the PR, do not widen this change.

## 5. Verification on Linux

- [ ] 5.1 `docker run --rm -v "$PWD":/src -w /src/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test` is green, including `IndooroUITestReadinessTests`.
- [ ] 5.2 Symlink guard: `test -L swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroUITestReadiness/ReadinessWaiter.swift && test -f swift/indooro-EinkaeuferFinal/MCindooroAppUITests/ReadinessWaiter.swift`; `grep -n "import" swift/indooro-EinkaeuferFinal/MCindooroAppUITests/ReadinessWaiter.swift` shows only `Foundation`.
- [ ] 5.3 `git diff --stat origin/eng/integration...HEAD`: only `ReadinessWaiter.swift`, `UITestSupport.swift`, `AccessibilityUITests.swift`, `Package.swift`, the symlink, the new test file and `.github/workflows/ios.yaml`; no file under `swift/indooro-EinkaeuferFinal/indooroApp/`, none under `scripts/dev/`.
- [ ] 5.4 `npx -y @fission-ai/openspec@1.3.1 validate stabilize-ios-store-card-opening-in-ui-tests --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.

## 6. Proof of the fix (macOS)

- [ ] 6.1 CI-provable: mark the PR ready once; the macOS job `swift-tests` compiles the new UI test code and runs the suite. Tick only with the run id of a green job and a log excerpt showing at least one `READINESS karte-filialkarte ready` line.
- [ ] 6.2 CI-provable: 5 consecutive green runs of `swift-tests` on this branch (re-run via `gh api -X POST repos/htl-leo-itp-25-27-4-5bhitm/indooro/actions/runs/<id>/rerun`), each log with the `READINESS` lines and the runner load step. Record run ids and, per run, the largest single evaluation duration. If any run is red in `openStoreLayout` or the XXL test, attach its trace to the PR and answer H1 to H3 of `design.md` with it (late card yes/no, card part versus map part); this is a finding, not a failure of the task.
- [ ] 6.3 (Lokal: macOS/Xcode) Alternative or addition to 6.2 on a Mac: `sh scripts/ios/run-ui-tests.sh` once with `UI_TEST_ONLY=MCindooroAppUITests/AccessibilityUITests`, and `UI_TEST_ONLY=MCindooroAppUITests/AnchorScanUITests`; paste the `READINESS` lines. Not to be ticked by the cloud session.
- [ ] 6.4 (Mensch: team) Answer the open questions of `design.md` (MapKit-free overview in `-uiTesting`, test retry, symlink target, number of runs, XXL list follow-up).
