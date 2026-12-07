## Why

Audit 01 (`docs/engineering/audit/01-ios-positioning.md`) lists as defect D8: the solver uses every fresh beacon up to 11 m and has "no outlier gating beyond Huber". `fix-positioning-pipeline-defects` (EP-04) deliberately excludes it ("outlier gating in the solver" is in its Not-in-this-change list) and `add-grid-bayes-position-estimator` (EP-06) removes the problem only for its own strategy through an RSSI likelihood. The default strategy `trilateration` stays the baseline until benchmark and field gates pass (AD-2), so its robustness against bad single readings still matters. Verified in the code (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation`):

- **Single-beacon spikes reach the filter and the solver unchecked.** `BeaconMeasurementStore.recordRanging` and `recordRSSI` accept any value inside 0.35 to 11 m and hand it to the per-beacon filter. `BeaconPositionSolver.solve` only down-weights large residuals with a Huber weight (`huberWeight`, scale `solverResidualScaleMeters` 0.85, weight floor `max(0.05, ...)`); it never excludes a beacon. A 6 m error of the nearest beacon (the existing scenario `testIsolatedOutliersAddNoJumpsAndNoReroute`) is tolerated only because the later jump gate of the estimator holds the point; the solved point itself moves.
- **A stale reading is judged only by one cliff.** `hasFreshMeasurement` is `timestamp - lastSeenAt < staleMeasurementSeconds`. A negative age (a measurement stamped later than the tick) passes this test and stays "fresh" until the clock catches up. The live app stamps samples and ticks with the wall clock (`BeaconManager.swift` uses `Date().timeIntervalSince1970` for `recordBeaconSample` and `positioningPipeline.tick`), so a backward clock step (network time sync) keeps every beacon alive and weighted as perfectly fresh (`ageSeconds` negative gives `freshnessWeight` 1 after clamping) for as long as the step is large. A forward step expires all beacons at once.
- **Missing and inconsistent beacons are not separated.** With three usable beacons one bad value cannot be detected (three distances, two unknowns, one degree of redundancy; dropping one leaves an under-determined problem). With four or more it can, but nothing does it.
- **No property-based safety net.** The solver and the store are tested by examples (`LayoutAndGraphTests`, `BeaconMeasurementStoreTests`, replay scenarios). No test states invariants such as "result is finite and inside the bounds for any input", "order of measurements does not matter", "clean data is not altered by a robustness feature".

## What Changes

- **Spike gate before the per-beacon filter** (`BeaconMeasurementStore`): a new measurement that differs from the held filtered value of the same (beacon, source) by more than a time-dependent margin AND by more than a ratio is not fed to the filter; it is held as pending and accepted (filter re-seeded) only after `outlierConfirmations` consecutive mutually consistent values. While pending, the held measurement is not refreshed, so it ages out through the existing stale rule.
- **Inconsistent-beacon rejection in the solver** (`BeaconPositionSolver`): with at least four usable measurements, the beacon with the largest residual is dropped for this tick when its residual is above a limit and the reduced solution fits clearly better. At most one beacon per tick. With three usable measurements nothing is dropped.
- **Clock-step-safe staleness** (always on, no flag): a measurement whose age is below `-clockSkewToleranceSeconds` is stale; ages are clamped to zero where they feed weights.
- **Diagnostics**: `PositioningPipeline.lastTickDiagnostics` (gated measurements, dropped beacon, clock-expired beacons), replay metrics `gatedMeasurements`, `droppedBeaconTicks`, `clockExpiredMeasurements`.
- **Flag and A/B**: `BeaconPositioningConfig.outlierRejection` (default `false`, provisional) switches the spike gate and the solver rejection. The clock-step fix is not behind the flag (it changes nothing for a monotonic clock). The default is flipped by a separate one-line change after the benchmark (EP-09) shows no regression; this change does not decide it.
- **Property tests** with the seeded `SplitMix64` of `IndooroNavigationTestKit` (no new dependency): finiteness and bounds for arbitrary input, permutation invariance, clean data unchanged by the flag, spiked data never worse than without rejection, never fewer than three beacons used, clock-step handling.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `mobile-positioning-navigation`: ADDED requirements only (clock-step-safe measurement age; spike gate before filtering; inconsistent-beacon rejection with redundancy; rejection diagnostics; robustness invariants). No existing requirement text is modified, so this delta does not collide with the MODIFIED requirements of `fix-positioning-pipeline-defects`.

## Impact

- Swift (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit`): `Sources/IndooroNavigation/{BeaconMeasurementStore,BeaconPositionSolver,PositioningPipeline,StabilizedNavigationConfig,NavigationReplay}.swift`; tests in `Tests/IndooroNavigationTests` (new `OutlierGateTests`, `SolverRejectionTests`, `StaleClockTests`, `PositioningRobustnessPropertyTests`, extended `NavigationReplayTests`); `NavigationFixtures/BASELINE.md`. Optional local task: debug log line in `indooroApp/Managers/BeaconManager.swift`.
- Backend, OpenAPI, admin-ui, layout JSON, recording format: none. No migration, no new dependency, no secrets.
- Dependencies by id: **EP-04** `fix-positioning-pipeline-defects` (hard, merge order): same files `BeaconMeasurementStore.swift` (new time-constant filter, `filterKind`), `PositioningPipeline.swift` (`PositionDisplay`), `StabilizedNavigationConfig.swift`, `NavigationReplay.swift`; this change is written against the post-EP-04 text and must be rebased on it. EP-01 (merged, Linux test run). Soft: EP-05 (the `trilateration` strategy wraps the pipeline unchanged, so it inherits this change), EP-09 (benchmark baseline needed before the default flag flips).
- Not in this change: `gridBayes` robustness (EP-06, likelihood based); position age-out and "unknown" display (EP-04 D1); identity matching, measured power, time-constant filter (EP-04); jump gate and EMA of `PoseFusionService`; any quality indicator value exposed to the UI (EP-34 `add-positioning-quality-indicator` may consume `lastTickDiagnostics`); per-device RSSI offsets (EP-35); recalculating the beacon geometry; hardware facts. No claim of real-world accuracy: all fixtures are synthetic and labelled `simulated`; every number is provisional.
- Shared files that can conflict: all four Swift files above with EP-04, EP-05, EP-07, EP-33 to EP-36 (swift lane: one writing session at a time, merge after EP-04). `ReplayMetrics` gains fields (also EP-04: `unknownSeconds`, `maxLastKnownSeconds`); append, do not reorder.
- Cloud class 2: all logic and tests run on Linux (`swift test` in `Packages/IndooroKit`); the optional `BeaconManager` debug line and a device walk are tagged `(Lokal: macOS/Xcode)` and `(Gerät: iPhone + Beacons)`.
