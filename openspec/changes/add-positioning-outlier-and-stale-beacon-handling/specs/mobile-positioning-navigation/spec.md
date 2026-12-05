## ADDED Requirements

### Requirement: Measurement age is validated against clock steps
The iOS positioning pipeline SHALL treat a per-beacon measurement as fresh only WHEN its age (`tick timestamp − last seen timestamp`) is at least `−clockSkewToleranceSeconds` (default 0.25 s) and below the stale measurement age. A measurement with an age below `−clockSkewToleranceSeconds` SHALL be expired together with its filter and SHALL NOT reach the solver. Ages passed to the solver SHALL be clamped to zero or more. This rule SHALL apply independent of the `outlierRejection` flag.

#### Scenario: Clock steps backward
- **GIVEN** four beacons were last seen at timestamp 1000.0 and the next tick carries timestamp 990.0
- **WHEN** the tick runs
- **THEN** all four measurements are expired, `activeMeasurements` is empty and no position is solved

#### Scenario: Sample stamped slightly after the tick
- **GIVEN** a measurement with last seen timestamp 100.1 and a tick at 100.0
- **WHEN** the tick runs
- **THEN** the measurement is fresh and its age passed to the solver is 0

#### Scenario: Monotonic clock behaves as before
- **GIVEN** a measurement last seen 1.9 s before the tick and another 2.0 s before the tick
- **WHEN** the tick runs
- **THEN** the first is fresh and the second is expired

### Requirement: Single-beacon spikes are gated before filtering
WHILE `outlierRejection` is enabled, the iOS positioning pipeline SHALL, for each (beacon, source) with a held measurement, classify a new distance as a spike WHEN it differs from the held distance by more than `outlierMarginMeters + outlierMaxRadialSpeed · dt` AND the larger of the two distances divided by the smaller exceeds `outlierRatio` (defaults 2.0 m, 2.5 m/s, 2.5; `dt` is the time since the held measurement was last seen). A spike SHALL NOT be passed to the per-beacon filter and SHALL NOT refresh the held measurement. WHEN `outlierConfirmations` (default 2) consecutive spikes are mutually consistent (none is a spike relative to the previous one), the store SHALL accept the latest value, reset the filter of that (beacon, source) and clear the pending state. A value that is not a spike SHALL clear the pending state. WHILE `outlierRejection` is disabled, the store SHALL accept every valid value as before.

#### Scenario: One isolated spike
- **GIVEN** a held distance of 3.0 m and `outlierRejection` enabled
- **WHEN** a value of 9.5 m arrives 0.35 s later and a value of 3.1 m arrives after that
- **THEN** 9.5 m never enters the filter, the held measurement is not refreshed by it, and 3.1 m is accepted

#### Scenario: Persistent step is accepted after confirmation
- **GIVEN** a held distance of 3.0 m and `outlierRejection` enabled
- **WHEN** values of 9.5 m and 9.4 m arrive in consecutive readings
- **THEN** the first is held as pending, the second is accepted, and the filter of that (beacon, source) is re-seeded at 9.4 m

#### Scenario: Walking speed is never gated
- **GIVEN** a held distance of 6.0 m and noise-free readings that change by at most 1.5 m per second
- **WHEN** readings arrive every 0.35 s or every 1.0 s for 20 s
- **THEN** no reading is classified as a spike

#### Scenario: First reading and expired measurement
- **GIVEN** no held measurement exists for a (beacon, source), or the held one is older than the stale age
- **WHEN** a value arrives
- **THEN** it is accepted without gating

#### Scenario: Pending spike ages out
- **GIVEN** a held measurement of 3.0 m last seen at 100.0 and one pending spike
- **WHEN** a tick runs at 102.0 with no further reading
- **THEN** the held measurement is expired and the beacon does not contribute

### Requirement: Solver rejects one inconsistent beacon only with redundancy
WHILE `outlierRejection` is enabled and at least `minBeaconCountForRejection` (default 4) usable measurements exist, the iOS position solver SHALL, after the regular solution, compute the absolute residual of each measurement at the chosen point, and WHEN the largest residual exceeds `solverRejectResidualMeters` (default 3.0 m) SHALL re-solve without that beacon and SHALL use the reduced solution only WHEN its weighted residual is at most `solverRejectImprovementFactor` (default 0.6) times the original weighted residual. The solver SHALL drop at most one beacon per solve, SHALL break equal residuals by the lowest beacon name, SHALL NOT drop a beacon WHEN fewer than four usable measurements exist, and SHALL report the dropped beacon name. The solution SHALL use at least three measurements.

#### Scenario: One beacon reads 8 m too far with five beacons
- **GIVEN** five consistent distances to a known point and one of them increased by 8 m
- **WHEN** the solver runs with `outlierRejection` enabled
- **THEN** that beacon is reported as dropped and the solved point is closer to the known point than the solution of the same input with `outlierRejection` disabled

#### Scenario: Three beacons are never reduced
- **GIVEN** exactly three usable measurements, one of them 8 m too far
- **WHEN** the solver runs with `outlierRejection` enabled
- **THEN** no beacon is dropped and `usedBeaconCount` is 3

#### Scenario: Clean data is unchanged
- **GIVEN** consistent distances with noise of at most 0.3 m to four or more beacons
- **WHEN** the solver runs with `outlierRejection` enabled and disabled
- **THEN** both results are identical and no beacon is dropped

#### Scenario: Reduced solution is not clearly better
- **GIVEN** four measurements whose largest residual is 3.5 m but whose reduced solution has more than 0.6 times the original weighted residual
- **WHEN** the solver runs
- **THEN** the original solution is kept and no beacon is reported as dropped

### Requirement: Rejections are visible in diagnostics and replay metrics
The iOS positioning pipeline SHALL expose, per tick, the sorted list of gated (beacon, source) pairs, the dropped beacon name if any and the sorted names of beacons expired by a clock step (`lastTickDiagnostics`). `NavigationReplay` SHALL report the totals as the deterministic metrics `gatedMeasurements`, `droppedBeaconTicks` and `clockExpiredMeasurements`, and SHALL include them in the equality of the replay metrics. Replaying the same recording twice SHALL give equal values. The `PositioningTick` fields and the field-export CSV columns SHALL NOT change.

#### Scenario: Spiked recording is replayed
- **GIVEN** the walking recording with a 6 m spike on the nearest beacon in every ninth tick and `outlierRejection` enabled
- **WHEN** it is replayed twice
- **THEN** `gatedMeasurements` is greater than 0 and equal in both runs

#### Scenario: Clean recording is replayed
- **GIVEN** a recording without spikes and `outlierRejection` enabled
- **WHEN** it is replayed
- **THEN** `gatedMeasurements`, `droppedBeaconTicks` and `clockExpiredMeasurements` are 0

### Requirement: Robustness features are protected by property tests
The iOS positioning tests SHALL include seeded property tests (fixed seeds, at least 200 cases each, the failing seed in the failure message) that assert for the store and the solver: finite output inside the layout bounds and confidence within 0 to 1 for arbitrary measurement lists including non-finite and out-of-range values; invariance to the order of the input; at least three beacons used whenever a solution exists; identical results with and without `outlierRejection` on consistent data; a spiked input never solved worse with the flag than without it; no gating for noise-free walking speeds up to 1.5 m/s; no measurement outside the allowed age range reaching the solver under backward and forward clock steps; equal results for equal seeds. The tests SHALL use only code of the repository (no new dependency) and SHALL run with `swift test` on Linux.

#### Scenario: Property test fails
- **GIVEN** a change to the solver breaks permutation invariance for one random case
- **WHEN** `swift test` runs
- **THEN** the failure message names the property and the seed so the case can be replayed
