## Why

The app has exactly one position algorithm, hard-wired into three call sites: `BeaconManager` (app), `NavigationReplay` (tests and field export) and `Positioning/Compare` (offline comparison), all calling `PositioningPipeline` plus a `BeaconMeasurementStore` and an `RSSISampleBuffer` directly (audit `docs/engineering/audit/01-ios-positioning.md` sections 2, 8 and 9; AD-2). The program needs a second estimator (grid Bayes filter, EP-06) and a benchmark that runs several estimators over the same recordings (EP-09). Neither is possible without a seam:

- No interface: a new estimator would have to be wired into the three call sites separately, and nobody could prove that the old path stayed unchanged.
- The planned "engine vs. current" comparison cannot show a gain: `PositioningEngine` runs the same `PositioningPipeline` maths (audit 01 and 02; the committed sample `tools/beacon-lab/samples/synthetic-position-comparison.json` has equal numbers for both paths). The documents around it (`Positioning/README.md`, `POSITIONING_DECISION.md`, spec requirements "Offline comparison ..." and "Pre-registered decision rule ...") describe a decision that cannot be made.
- The comparison tool is macOS-only (`compare-positioning` in the root package, `CryptoKit` for the SHA-256, `Positioning/Engine` copy) and has a fixed two-method shape (`current`, `engine`). The benchmark harness needs a Linux-runnable replay with N strategies (AD-6, AD-7).
- The same decision (`POSITIONING_DECISION.md`) would otherwise stay a rule for a non-question when `gridBayes` arrives.

## What Changes

- New protocol `PositionEstimating` in `IndooroNavigation` with value types `BeaconObservation`, `MotionObservation`, `PositionEstimate` (point, raw point, confidence, optional spread, aisle id, aisle probability, beacons used, held flag, strategy id), `PositioningStrategyID`, `PositioningStrategyContext`, and `PositioningStrategyRegistry`.
- The current pipeline becomes the strategy `trilateration` (class `TrilaterationStrategy`, wraps `PositioningPipeline`, `BeaconMeasurementStore`, `RSSISampleBuffer`). No algorithm change.
- `NavigationReplay` and `BeaconManager` use the strategy through the interface. Golden traces recorded from the code before the refactor prove identical output (bit-identical on macOS, within the tolerance policy of EP-01 on Linux).
- Configuration `positioningStrategy`: `--strategy` / `--strategies` option, DEBUG environment variable `INDOORO_POSITIONING_STRATEGY`, Info.plist key `IndooroPositioningStrategy`, default `trilateration`.
- New portable library `IndooroReplay` and executable `indooro-replay` in `Packages/IndooroKit` (runs on Linux): replay of one recording through N strategies, output `indooro-position-comparison/2` (JSON), CSV, text summary, tick CSV per strategy. Truth track and metrics move from `Positioning/Compare` unchanged; the SHA-256 no longer needs CryptoKit.
- Removed: `Positioning/Compare/`, `Positioning/CLI/`, product `compare-positioning` and test target `IndooroPositioningCompareTests` of the root package, the engine-vs-current spec requirements. `scripts/field/compare_positioning.*`, `evaluate_field_day.py`, `stub_swift.py` and `positioning_verdict.py` use `indooro-replay` and accept schema `/2` (the shadow evaluation of the field day, which reads `shadow` lines and writes `/1`, is kept).
- `docs/pilot-readiness/hardware/POSITIONING_DECISION.md` and `Positioning/README.md` rewritten for baseline versus candidate strategy; thresholds unchanged.

## Capabilities

### New Capabilities

- `positioning-strategy`: interface, `trilateration` strategy and golden-trace guarantee, configuration, app wiring, headless replay `indooro-replay`, schema `indooro-position-comparison/2`, truth and figures, determinism, strategy decision rule.

### Modified Capabilities

- `mobile-positioning-navigation`: REMOVED "Offline comparison of the current pipeline and the positioning engine" and "Pre-registered decision rule for the positioning engine" (replaced by the new capability, with migration notes).

## Impact

- Swift (`swift/indooro-EinkaeuferFinal`): new `Packages/IndooroKit/Sources/IndooroNavigation/{PositionEstimating,BeaconObservation,TrilaterationStrategy,PositioningStrategyRegistry}.swift`, changed `NavigationReplay.swift`, new `Sources/IndooroReplay/*` and `Sources/IndooroReplayCLI/main.swift`, tests `Tests/IndooroNavigationTests/{PositionEstimatingTests,GoldenTraceTests,TrilaterationStrategyTests}.swift` and `Tests/IndooroReplayTests/*`, `NavigationFixtures/golden/*`, `Packages/IndooroKit/Package.swift`, root `Package.swift` (removes the CLI product and test target), `indooroApp/Managers/BeaconManager.swift`, `indooroApp/App/AppEnvironment.swift`, `indooroApp/Info.plist` (documented key only, no value), deleted `Positioning/Compare`, `Positioning/CLI`, `Tests/IndooroPositioningCompareTests`.
- Scripts and docs: `scripts/field/{compare_positioning.py,compare_positioning.sh,evaluate_field_day.py,positioning_verdict.py,stub_swift.py,README.md}` and tests, `docs/pilot-readiness/hardware/POSITIONING_DECISION.md`, `swift/indooro-EinkaeuferFinal/Positioning/README.md` (or deleted with the directory), `swift/indooro-EinkaeuferFinal/TESTING.md`, one new sample `tools/beacon-lab/samples/synthetic-position-comparison-2.json` (the `/1` sample stays for the Lab).
- Depends on: `port-navigation-core-to-linux` (EP-01) merged (Linux build, tolerance policy, deleted `Positioning/Engine`, `assertClose` helpers); EP-01 itself needs PR #226. Uses `extend-recording-format-provenance` (EP-03) for origin resolution if merged; otherwise a local file-name rule, replaced when EP-03 lands (task 0.3).
- Required by: EP-06 `add-grid-bayes-position-estimator`, EP-07 `use-aisle-confidence-in-navigation`, EP-09 `add-positioning-benchmark-harness` (consumes `indooro-replay` and `/2`), EP-10 (static-point mode), EP-11 (Lab reads `/2`).
- Shared files that can conflict: `Packages/IndooroKit/Package.swift` (EP-01, EP-03), `NavigationReplay.swift` (EP-01, EP-03, EP-04, EP-07), `BeaconManager.swift` (EP-04, EP-07, PR #226 if still open), `positioning_verdict.py` and `evaluate_field_day.py`. Order: #226, EP-01, EP-03, then this change; EP-04 can merge before or after (it touches `PositioningPipeline` internals, not the seam), but golden traces must then be re-recorded in EP-04 with an explicit "intended change" note.
- Cloud class 2: core, replay library, CLI, tests and Python run on Linux; the `BeaconManager` wiring, the macOS suites and a device walk are local (tagged in tasks).
- Out of scope: any estimator change, spread or aisle values for `trilateration` (EP-07), switching the default, removing `PositioningEngine` or the shadow mode (they stay for the field-day shadow evaluation), the Lab reader for `/2` (EP-11).
- Documented conflict (TEAM): `modernize-ios-client-architecture` goals include the shadow-engine comparison; this change retires the two-way comparison, not the shadow recording.
