## 0. Preconditions

- [ ] 0.1 Confirm `add-positioning-strategy-interface` (EP-05) is merged into `eng/integration`: `ls swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PositionEstimating.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/TrilaterationStrategy.swift` and `ls swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests | grep -i golden`. If missing, stop and report BLOCKER. Create branch `eng/add-positioning-quality-indicator` from `eng/integration`; the PR targets `eng/integration`.
- [ ] 0.2 Lane check: no other `swift`-lane change is in progress (`docs/engineering/backlog.yaml`). Check open PRs on `PositioningPipeline.swift`, `NavigationReplay.swift`, `PositionEstimating.swift`, `BeaconManager.swift`: `gh pr list --state open --json number,title,files --jq '.[] | select(.files[].path | test("PositioningPipeline|NavigationReplay|PositionEstimating|BeaconManager|StabilizedNavigationConfig")) | {number,title}'`. Merge the current `eng/integration` before starting.
- [ ] 0.3 Record baselines: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5` (Linux or `(Lokal: macOS/Xcode)`). Paste the counts into the PR description.
- [ ] 0.4 Re-read and correct design D1 to D6 against real code: `PositioningPipeline.solve` (three `PositioningTick(` return sites), `BeaconPositionSolver.solve` result fields, the EP-05 `PositionEstimate` as merged (field names, memberwise init), `ReplayTick` initialiser and its `Equatable`, `BeaconPositioningConfig.staleMeasurementSeconds` access level, and whether EP-04 already added `PositioningTick.display`. Record every deviation in the PR description.

## 1. Tests first: the pure model

- [ ] 1.1 Create `Packages/IndooroKit/Tests/IndooroNavigationTests/EstimateQualityTests.swift` with one test per scenario of the spec requirement "The quality score follows one pure, documented rule": five fresh beacons (about 0.94, `good`), three stale beacons (about 0.27, `poor`), held cap (0.5, `fair`), no position (0, `none`, components unchanged), renormalisation (1.0), boundaries 0.70 and 0.40, NaN and infinite residual treated as absent, negative age clamped, residual and spread both present (smaller score wins), monotonicity (more beacons never lowers the score; larger residual or age never raises it, checked on a grid of 6 x 6 x 6 values), determinism (evaluate twice, compare with `XCTAssertEqual`), `germanSummary` texts for all four grades and with nil components left out. Use `assertClose` from `IndooroNavigationTestKit` with tolerance 1e-5 for score values.
- [ ] 1.2 Run `swift test --filter EstimateQualityTests` and confirm the tests fail to compile (types missing). Commit the tests together with 2.1 only if the PR rules of the lane require green commits; otherwise commit separately as `test: estimate quality model`.

## 2. Model implementation

- [ ] 2.1 Create `Packages/IndooroKit/Sources/IndooroNavigation/EstimateQuality.swift`: `EstimateQualityGrade` (`Comparable` by order, `germanLabel`), `EstimateQualityComponents`, `EstimateQuality` (with `germanSummary`), `EstimateQualityConfig` (`public static let default`, every constant commented `// provisional`), `EstimateQualityModel.evaluate`. Foundation only; no `simd`. Follow design D1 and D2 exactly.
- [ ] 2.2 `Packages/IndooroKit/Sources/IndooroNavigation/StabilizedNavigationConfig.swift`: add `public var quality = EstimateQualityConfig()` next to `confidence` (design D6). No other change.
- [ ] 2.3 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter EstimateQualityTests` passes.

## 3. Tests first: pipeline fields, strategy and replay

- [ ] 3.1 Create `Tests/IndooroNavigationTests/PositioningTickQualityTests.swift`: build a `PositioningPipeline` over `TestLayouts.demoSupermarket(beaconSpacing: 8)` and `TestLayouts.demoGraph(layout:)` with ranging data from `SyntheticRecording` (see `NavigationReplayTests.swift` for the construction pattern). Cases: solved tick has `beaconCount` equal to `store.activeMeasurementCount(at:)`, finite non-nil `solverResidualMeters`, age within 0 and 2.0 s; two-beacon tick has nil residual and `beaconCount` 2; empty tick has nil age; the existing fields (`solvedPoint`, `confidence`, `wasHeld`, `projectedPoint`) of a fixed walk equal the values from a run of the unchanged pipeline recorded as literals in the test (record them from `eng/integration` before section 4 and paste with a comment naming the commit).
- [ ] 3.2 Create `Tests/IndooroNavigationTests/QualityReplayTests.swift`: replay of `NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl` (path as used by existing replay tests; verify with `grep -rn "synthetic-testraum" Packages/IndooroKit/Tests`) gives for every tick `quality.grade == .none` exactly when `projected == nil`; `quality.components.beaconCount == beaconsUsed`; `NavigationReplay.csv(ticks:)` header equals the current `csvHeader` string; two replays give equal quality sequences. Add the test-only-strategy case from the spec (requirement "Other strategies compute the quality from the same model") with a local stub strategy in the test file (EP-05's `NearestBeaconStrategy`, task 2.3, has no spread).
- [ ] 3.3 Confirm the golden-trace tests of EP-05 pass unchanged after section 4: `swift test --filter GoldenTraceTests` (on Linux within the tolerance policy of `swift/indooro-EinkaeuferFinal/TESTING.md`; bit-identical check is `(Lokal: macOS/Xcode)`). No golden file may be rewritten; `git status` shows no change under `NavigationFixtures/golden/`.

## 4. Pipeline, strategy, replay

- [ ] 4.1 `Packages/IndooroKit/Sources/IndooroNavigation/PositioningPipeline.swift`: add `public let beaconCount: Int`, `public let solverResidualMeters: Float?`, `public let meanMeasurementAgeSeconds: Float?` to `PositioningTick`; set them at all three return sites of `solve(measurements:timestamp:)` from `measurements` and `solved?.residualMeters` (design D3). Do not touch any computation of the existing fields.
- [ ] 4.2 EP-05 `PositionEstimating.swift`: add `public var quality: EstimateQuality` to `PositionEstimate` (init parameter with no default so every strategy must decide). `TrilaterationStrategy.swift`: build the quality via `EstimateQualityModel.evaluate(..., hasPosition: tick.projectedPoint != nil, config: context.config.quality)`; leave `spreadMeters` nil.
- [ ] 4.3 `NavigationReplay.swift`: add `quality` to `ReplayTick` (stored property and a new public `init` parameter after `beaconsUsed`, included in `Equatable`; fix every call site of the initialiser), fill from the estimate; do not change `csvHeader`, `csv(ticks:)` or `ReplayMetrics`.
- [ ] 4.4 Fix compile errors in other strategies and test strategies (EP-05's `NearestBeaconStrategy`, any EP-06 strategy merged by then) by passing real components, never a constant.
- [ ] 4.5 `swift test` for `Packages/IndooroKit` passes on Linux, then twice more in separate processes: `swift test --skip-build --filter IndooroNavigationTests` (hash seed differs per process, see `TESTING.md`).

## 5. App display (Lokal: macOS/Xcode)

- [ ] 5.1 (Lokal: macOS/Xcode) `indooroApp/Managers/BeaconManager.swift`: add `@Published private(set) var estimateQuality: EstimateQuality?`, assigned where the tick result is published (the place that handles the strategy estimate after EP-05; before EP-05 it is `tick(at:)` near line 615). Set to nil in `clearBeaconMeasurements`.
- [ ] 5.2 (Lokal: macOS/Xcode) `indooroApp/Views/Main/SettingsSheet.swift`: inside the existing `#if DEBUG` "Diagnose" section add a row "Ortungsqualität" showing `quality.grade.germanLabel` and the score, and a caption with `germanSummary`; add an accessibility label that reads grade and score as text, not colour.
- [ ] 5.3 (Lokal: macOS/Xcode) Build the app scheme in Debug and Release: `cd swift/indooro-EinkaeuferFinal && xcodebuild -scheme indooroApp -destination 'generic/platform=iOS Simulator' build` (use the scheme name from the project; verify with `xcodebuild -list`), then run the root package tests `swift test`. Confirm the Release build contains no `Ortungsqualität` string: `strings` on the built binary.
- [ ] 5.4 (Gerät: iPhone + Beacons) Optional: walk in the test room with the DEBUG build, cover one beacon, confirm the displayed beacon count drops and the grade does not rise. Attach a screenshot to the PR. Not claimed by the routine.

## 6. Documentation

- [ ] 6.1 `swift/indooro-EinkaeuferFinal/TESTING.md`: one short paragraph under the Linux section listing the new test files and stating that the quality weights are provisional and unvalidated.
- [ ] 6.2 In the PR description state: no behaviour change (golden files untouched), the boundary to EP-07, open questions OQ-1 to OQ-3 of `design.md`.

## 7. Final verification

- [ ] 7.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test` passes on Linux.
- [ ] 7.2 `git diff --stat origin/eng/integration -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests/NavigationFixtures` is empty (no golden or fixture changed).
- [ ] 7.3 `git diff origin/eng/integration -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/BeaconPositionSolver.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PoseFusionService.swift` is empty (estimator code untouched).
- [ ] 7.4 `npx -y @fission-ai/openspec@1.3.1 validate add-positioning-quality-indicator --strict` passes.
- [ ] 7.5 Update `docs/engineering/backlog.yaml` (`status: in-progress`, then `merged` in the merge PR) per the routine.
