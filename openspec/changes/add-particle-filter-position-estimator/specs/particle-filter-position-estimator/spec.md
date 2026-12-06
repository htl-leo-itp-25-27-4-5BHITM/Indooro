## ADDED Requirements

### Requirement: Particle filter is a selectable strategy and not the default
The iOS navigation core SHALL provide a position estimation strategy with id `particleFilter`, implemented in pure Swift (Foundation only) in the module `IndooroNavigation` and registered behind the strategy interface under the configuration value `positioningStrategy = particleFilter`. The default value of `positioningStrategy` SHALL remain `trilateration`. Selecting `particleFilter` SHALL be possible in DEBUG builds of the app and through `indooro-replay --strategy particleFilter`. Constructing the strategy SHALL fail with a descriptive error when the layout has no walkable cell, when no layout beacon lies inside the grid, or when `particleCount` is outside 100 to 5000.

#### Scenario: Default is unchanged
- **GIVEN** a freshly constructed `StabilizedNavigationConfig`
- **WHEN** `positioningStrategy` is read
- **THEN** it equals `trilateration`

#### Scenario: Replay with the strategy
- **GIVEN** a recording and its layout
- **WHEN** `indooro-replay --strategy particleFilter` runs twice
- **THEN** it exits with code 0 and both runs write identical output files

#### Scenario: Invalid particle count
- **GIVEN** a configuration with `particleCount = 50`
- **WHEN** the registry creates the strategy
- **THEN** creation fails with an error that names the valid range 100 to 5000

#### Scenario: No beacon inside the grid
- **GIVEN** a layout whose only beacon lies outside the grid
- **WHEN** the registry creates the strategy
- **THEN** creation fails with an error that says no beacon is usable

### Requirement: State is a set of weighted particles on walkable space with a common offset
The estimator SHALL hold `N = particleCount` particles, each with a continuous position `(x, y)` in metres of the layout frame (`spatial-store-model`: 1 unit = 1 m, origin top left, cell `(i, j)` covers `[i, i+1) x [j, j+1)`), a common RSSI offset hypothesis `o` in dB in the range -24 to +24, and a weight. Weights SHALL sum to 1. After initialisation or `reset()` every particle SHALL be drawn uniformly over the walkable cells (cell uniform, position uniform inside the cell, `o` uniform) with weight `1/N`. The estimator SHALL produce no estimate before the first epoch that contained a valid observation. Observations of beacons that are not in the layout SHALL be ignored.

#### Scenario: Initial particles are walkable
- **GIVEN** a layout with shelves and `N = 500`
- **WHEN** the estimator is constructed
- **THEN** every particle lies in a walkable cell and the weights sum to 1 within 1e-12

#### Scenario: No estimate before evidence
- **GIVEN** a newly constructed estimator
- **WHEN** `estimate(at:)` is called before any observation
- **THEN** the returned estimate has no point

#### Scenario: Unknown beacon is ignored
- **GIVEN** an observation for a beacon name that is not in the layout
- **WHEN** an update runs
- **THEN** the particle set equals the particle set of the same update without that observation

### Requirement: Particles never enter or cross a blocked cell
A particle move from `a` to `b` SHALL be accepted only if the straight segment from `a` to `b`, sampled at intervals of at most 0.25 m, meets no blocked cell and no point outside the grid. A rejected move SHALL be redrawn up to `moveRetries` times (default 4); if every redraw is rejected the particle SHALL keep its position and keep its weight. This rule SHALL hold for the motion step, for roughening and for particles placed by `calibrate(to:at:)`. After any sequence of operations every particle SHALL lie in a walkable cell.

#### Scenario: A shelf blocks a straight move
- **GIVEN** a 10 x 3 grid in which the cells (5, 0) and (5, 1) are blocked and (5, 2) is walkable, and a particle at (4.5, 0.5)
- **WHEN** a candidate move to (6.5, 0.5) is tested
- **THEN** the move is rejected, and the segment from (4.5, 0.5) to (6.5, 0.5) is reported as crossing a blocked cell

#### Scenario: A particle pressed against a shelf stays
- **GIVEN** the same grid and a particle at (4.5, 0.5) for which every one of the 4 redraws is rejected
- **WHEN** the motion step finishes
- **THEN** the particle is still at (4.5, 0.5), its weight is unchanged and the counter `stayedInPlace` is 1

#### Scenario: Property over many random steps
- **GIVEN** the demo supermarket layout, `N = 500` and a seeded generator
- **WHEN** 10 000 update epochs with random observations and `dt` between 0.1 s and 3 s run
- **THEN** after every epoch every particle lies in a walkable cell, and no particle path segment between two consecutive epochs crosses a blocked cell when sampled every 0.05 m

### Requirement: Motion is a bounded Gaussian random walk scaled by elapsed time
For `dt = max(t - tLast, 0)` the estimator SHALL move each particle by a Gaussian displacement with per-axis standard deviation `walkingSpeedMps * dt` (default 1.3 m/s) and SHALL redraw displacements whose length exceeds `maxSpeedMps * dt` (default 4.0 m/s). The offset `o` SHALL take a Gaussian step of standard deviation `offsetWalkSigmaDB` (default 0.3 dB) per update with `dt > 0`, reflecting at -24 and +24. The first update after initialisation or reset and any update with `dt = 0` SHALL not move particles. A negative or non-finite `dt` SHALL be treated as 0 and counted in the diagnostics. Step and heading observations (`MotionObservation`) SHALL be accepted and SHALL have no effect on the particle set in this change.

#### Scenario: No time, no movement
- **GIVEN** any particle set
- **WHEN** a prediction with `dt = 0` runs
- **THEN** positions and offsets are unchanged

#### Scenario: Spread grows with time
- **GIVEN** 2 000 particles at one point in the open middle of a 40 x 40 free grid and seeded draws
- **WHEN** a prediction with `dt = 1.0` runs
- **THEN** the per-axis sample standard deviation of x and of y is within 10 % of 1.3 m, and no particle moved further than 4.0 m

#### Scenario: Motion hint has no effect
- **GIVEN** two estimators with identical state and seed
- **WHEN** one receives a step observation of 3 steps and a heading and both then run the same update
- **THEN** their particle sets are bit-identical

#### Scenario: Offset reflects at the range limit
- **GIVEN** a particle with `o = 23.9` and a drawn offset step of +0.5
- **WHEN** the offset step is applied
- **THEN** the new offset is 23.6 (reflected at 24, within 1e-9) and lies within -24 to +24

### Requirement: Heard and silent beacons are scored with the same radio model as gridBayes
For every particle the estimator SHALL add to its log-weight `-0.5 * sum_{j heard} (z_j - o - mu_j)^2 / sigma^2` and `missWeight * sum_{s silent} logPhi((threshold - o - mu_s) / missSigma)`, where `mu = ref - 10 * n * log10(max(d, d0)) - shelfLoss + beaconOffset`, `d` is the distance in metres from the particle position to the beacon point, and `shelfLoss` is derived from the crossing count of the particle's cell exactly as `gridBayes` derives it for that cell. Parameters (`ref`, `n`, `d0`, `sigma`, `threshold`, `missSigma`, `missWeight`, per-beacon values), the valid RSSI range (-110 to -20 dB, others dropped and counted), the per-epoch arithmetic mean in dB and the definition of heard and silent beacons SHALL be those of the `grid-bayes-position-estimator` capability and SHALL be taken from the same code, not duplicated. After the update the weights SHALL be normalised; a weight sum that is not finite or not positive SHALL reset all weights to `1/N` and increment `degenerateResets`.

#### Scenario: Closer particle wins by the Gaussian ratio
- **GIVEN** one beacon, two particles with `o = 0` whose expected RSSI is -78 dB and -86 dB, `sigma = 7`, an observation of -80 dB, equal prior weights, no silent beacons
- **WHEN** the weight update runs
- **THEN** the weight ratio of the first to the second particle is 1.386 within 0.1 % (exp(0.5 * (36 - 4) / 49))

#### Scenario: Offset hypothesis is favoured when it explains a shift
- **GIVEN** observations that equal the model at a fixed point plus 9 dB for two beacons, and particles at that point with `o = 9` and `o = 0` and equal prior weights
- **WHEN** the weight update runs
- **THEN** the particle with `o = 9` has the larger weight

#### Scenario: Invalid RSSI values are dropped
- **GIVEN** observations of 0, 127, NaN and -140 dB
- **WHEN** an update runs
- **THEN** none of them changes the weights and `droppedObservations` is 4

#### Scenario: Silent beacon penalises a near particle
- **GIVEN** a beacon that is silent, a particle 1 m from it and a particle 30 m from it, `o = 0`, same other terms
- **WHEN** the weight update runs
- **THEN** the far particle has the larger weight

#### Scenario: Parameters are shared with gridBayes
- **GIVEN** a `StoreRadioProfile` with a changed path-loss exponent
- **WHEN** both strategies are built from it
- **THEN** both use the changed value, and the configuration of the particle filter contains no radio parameter

#### Scenario: Degenerate evidence
- **GIVEN** an observation whose likelihood underflows to 0 for every particle
- **WHEN** the update runs
- **THEN** all weights are `1/N`, `degenerateResets` is 1 and no value is NaN

### Requirement: Adaptive systematic resampling with roughening and injection keeps the filter alive
The estimator SHALL compute the effective sample size `ESS = 1 / sum(w_i^2)` after each weight update and SHALL resample when `ESS < essThreshold * N` (default 0.5). Resampling SHALL be systematic: with one uniform draw `u0` in `[0, 1/N)` and positions `u0 + k/N`, each particle SHALL be copied `floor(N * w_i)` or `ceil(N * w_i)` times, and all weights SHALL become `1/N`. Every copy except the first copy of each source particle SHALL be jittered by Gaussian noise (`roughenSigmaMeters` 0.2 m, `roughenOffsetSigmaDB` 0.3 dB) under the map constraint. Then `max(1, round(injectionFraction * N))` particles (default fraction 0.02) SHALL be replaced by particles drawn uniformly over the walkable cells with `o` uniform in -24 to +24. No resampling SHALL happen when `ESS >= essThreshold * N`.

#### Scenario: Effective sample size values
- **GIVEN** weights [0.5, 0.25, 0.25, 0] and weights [0.25, 0.25, 0.25, 0.25] and weights [1, 0, 0, 0]
- **WHEN** ESS is computed
- **THEN** it is 2.6667 (within 1e-4), 4 and 1

#### Scenario: Systematic resampling counts
- **GIVEN** `N = 4`, weights [0.5, 0.25, 0.25, 0] and systematic positions 0.025, 0.275, 0.525, 0.775 (`u0 = 0.025`, step 0.25)
- **WHEN** systematic resampling runs
- **THEN** the copy counts are [2, 1, 1, 0] and every weight is 0.25

#### Scenario: Copy counts follow the weights
- **GIVEN** 500 particles with seeded random weights
- **WHEN** systematic resampling runs
- **THEN** every particle has `floor(500 * w_i)` or `ceil(500 * w_i)` copies before roughening and injection

#### Scenario: High ESS does not resample
- **GIVEN** uniform weights and `essThreshold = 0.5`
- **WHEN** the weight update leaves ESS at 0.9 * N
- **THEN** the counter `resamples` is unchanged

#### Scenario: Recovery after a teleport
- **GIVEN** a converged filter, then consistent observations from a point 15 m away on the same layout
- **WHEN** epochs run until the confidence within 3 m of the estimate exceeds 0.5 again
- **THEN** this happens within 60 epochs (a loose sanity bound, not a product claim), and the observed epoch count is printed

### Requirement: Outputs are point, raw mean, spread, confidence and aisle posterior with the semantics of gridBayes
After each update epoch the estimator SHALL expose `rawPoint` as the weighted mean of the particle positions, `spreadMeters` as the square root of the trace of the weighted covariance, `point` as the particle position that minimises the weighted sum of distances to all particles (weighted medoid, first minimal index on ties), `confidence` as the total weight of particles within `confidenceRadius` (3.0 m, the value of `gridBayes`) of `point`, `aisleID` as the aisle label of the cell of `point` (none when the cell has no aisle), and `aisleProbability` as the total weight of particles whose cell has that aisle label (0 when there is no aisle). `point` SHALL always lie in a walkable cell. Between epochs the cached values SHALL be returned. `beaconsUsed` SHALL be the number of heard beacons of the last epoch. The strategy id of every estimate SHALL be `particleFilter`.

#### Scenario: Medoid differs from the mean for a bimodal cloud
- **GIVEN** three particles at (1.5, 1.5) weight 0.4, (2.5, 1.5) weight 0.4 and (8.5, 1.5) weight 0.2
- **WHEN** the outputs are computed
- **THEN** `rawPoint` is (3.3, 1.5), `point` is (2.5, 1.5), `spreadMeters` is 2.638 within 0.001 and `confidence` is 0.8

#### Scenario: Point is never inside a shelf
- **GIVEN** a two-aisle layout and a cloud with half of its weight in each aisle so that the mean lies in the shelf between them
- **WHEN** the outputs are computed
- **THEN** `rawPoint` lies in a blocked cell, `point` lies in a walkable cell, and `spreadMeters` exceeds the distance from `point` to the mean

#### Scenario: Aisle posterior sums
- **GIVEN** a cloud over three labelled aisles
- **WHEN** the aisle masses are computed
- **THEN** the masses of all labels including "no aisle" sum to 1 within 1e-9, and `aisleProbability` equals the mass of `aisleID`

#### Scenario: Single beacon widens instead of freezing
- **GIVEN** a converged filter and then epochs in which only one beacon is heard
- **WHEN** 10 such epochs run
- **THEN** every epoch still returns a point, and `spreadMeters` after the tenth epoch is larger than the spread of the converged state before these epochs

### Requirement: Updates run per epoch and silence is evidence
The estimator SHALL buffer observations and SHALL run an update when `t - lastUpdate >= epochSeconds - 1e-9`, with `epochSeconds` taken from the `gridBayes` configuration (default 1.0), also when the epoch contains no observation (the silent-beacon term applies and the motion step advances). The first update after initialisation or reset SHALL wait for the first epoch with at least one valid observation. `reset()` SHALL draw particles uniformly and restore the random generator to its seed. `calibrate(to:at:)` SHALL snap the point to the nearest walkable cell centre (ties to the lower cell index), draw all particles from a Gaussian of standard deviation `seedSigma` (1.5 m) around it under the map constraint, and return the snapped point. `reconfigure(_:)` SHALL rebuild the model for the new context and re-initialise particles without restarting the generator.

#### Scenario: Ticks between epochs
- **GIVEN** `estimate(at:)` called every 0.35 s and `epochSeconds = 1.0`
- **WHEN** 10 s of ticks run with observations every second
- **THEN** exactly 10 updates run, and between updates the returned point and confidence equal the last update's values

#### Scenario: Silent epochs widen the belief
- **GIVEN** a converged filter
- **WHEN** 10 epochs without observations run
- **THEN** `spreadMeters` is larger after the tenth epoch than before the first

#### Scenario: Calibration snaps and seeds
- **GIVEN** `calibrate(to:at:)` with a point inside a shelf
- **WHEN** it returns
- **THEN** the returned point is the centre of the nearest walkable cell, every particle is walkable and the weight within 1.5 m of the returned point is above 0.5

#### Scenario: Reset is reproducible
- **GIVEN** an estimator that has processed a trace, then `reset()` and the same trace again
- **WHEN** both runs finish
- **THEN** their output sequences are bit-identical on the same platform

### Requirement: Runs are deterministic for a given seed
The estimator SHALL use its own seeded random generator (SplitMix64 algorithm) with a fixed draw order: per update the motion draws in particle order with redraws inline, then the offset draws in particle order; when resampling `u0`, then roughening draws in output order, then injection draws (cell, x, y, offset). The same seed, layout, profile and observation sequence SHALL give bit-identical outputs on one platform and toolchain. The generator SHALL not use time, system randomness or a global state. Tests across platforms SHALL assert properties and tolerances, not equality of traces.

#### Scenario: Same seed, same output
- **GIVEN** a recording replayed twice with the same configuration
- **WHEN** both replays finish
- **THEN** every tick of both runs is bit-identical

#### Scenario: Different seeds differ
- **GIVEN** the same recording replayed with two different seeds
- **WHEN** both replays finish
- **THEN** at least one tick differs, and both runs satisfy the map-constraint property

#### Scenario: Seed study is printed
- **GIVEN** one recording and 10 seeds
- **WHEN** the seed study test runs
- **THEN** it prints, per metric, the minimum, median and maximum over the seeds, and asserts only that every run completes and satisfies the map-constraint property

### Requirement: Cost is bounded and measured
The estimator SHALL keep its per-update work proportional to `particleCount * (heard + silent beacons)` plus `particleCount^2` for the medoid, and SHALL not allocate per particle per update. The change SHALL include a performance test that prints P50 and P95 update times for `particleCount` 200, 500 and 2000 on a replay trace with 40 beacons, without asserting values. A device measurement SHALL be recorded before any budget is claimed.

#### Scenario: Performance test prints
- **GIVEN** the demo supermarket layout and 40 beacons
- **WHEN** `ParticleFilterPerformanceTests` runs
- **THEN** it prints P50 and P95 per update for each particle count and completes

#### Scenario: No claim without a measurement
- **GIVEN** the documentation of this change
- **WHEN** it states a performance budget
- **THEN** the budget is labelled provisional until the device measurement is recorded

### Requirement: The benchmark compares particleFilter with gridBayes and trilateration, labelled simulated
The strategy SHALL be registered in the benchmark corpus (`smoke` and `scoring` strategy lists) and in `benchmark/estimator-defaults.json` with its parameter sources, and the benchmark audit checks SHALL still pass. One scored run SHALL be committed as a report that states `origin simulated`, shows the four aisle shares together, error percentiles, jump rate, failure rate, time to first fix, recovery time, calibration with sample counts, paired differences to `gridBayes` and to `trilateration` with 95 % intervals, runtime per update, and the filter-seed study. The report SHALL NOT recommend switching the default strategy. Setting a CI gate for this strategy SHALL be a separate team decision.

#### Scenario: Audit passes with the new strategy
- **GIVEN** the benchmark corpus with `particleFilter` added
- **WHEN** `simlab benchmark audit --suite scoring` runs
- **THEN** it exits with code 0 and the check `no-shared-parameters` lists an entry for `particleFilter`

#### Scenario: Report is labelled and paired
- **GIVEN** the committed comparison report
- **WHEN** it is read
- **THEN** it starts with the SIMULATED banner and contains a paired-difference table `particleFilter - gridBayes` with 95 % intervals per scenario family

#### Scenario: Default stays
- **GIVEN** the repository after this change
- **WHEN** the default `positioningStrategy` is read
- **THEN** it is `trilateration`
