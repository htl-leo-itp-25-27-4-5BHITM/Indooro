## Context

Verified against the worktree (base `eng/integration`). Paths are relative to `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/` unless they start with `openspec/` or `docs/`. `Nav` = `Sources/IndooroNavigation`, `Tests` = `Tests/IndooroNavigationTests`, `Kit` = `Sources/IndooroNavigationTestKit`.

### Current code facts

- `Sources/IndooroNavigation/BeaconMeasurementStore.swift`: `recordRanging(beaconName:accuracy:rssi:quality:timestamp:)` accepts a finite positive accuracy and negative RSSI, clamps to 0.35 to 11 m, filters, stores `BeaconSourceMeasurement{distanceMeters, quality, rssi, lastSeenAt}` under `BeaconSourceKey(beaconName, source)`. `recordRSSI(...)` does the same for the path-loss distance. Neither compares the new value with the held one. `hasFreshMeasurement` is `timestamp - measurement.lastSeenAt < config.staleMeasurementSeconds`; `expireStaleMeasurements` removes entries with `>= staleMeasurementSeconds` and resets their filter. `activeMeasurements(at:)` builds `BeaconAnchorMeasurement` with `ageSeconds = Float(timestamp - lastSeenAt)` (no clamp), sorted by beacon name.
- `Sources/IndooroNavigation/BeaconPositionSolver.swift` (internal `final class`, `solve(measurements:previousEstimate:) -> BeaconPositionEstimate?`): filters to finite distances in `[minDistanceMeters, maxDistanceMeters]` with quality above 0, returns nil below `minBeaconCountForSolution` (3), starts from a weighted centroid or `0.62 * previous + 0.38 * centroid`, runs at most 10 damped Gauss-Newton steps with `huberWeight` (delta `max(0.2, solverResidualScaleMeters)`), chooses the refined point when its residual is at most 0.05 m worse than the centroid residual, and returns `point, residualMeters, geometryScore, confidence, usedBeaconCount`. The private `residual(for:measurements:)` is the quality-weighted RMS. `LayoutAndGraphTests.swift` line 30 builds the solver directly (`@testable`).
- `Sources/IndooroNavigation/PositioningPipeline.swift`: `tick(beaconNames:samples:at:)` processes RSSI windows, expires stale measurements, calls `store.solveTick`, then `solve(measurements:timestamp:)`. `RSSISampleBuffer` and `PositioningTick` live in the same file. The live host (`indooroApp/Managers/BeaconManager.swift`, lines 600 and 615) and `PositioningEngine` (`Sources/IndooroPositioning`, injectable `PositioningClock`) both call it.
- `Sources/IndooroNavigation/StabilizedNavigationConfig.swift`: `BeaconPositioningConfig` has `staleMeasurementSeconds` 2.0, `minBeaconCountForSolution` 3, `solverResidualScaleMeters` 0.85 (all internal vars except `updateIntervalSeconds` and `warmupSeconds`). `PoseFusionConfig.maxPlausibleSpeed` is 2.5 m/s (internal).
- `Kit/SyntheticRecording.swift`: `walk(_:speed:outlierEvery:outlierMeters:)` adds `outlierMeters` to the distance of the beacon nearest to the truth in every n-th tick. `Kit/SeededRandom.swift`: `SplitMix64` with `nextUnit()` and `nextGaussian(sigma:)`. `Kit/TestLayouts.swift`: `demoSupermarket(beaconSpacing:)`.
- Existing scenarios: `Tests/NavigationReplayTests.swift` `testIsolatedOutliersAddNoJumpsAndNoReroute` (spike every 9th tick, 6 m), `testBeaconDropoutsKeepRouteAndStop`, `testLongBlackoutTogglesLowConfidenceWithoutReroute`.

### Relation to other changes

| Topic | Owner | Here |
| --- | --- | --- |
| Position age-out, "unknown" display, estimator reset on loss | EP-04 D1 | not touched; a tick below three usable beacons still returns no solution and EP-04's rules apply |
| Time-constant filter, `filterKind`, reference RSSI, identity matching | EP-04 D2 to D4 | the spike gate sits in front of whichever filter is configured |
| Jump gate and EMA of the displayed estimate | `stabilize-ios-navigation-pipeline` | unchanged; this change acts earlier (measurement and solver level) |
| Robustness of `gridBayes` | EP-06 (likelihood, probability floor) | not applied to it; strategy-specific |
| Strategy interface | EP-05 | `trilateration` wraps `PositioningPipeline`, so it inherits this change with no interface change |
| Quality indicator for the UI | EP-34 | may read `lastTickDiagnostics`; no UI here |
| Device RSSI offsets | EP-35 | none |

## Goals / Non-Goals

**Goals**
- Reject isolated bad readings of one beacon before they move the solved point, without delaying a real change of distance by more than `outlierConfirmations` readings.
- Reject one inconsistent beacon in the solver only when redundancy exists and the improvement is clear.
- Make staleness safe against clock steps.
- State the safety properties as seeded property tests, so later strategies and filters cannot silently break them.
- Zero change for clean data: with consistent measurements the flag does not alter any output (tested), and with the flag off nothing changes except the clock-step rule.

**Non-Goals**
- No new estimator, no change of the jump gate, EMA, projection, route logic or confidence formula.
- No new beacon-identity or radio-model rules; no per-device calibration.
- No UI and no user-visible string. No claim about field accuracy (AD-1: no metre target).
- No flip of the default; no re-baseline of the benchmark (default off keeps strategy and pipeline revision keys unchanged).

## Decisions

### D1 Spike gate in the store

Config (all `// provisional`, internal vars in `BeaconPositioningConfig`): `outlierRejection: Bool = false`, `outlierRatio: Double = 2.5`, `outlierMarginMeters: Double = 2.0`, `outlierMaxRadialSpeed: Double = 2.5` (metres per second, the distance to a beacon cannot change faster than the walker plus a margin; same value as `PoseFusionConfig.maxPlausibleSpeed`), `outlierConfirmations: Int = 2`.

State per `BeaconSourceKey`: `pending: (value: Double, lastAt: TimeInterval, count: Int)?`.

On a new valid, clamped value `d` at time `t` (both sources, before the filter):

1. No held measurement (never seen, expired, cleared) or `outlierRejection == false`: accept (as today), clear `pending`.
2. `dt = max(0, t - held.lastSeenAt)`. `isSpike(d, held)` is true when `abs(d - held) > outlierMarginMeters + outlierMaxRadialSpeed * dt` AND `max(d, held) / min(d, held) > outlierRatio`. Both conditions are needed: the absolute term protects fast legitimate changes after a gap, the ratio term protects near-field noise (0.35 m to 1 m).
3. Not a spike: accept, clear `pending`.
4. Spike: compare with `pending`. If `pending` exists and `isSpike(d, pending.value)` is false (using `dt` since `pending.lastAt`), `count += 1` and `pending.value = d`; otherwise `pending = (d, t, 1)`. When `count >= outlierConfirmations`: accept, call `filter.reset()` before filtering so the filter starts at `d`, clear `pending`. Otherwise do not store anything: the held measurement keeps its old `lastSeenAt` and ages out after `staleMeasurementSeconds`. The return value is the held distance (`recordRSSI`, which is non-optional) or nil (`recordRanging`, which is already optional); callers that ignore it are unchanged (both are `@discardableResult`).

Worked example (arithmetic, not a measurement): held 3.0 m, new 9.5 m after 0.35 s: `abs = 6.5 > 2.0 + 2.5 * 0.35 = 2.875` and `ratio = 3.17 > 2.5`: spike. The next value 3.1 m is not a spike against 3.0 m: accepted, `pending` cleared, one wrong reading never entered the filter. If instead 9.4 m follows 9.5 m, it is consistent with the pending value, count 2 reaches `outlierConfirmations`, the filter is re-seeded at 9.4 m: a real step costs one tick (RSSI path, 0.35 s) or one ranging callback (about 1 s at the documented rate, `docs/engineering/audit/01-ios-positioning.md` section 1) of delay. A walker moving 1.4 m/s past a beacon changes the distance by at most 1.4 m per second, below the margin 2.0 m: never gated.

Alternatives rejected:
- Median of the last three readings: adds one reading of latency to every value, including clean ones, and cannot flag the spike for diagnostics.
- Gate on RSSI (dB) instead of metres: the ranging path has no usable RSSI-to-distance relation (Apple's accuracy algorithm is not public), so a metre-domain gate is the only one valid for both sources.
- Hard reject without confirmation: a real step (turning a corner, a door) would be rejected until the held value expired.

### D2 Inconsistent-beacon rejection in the solver

Config: `minBeaconCountForRejection: Int = 4`, `solverRejectResidualMeters: Float = 3.0`, `solverRejectImprovementFactor: Float = 0.6` (all provisional, active only with `outlierRejection`).

After the normal solve over `usable` (count N, chosen point, `chosenResidual` = weighted RMS):

1. If `N < minBeaconCountForRejection`: no rejection (N = 3 has one degree of redundancy, not enough to tell which beacon is wrong).
2. Per-beacon absolute residual `r_i = abs(distance(point, anchor_i) - d_i)`. Let `k` be the index of the largest `r_i` (ties: lowest beacon name, `usable` arrives sorted by name from the store; the solver does not rely on it: it breaks ties by `beaconName`). If `r_k <= solverRejectResidualMeters`: done.
3. Re-solve with `usable` minus beacon `k` (N - 1 >= 3 measurements, same start rule). Accept the reduced solution only when `reducedResidual <= solverRejectImprovementFactor * chosenResidual`; otherwise keep the first solution. The reduced solution replaces point, residual, geometry score, confidence and `usedBeaconCount`.
4. At most one beacon per tick; no recursion.

`BeaconPositionEstimate` gets `droppedBeaconName: String?` (internal). Confidence needs no new term: it already contains the beacon count (`countScore`) and the residual, so dropping a beacon lowers the count term honestly.

Why a leave-one-out step and not a heavier robust loss: the Huber weight stays as is (covered by existing tests); the new step changes the result only in the clearly inconsistent case, so with clean data the output is bit-identical (property P4), which a re-tuned loss could not guarantee.

### D3 Clock-step-safe staleness (always on)

`clockSkewToleranceSeconds: TimeInterval = 0.25 // provisional`. In the store:

- `hasFreshMeasurement`: `let age = timestamp - lastSeenAt`; fresh iff `age >= -clockSkewToleranceSeconds && age < staleMeasurementSeconds`.
- `expireStaleMeasurements`: also expires entries with `age < -clockSkewToleranceSeconds` (filter reset), counted in diagnostics as `clockExpired`.
- `activeMeasurements`: `ageSeconds = Float(max(0, age))`.
- `processRSSIWindow` freshness score already clamps to 0...1 and needs no change.

Effect: with a monotonic clock the behaviour is identical (ages are non-negative; a sample stamped at most 0.25 s after the tick still counts and has age 0). After a backward step of more than 0.25 s all earlier measurements expire at once, the position is lost until new data arrives (EP-04 rules then apply) instead of freezing on stale distances for the length of the step. A forward step expires them as today. Why not switch the host to a monotonic clock: that is a host change in `BeaconManager` (local-only) and does not protect `NavigationReplay` or recordings with non-monotonic stamps; it stays a note for the team (open question 3).

### D4 Diagnostics

```swift
public struct PositioningDiagnostics: Equatable, Sendable {
    public var gatedMeasurements: [String]     // "<beacon>/<source>", sorted
    public var droppedBeacon: String?
    public var clockExpired: [String]          // beacon names, sorted
}
```

`BeaconMeasurementStore` collects gated and clock-expired names since the last `solveTick`; `PositioningPipeline` merges `droppedBeacon` from the solver and exposes `public private(set) var lastTickDiagnostics`. `PositioningTick` is not changed (EP-04 also edits its initialiser calls). `ReplayMetrics` gets `gatedMeasurements`, `droppedBeaconTicks`, `clockExpiredMeasurements`, appended to `==`; `ReplayTick` is unchanged (the CSV header stays pinned by `FieldExportTests`).

### D5 Property tests

No new dependency: loops over `SplitMix64` seeds (200 iterations, fixed seeds, failing seed printed in the assertion message). Properties, each a named test in `Tests/PositioningRobustnessPropertyTests.swift`:

- P1 finiteness: any list of measurements (including NaN, infinity, negative, zero, above 11 m, quality 0 or above 1, negative or huge age, duplicates, 0 to 12 beacons) gives nil or a point that is finite and inside the bounds, with confidence in 0...1 and `usedBeaconCount >= 3`; with the flag on and off.
- P2 permutation invariance: a shuffled input gives the same result (point within 1e-3 m, same dropped beacon).
- P3 monotone use: with the flag on, `usedBeaconCount >= 3` always; with three usable measurements `droppedBeaconName == nil`.
- P4 clean data unchanged: consistent distances (truth point, 4 to 8 beacons, noise sigma up to 0.3 m) give identical output with flag on and off, and no gated or dropped beacon.
- P5 spike never worse: on the same input plus one spike of +3 to +12 m on one of at least four beacons, the position error to the truth with the flag on is at most the error with the flag off (equality allowed), and at most the clean error plus a bound written to `BASELINE.md` after the first run (provisional, measured on synthetic data, labelled `simulated`).
- P6 gate legality: noise-free distances along a walk with speed up to 1.5 m/s never trigger the gate; a step change that persists for `outlierConfirmations` readings is accepted at exactly that reading.
- P7 clock: for any sequence of tick timestamps including backward steps larger than the tolerance, no measurement with age outside `[-tolerance, stale)` reaches `activeMeasurements`.
- P8 determinism: two runs on the same seed give equal outputs.

Existing scenarios stay unchanged and run with the default config; new scenarios run the same recordings with `outlierRejection = true` (see tasks group 4).

## Data shapes

No persisted data and no wire format change. Config: nine internal vars in `BeaconPositioningConfig` (list in D1 to D3).

## Error cases

- NaN or infinite distance or timestamp reaching the store: the existing validation (`accuracy.isFinite`, clamp) stays; the gate treats a non-finite `dt` as zero and the value as accepted only if finite (already guaranteed upstream); P1 covers the solver with non-finite input.
- Pending value when the beacon disappears: cleared on `expireStaleMeasurements`, `clearMeasurements`, `syncBeacons` removal.
- All beacons gated at once (a real, simultaneous change, e.g. recalibrated device): each needs `outlierConfirmations` consistent readings; during that time measurements age out and the tick returns no solution (EP-04 rules for display). Acceptable and measured in the replay scenario `allBeaconsStep`.

## Risks / Trade-offs

- The gate delays a genuine abrupt change by up to `outlierConfirmations` readings; on the ranging path that is about one extra second (provisional, unmeasured). Mitigation: flag default off, replay A/B, margin grows with elapsed time.
- Leave-one-out can drop the correct beacon in a bad geometry (nearly collinear beacons); mitigation: requires both an absolute residual above 3.0 m and a 40 percent residual reduction, and never goes below three beacons.
- Interaction with the EP-04 time-constant filter: the gate compares against the filtered held value, which lags a real change; the time-dependent margin and the ratio absorb this at walking speed. Measured in group 4 once EP-04 is merged.
- Defaults are unmeasured guesses on synthetic data; no real recording exists yet (AD-1, `TD-5`).

## Migration

Additive. With `outlierRejection = false` only the clock-step rule differs. Rollback: revert the commit of a group; the flag restores the previous behaviour without a revert. The default flip is a separate change after the EP-09 baseline contains both settings.

## Test strategy

- Linux cloud: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter 'OutlierGateTests|SolverRejectionTests|StaleClockTests|PositioningRobustnessPropertyTests|NavigationReplayTests|BeaconMeasurementStoreTests'`, then the full `swift test`.
- macOS/Xcode (Lokal): `xcodebuild build` and the root package `swift test` only if the optional `BeaconManager` line is added.
- Device (Gerät): a walk with one beacon shielded or moved; not required to merge.

## Open questions for the team

1. Default of `outlierRejection`: flip to `true` after the first EP-09 baseline shows no regression, or keep as an opt-in until a field recording exists?
2. Should a gated beacon be shown in a debug overlay (host change, local), or is the log line enough?
3. Should `BeaconManager` stamp samples with a monotonic clock instead of the wall clock (host change, local)? D3 makes the core safe either way.
4. Are `outlierConfirmations = 2` and `outlierRatio = 2.5` acceptable until real recordings exist, or should the team set them from the first walk?
