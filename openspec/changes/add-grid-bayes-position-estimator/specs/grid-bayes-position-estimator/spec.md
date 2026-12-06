## ADDED Requirements

### Requirement: Grid Bayes estimator is a selectable strategy and not the default
The iOS navigation core SHALL provide a position estimation strategy with id `gridBayes` implemented in pure Swift (Foundation only) in the module `IndooroNavigation`, registered behind the strategy interface under the configuration value `positioningStrategy = gridBayes`. The default value of `positioningStrategy` SHALL remain `trilateration`. Selecting `gridBayes` SHALL be possible in DEBUG builds and in the headless replay command (`indooro-replay --strategy gridBayes`), and no Release default SHALL change as a result of this capability.

#### Scenario: Default is unchanged
- **GIVEN** a freshly constructed `StabilizedNavigationConfig`
- **WHEN** `positioningStrategy` is read
- **THEN** it equals `trilateration`

#### Scenario: Replay with the strategy
- **GIVEN** a recording and its layout
- **WHEN** `indooro-replay --strategy gridBayes` runs twice
- **THEN** it exits with code 0 and both runs write identical output files

### Requirement: State space is the walkable cells times a common offset hypothesis
The estimator SHALL hold a belief `joint[o][i]` over the walkable cells `i` of the spatial model (`spatial-store-model`, cell size 1 m, cell centre `(cx + 0.5, cy + 0.5)`) and a set of common RSSI offset hypotheses `o` (default −24 to +24 dB in 3 dB steps, ascending). Cells SHALL be ordered by ascending `cy`, then ascending `cx`; neighbours SHALL be ordered `+x, −x, +y, −y` and be −1 when blocked or outside the grid; beacons SHALL be ordered by name. Beacons whose point lies outside the grid and observations of unknown beacon names SHALL be ignored. The belief SHALL sum to 1 after every operation within 1e-12.

#### Scenario: Cell order is row-major
- **GIVEN** a 3 × 2 grid with the cell (1, 0) blocked
- **WHEN** the estimator is constructed
- **THEN** its cells are (0,0), (2,0), (0,1), (1,1), (2,1) in this order

#### Scenario: Unknown beacon is ignored
- **GIVEN** an observation for a beacon name that is not in the layout
- **WHEN** an update runs
- **THEN** the belief equals the belief of the same update without that observation

### Requirement: Expected RSSI uses log-distance and shelf attenuation from line-of-sight crossings
For every beacon `j` and cell `i` the estimator SHALL compute `mu[j][i] = ref_j − 10·n·log10(max(d, d0)) − shelfLoss(j, i) + beaconOffset_j`, where `d` is the distance in metres from the cell centre to the beacon point, `d0` is 0.3 m, and `shelfLoss = min(maxShelfLossDB, shelfLossDBPerElement · crossings)` (0 when `shelfLossDBPerElement` is 0). `crossings` SHALL be the number of distinct blocking elements (by element id of the spatial model) whose cells contain a sample point of the straight line from the cell centre to the beacon, sampled at `steps = max(2, trunc(dist / 0.2))` with `t = s / steps` for `s = 1 … steps − 1` and point `a + (b − a)·t`.

#### Scenario: Free line of sight
- **GIVEN** `ref = −65`, `n = 2.3`, no shelf between a beacon and a cell 10 m away
- **WHEN** `mu` is computed
- **THEN** it is −88.00 dB within 0.01 dB (−65 − 23·log10(10))

#### Scenario: One shelf between beacon and cell
- **GIVEN** the same parameters, a cell 6 m away, `shelfLossDBPerElement = 3`, and one element (id 7) covering the cells the line crosses
- **WHEN** `mu` is computed
- **THEN** `mu` is −85.90 dB within 0.01 dB (−65 − 23·log10(6) − 3) and `crossings` is 1

#### Scenario: Two shelves and the cap
- **GIVEN** a line crossing 9 distinct elements, `shelfLossDBPerElement = 3`, `maxShelfLossDB = 24`
- **WHEN** `shelfLoss` is computed
- **THEN** it is 24 dB

### Requirement: Prediction is a lazy random walk bounded by walking speed and walls
For `dt = max(t − tLast, 0)` the estimator SHALL, for every offset slice, apply `steps = max(1, ceil(v·dt / 0.7))` times the transition `new = b·(1 − 4a)` plus, for every direction, `a·b[i]` moved to the neighbour cell or kept in cell `i` when that neighbour is blocked or outside, with `v = 1.3` m/s and `a = min(0.2, (v·dt)² / (2·steps))`. The first update after initialisation or reset SHALL apply no prediction. After the prediction the offset slices SHALL be mixed with the diffusion `δ = 0.002` using reflecting edges. The prediction SHALL conserve probability mass and SHALL NOT move mass into blocked cells. A `MotionHint` input SHALL be accepted and SHALL have no effect on the result in this capability.

#### Scenario: One second of walking from a point mass
- **GIVEN** a free 10 × 3 grid, all mass in cell (5, 1), `v = 1.3`
- **WHEN** a prediction with `dt = 1.0` runs (`steps = 2`, `a = 0.2`)
- **THEN** the belief is 0.20 at (5,1), 0.08 at (4,1) and (6,1), 0.04 at (3,1) and (7,1), 0.12 at (5,0) and (5,2), 0.08 at (4,0), (6,0), (4,2), (6,2), and 0 elsewhere (each within 1e-12)

#### Scenario: No time, no movement
- **GIVEN** any belief
- **WHEN** a prediction with `dt = 0` runs
- **THEN** the belief is unchanged

#### Scenario: Shelves block movement
- **GIVEN** a wall of blocked cells between cell A and cell B and all mass in A
- **WHEN** predictions with `dt = 1.0` run 3 times
- **THEN** the mass in B is 0 and the mass in blocked cells is 0

#### Scenario: Motion hint has no effect
- **GIVEN** two estimators with identical state
- **WHEN** one predicts with a `MotionHint` of 3 steps and a heading and the other without
- **THEN** their beliefs are identical

### Requirement: Heard beacons score with a Gaussian likelihood and a common offset
For every offset hypothesis `o` and cell `i` the estimator SHALL add `−0.5·Σ_{j heard} (z_j − o − mu[j][i])² / σ²` to the log-likelihood, with default `σ = 7.0` dB. RSSI values that are not finite or lie outside −110 … −20 dB SHALL be dropped and counted; several values of one beacon in one epoch SHALL be averaged arithmetically in dB.

#### Scenario: Closer cell wins
- **GIVEN** one beacon, `ref = −65`, `n = 2.3`, a single offset hypothesis 0, cells at 1 m (`mu = −65`) and 10 m (`mu = −88`) from it, and an observation of −65 dB
- **WHEN** the update runs without prior or floor
- **THEN** the posterior ratio of the 1 m cell to the 10 m cell is 220.96 within 0.1 % (exp(23² / (2·49)))

#### Scenario: Common offset is identified
- **GIVEN** the 10 × 3 free grid, beacons B1 (0.5, 1.5) and B2 (9.5, 1.5), offsets −12 … 12 in steps of 3, `ref = −65`, `n = 2.3`, and observations equal to the model at (2.5, 1.5) plus 9 dB for both beacons
- **WHEN** one update runs from the uniform prior
- **THEN** the estimate cell is (2.5, 1.5) and the offset marginal mean is between 6 and 9 dB (7.38 dB in the prototype run)

#### Scenario: Invalid values
- **GIVEN** observations of 0, 127, NaN and −140 dB
- **WHEN** an update runs
- **THEN** none of them changes the belief and the counter of dropped observations is 4

### Requirement: Silent beacons score with a censored likelihood
For every offset hypothesis `o` and cell `i` the estimator SHALL add `missWeight · Σ_{s silent} logPhi((threshold − o − mu[s][i]) / missSigma)`, where silent beacons are all layout beacons without a valid observation in the epoch, `threshold = −95` dBm, `missSigma = 6` dB, `missWeight = 1.0`, and `logPhi` is the natural logarithm of the standard normal distribution function, evaluated for `x ≤ −20` with the five-term asymptotic series and otherwise with `erfc` (the three-term series at `x = −5` is accurate only to about 3e-4, which would violate the 1e-9 tolerance below). An epoch without any heard beacon SHALL apply only this term and the prediction.

#### Scenario: Silent beacon penalises nearby cells
- **GIVEN** one silent beacon, offset 0, a cell with `mu = −70` and a cell with `mu = −100`
- **WHEN** the log-likelihood of both cells is computed
- **THEN** the first is −11.0776 and the second −0.2261 (each within 1e-4), so the far cell is favoured by a factor of 5.2e4 (within 1 %)

#### Scenario: logPhi is stable in the tail
- **GIVEN** `x = −40`
- **WHEN** `logPhi(x)` is evaluated
- **THEN** the result is finite and equals the reference value of the vectors within 1e-9 relative

### Requirement: Posterior is normalised, floored and protected against degeneration
After each update the estimator SHALL subtract the global maximum log-likelihood before exponentiation, normalise, and apply the floor `joint = (1 − f)·joint + f / (O·N)` with `f = 1e-4`. IF the normaliser is not finite or not positive THEN the estimator SHALL reset the belief to uniform and increment a `degenerateResets` counter. The estimator SHALL use `Double` arithmetic and a fixed iteration order (offsets ascending, cells row-major, beacons by name) so that two runs on the same platform give bit-identical results.

#### Scenario: Floor keeps every cell alive
- **GIVEN** a belief concentrated in one cell and ten consecutive epochs of observations that contradict it
- **WHEN** the updates run
- **THEN** every `(o, i)` entry stays at or above `f / (O·N)` times 0.99 and the belief sums to 1 within 1e-12

#### Scenario: Degenerate evidence
- **GIVEN** a likelihood that underflows to zero for all entries
- **WHEN** the update runs
- **THEN** the belief is uniform, `degenerateResets` is 1, and no NaN is produced

#### Scenario: Determinism
- **GIVEN** one vector trace
- **WHEN** it is processed twice in one process
- **THEN** all outputs are bit-identical

### Requirement: Outputs describe point, spread, confidence and aisle posterior
After each update the estimator SHALL publish: the point estimate `point = xy[argmin_i(|xy[i] − mean|² − 4·b[i]/max(b))]` (first minimal index within the reachable set) where `b` is the belief marginal over offsets and `mean` its mean; the 2 × 2 covariance of `b`; `spreadRadiusMeters = sqrt(trace(Σ))`; `confidence` = the belief mass of cells within 3.0 m of the point; the aisle posterior `aisleMass[a]` as the belief mass per aisle label of the spatial model; `aisleId` = label of the point's cell, `aisleProbability = aisleMass[aisleId]` (0 when the label is 0 = open area); the three most probable aisles (descending, ties by lower id); the mass of label 0; and the posterior mean of the offset. No output SHALL be published before the first update with a valid observation after initialisation or reset.

#### Scenario: Two-beacon corridor
- **GIVEN** the 10 × 3 free grid, B1 (0.5, 1.5), B2 (9.5, 1.5), `ref = −65`, `n = 2.3`, offsets −12 … 12, no shelves, and observations −72 and −84 dB (the model at (2.5, 1.5), rounded)
- **WHEN** one update runs from the uniform prior
- **THEN** the point is (2.5, 1.5), `confidence` is 0.889 within 0.005, and the offset mean is 0.51 dB within 0.05 dB

#### Scenario: Bimodal belief reports a wide spread
- **GIVEN** a belief with mass 0.5 in each of two aisles 8 m apart
- **WHEN** the outputs are computed
- **THEN** `spreadRadiusMeters` is at least 4.0, `confidence` is at most 0.5 and the point is a walkable cell, not the mean between the aisles

#### Scenario: Aisle posterior sums to the belief
- **GIVEN** any belief on a layout with labelled aisles
- **WHEN** the outputs are computed
- **THEN** the sum of all `aisleMass` values including label 0 equals 1 within 1e-9

### Requirement: The point read-out respects walls and walking speed
Each distinct read-out SHALL be reachable from the previous distinct read-out along open graph edges within the configured walking speed times the time since that position was adopted. The first read-out after initialisation or a manual reset may use any walkable cell. The estimator SHALL permit a marked relocalisation to the unrestricted winning cell only after 5 seconds of successive fresh updates with more than 0.8 posterior mass outside the reachable set and the same unrestricted winning cell throughout (provisional). Silence or contradictory evidence SHALL reset the relocalisation timer.

#### Scenario: Posterior shifts across a shelf
- **GIVEN** a read-out in aisle 3 and a posterior that shifts to aisle 4 across a shelf outside the reachable set
- **WHEN** fewer than 5 seconds of fresh contradictory updates have elapsed
- **THEN** the point stays within the reachable set even if the global winner is in aisle 4

#### Scenario: Sustained relocation
- **GIVEN** successive fresh updates put more than 0.8 of the posterior outside the reachable set with the same unrestricted winning cell
- **WHEN** the evidence lasts 5 seconds
- **THEN** the estimator may move to that cell with a relocalisation marker and the benchmark still scores the discontinuity

### Requirement: Initialisation, reset and signal loss are defined
The belief SHALL start uniform over all `(o, i)`. `reset(to: point)` SHALL set `joint[o][i] ∝ exp(−|xy[i] − point|² / (2·1.5²))` uniform over `o`; `reset(to: nil)` SHALL set uniform. Both SHALL clear the last update time. WHILE no beacon is heard the estimator SHALL continue to predict and apply the censored term, so the spread grows and the confidence falls; it SHALL expose validity separately from coordinates. The estimator SHALL recover from a relocation of the user through the floor without a hard reset.

#### Scenario: Seeded position
- **GIVEN** a reset to the centre of cell A
- **WHEN** the outputs are read after the next update without observations
- **THEN** the point is within 1 m of A and `confidence` is above 0.5

#### Scenario: Five epochs of silence
- **GIVEN** a converged belief with confidence above 0.8
- **WHEN** five epochs without any heard beacon follow
- **THEN** `spreadRadiusMeters` is larger than before, `confidence` is smaller than before, and the estimate is still published (the prototype shows the same: with longer silence the censored term of the silent beacons moves the belief toward cells far from every beacon and the spread shrinks again, see the implementation note)

#### Scenario: Relocation
- **GIVEN** a converged belief and then clean model observations of a position 15 m away
- **WHEN** epochs are processed until the belief mass within 3 m of the new position exceeds 0.5
- **THEN** the number of epochs equals the number recorded in the `teleport` vector (generated by the prototype), or differs by 1 only when the prototype's mass at that epoch lies within 1e-6 of 0.5

### Requirement: Estimator parameters have documented defaults and a recorded origin
The estimator SHALL read algorithm constants from `GridBayesConfig` (offsets, diffusion, speed, σ, threshold, missSigma, missWeight, floor, seed σ, confidence radius, pull strength, epoch length, d0) and store physics from `StoreRadioProfile` (reference RSSI −65 dBm, exponent 2.3, shelf loss 3 dB per element, maximum 24 dB, optional per-beacon reference RSSI and per-beacon offsets, origin and version). The per-beacon reference SHALL be taken in this order: layout or registry `measuredPowerDbm`, latest valid measured-power byte, profile per-beacon `measuredPowerDbm`, profile default. Every default SHALL carry a code comment with its evidence class (LIT, EXT, ASM) and the word provisional where it is not measured by the team. WHILE the profile origin is the assumed defaults, every estimate and every report SHALL carry `parametersOrigin = assumedDefaults`.

#### Scenario: Reference order
- **GIVEN** a beacon with registry power −59, a received frame byte −62, profile per-beacon −60 and profile default −65
- **WHEN** the reference is selected
- **THEN** −59 is used; without the registry value −62; without the byte −60; without the profile value −65

#### Scenario: Origin is visible
- **GIVEN** no store profile exists
- **WHEN** an estimate is published
- **THEN** it carries `parametersOrigin = assumedDefaults`

### Requirement: Observations are grouped into epochs
The estimator SHALL buffer observations and run an update when at least `epochSeconds` (default 1.0) have elapsed since the previous update, including epochs without observations; the first update after initialisation or reset SHALL wait for the first epoch with at least one valid observation. Between updates the previous output SHALL be returned unchanged with its age.

#### Scenario: Ticks between epochs
- **GIVEN** observations arrive at 0.35 s ticks
- **WHEN** ticks at 0.35 s, 0.70 s and 1.05 s run after an update at 0.0 s
- **THEN** only the tick at 1.05 s runs a Bayes step and the first two return the previous output

### Requirement: Swift output matches the Python prototype on committed vectors
The repository SHALL contain vectors generated by `tools/sim-lab/experiments/make_gridbayes_vectors.py` from the Python class `OffsetGridBayesFilter` with explicit parameters, committed under `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests/Resources/gridbayes-vectors/`, each containing grid arrays (`blocked`, `blockedElementId`, `aisleLabel`), beacons, parameters, observations per step and the expected per-step marginal belief, offset marginal, mean, estimate index with margin, confidence, aisle mass and spread radius. The Swift estimator SHALL reproduce them with: belief marginal, offset marginal, aisle mass and confidence within 1e-9 absolute, mean and spread radius within 1e-6 m, the estimate cell equal WHEN the best-to-second-best score margin exceeds 1e-6 and otherwise one of the two best cells. A Python test SHALL regenerate the vectors and compare them with the committed files within 1e-12.

#### Scenario: Clean trace
- **GIVEN** the vector `corridor-clean`
- **WHEN** the Swift estimator processes its steps
- **THEN** every compared quantity is within the stated tolerance at every step

#### Scenario: Prototype drift is detected
- **GIVEN** a change to the Python prototype that alters the output
- **WHEN** the Python regeneration test runs
- **THEN** it fails until the vectors are regenerated and the Swift tests are re-run

#### Scenario: Vector set covers the failure cases
- **WHEN** the vector directory is listed
- **THEN** it contains traces for clean data, noisy data, five silent epochs, a 15 m teleport, a single beacon, no beacon heard, a wall between user and beacon, and a shelf-mounted beacon

### Requirement: Cost of the estimator is measured on a device before any budget is claimed
The repository SHALL contain a performance test that runs 1 000 updates of the demo layout with 40 beacons and 17 offsets and reports CPU time and memory, and the change SHALL document an Instruments measurement (update time per call, resident memory) on a named iPhone model before the estimator is proposed as a default. The provisional budget is a 95th-percentile update time of at most 50 ms and at most 15 MB additional memory; a measured value above the budget SHALL lead to the documented reduction options, not to a silent change of the budget. The estimator SHALL NOT run on the main thread.

#### Scenario: Information value on CI
- **GIVEN** the performance test on the macOS CI runner
- **WHEN** it runs
- **THEN** it prints the measured P95 update time and the memory delta and does not fail on the value

#### Scenario: Device measurement missing
- **GIVEN** no device measurement is attached to the change
- **WHEN** a proposal to make `gridBayes` the default is reviewed
- **THEN** the review rule rejects it as incomplete

### Requirement: Acceptance is relative to the baseline strategy on the benchmark
`gridBayes` SHALL be accepted as a candidate for the default only when, on the scoring suite of the positioning benchmark harness with the committed baseline of `trilateration`, (a) correct-aisle rate, jump rate, failure rate, time to first fix, P90 and P95 metre error are not worse than the baseline beyond the harness's regression tolerance, (b) the wrong-aisle rate is lower than the baseline's on the aggregate with non-overlapping 95 % bootstrap intervals and in every scenario class where the baseline's wrong-aisle rate is greater than 0, and (c) the mismatch scenarios (exponent, device offset ±8 dB, shelf loss 0 and double, one beacon with wrong measured power) are included. All reports SHALL be labelled simulated. Numeric tolerances SHALL be proposed after the first benchmark run and confirmed by the team; no absolute metre value SHALL be promised. This change needs to finish with a committed scoring report containing P50/P90 error, jump rate including outage crossings, aisle expected calibration error and spread-radius coverage with counts. The provisional calibration gate requires aisle expected calibration error at most 0.10 and spread coverage at least 0.68. Missing calibration SHALL fail the gate. Switching the default SHALL additionally require paired replay of real iPhone recordings.

#### Scenario: First run is recorded
- **GIVEN** the benchmark harness and both strategies
- **WHEN** the first scoring-suite run completes
- **THEN** the report with the gate table is committed, labelled simulated, and a proposal for tolerances is raised for confirmation

#### Scenario: No improvement
- **GIVEN** a run where the aggregate wrong-aisle intervals overlap
- **WHEN** the gate is evaluated
- **THEN** the result is „nicht erfuellt“ and the default stays `trilateration`
