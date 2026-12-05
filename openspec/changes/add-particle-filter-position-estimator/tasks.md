## 0. Preconditions

- [ ] 0.1 Check merged dependencies: `git fetch origin && git log --oneline origin/eng/integration | grep -i "linux\|spatial\|strategy\|grid-bayes"`; `ls openspec/specs | grep -i "spatial\|strategy\|grid-bayes"`; `ls swift/indooro-EinkaeuferFinal/Positioning/Engine 2>&1` must say "No such file" (EP-01). Required: EP-01, EP-02, EP-05, EP-06. If one is missing, stop and report; do not copy its code.
- [ ] 0.2 Read the merged EP-05 code and write the real names into the PR description: protocol `PositionEstimating`, `PositionEstimate`, `BeaconObservation`, `MotionObservation`, `PositioningStrategyContext`, the registry/factory and its `make` signature, the `positioningStrategy` key, the `indooro-replay` target and its `--strategy` option. Adapt this change to them; do not rename them.
- [ ] 0.3 Read the merged EP-06 code (`Nav/GridBayes/*`): the types and functions for `StoreRadioProfile`, `logPhi`, the walkable-cell index, the per-cell crossing table, aisle labels, the valid-RSSI filter and per-epoch averaging, `epochSeconds`, `confidenceRadius`, `seedSigma`. List which of them are reachable from a new file in the same module. If the per-cell crossing table or the epoch averaging is private, add the smallest `internal` accessor in the EP-06 file and note it in the PR ("Shared files").
- [ ] 0.4 Check the starting state: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test` is green on Linux; `cd tools/sim-lab && python3 -I -m unittest discover` is green (EP-08 layout) or note that EP-08/EP-09 are not merged.
- [ ] 0.5 Check the benchmark side: `ls tools/sim-lab/benchmark/corpus.json tools/sim-lab/benchmark/estimator-defaults.json`. If EP-09 is not merged, tasks 5.1 to 5.3 stay open (they are "needs to finish"); everything before can proceed.
- [ ] 0.6 Check that TD-11 in `docs/engineering/backlog.yaml` is answered (override of AD-2 confirmed and recorded as an AD-2 amendment) and that the status is no longer `blocked-team`. If not, stop and report; do not start.

## 1. Tests first: model, motion, map constraint

- [ ] 1.1 `Tests/IndooroNavigationTests/ParticleFilterMotionTests.swift`: scenarios "Initial particles are walkable", "A shelf blocks a straight move" (10 x 3 grid, cells (5,0) and (5,1) blocked), "A particle pressed against a shelf stays", "No time, no movement", "Spread grows with time" (2 000 particles, 40 x 40 free grid, std within 10 % of 1.3 m, max displacement 4.0 m), "Motion hint has no effect", "Offset reflects at the range limit" (23.9 + 0.5 gives 23.6), negative and non-finite `dt` counted. Tests use a small internal test seam (`ParticleSet` created from arrays and a grid built from `blockedRows`-style strings) so no recording is needed.
- [ ] 1.2 `ParticleFilterPropertyTests.swift`: the property scenario "Property over many random steps" (demo layout from `Sources/IndooroNavigationTestKit/Resources/layout-demosupermarkt.json`, loaded by `TestLayouts`, seeded, 10 000 epochs, segment sampling every 0.05 m by the test's own independent code, not the production segment test). Also assert `segmentSampleMeters < 1.0` for the default config.
- [ ] 1.3 `ParticleRandomTests.swift`: SplitMix64 first outputs equal those of `SplitMix64` in `IndooroNavigationTestKit` for the same seed; `nextGaussian` mean and standard deviation over 100 000 draws within 2 % and 1 %; one Gaussian draw consumes exactly two `next()` calls (counting wrapper).
- [ ] 1.4 Run the new tests; they fail because the types do not exist: record this in the commit message of 2.x.

## 2. Model and random numbers

- [ ] 2.1 `Nav/ParticleFilter/ParticleRandom.swift`: `struct ParticleRandom` (SplitMix64, `nextUnit()`, `nextGaussian()` as in D8, `init(seed:)`).
- [ ] 2.2 `Nav/ParticleFilter/ParticleSet.swift`: structure-of-arrays storage, normalisation, `ess`, systematic resampling function `resampleIndices(weights:u0:)`, counters (`ParticleFilterDiagnostics`).
- [ ] 2.3 `Nav/ParticleFilter/ParticleFilterModel.swift`: cell lookup from EP-06's model (`walkableCellIndex`, aisle labels), `isBlocked(x, y)`, `segmentIsFree(a, b)` with the sampling rule of D3, `drawUniformWalkable(rng)`, expected-RSSI adapter (distance at the particle position, shelf term from the cell's crossing count) that calls EP-06's functions for everything else.
- [ ] 2.4 `ParticleFilterConfig` in `Nav/StabilizedNavigationConfig.swift` with the defaults of `design.md` D9, each marked `// provisional`, the field `particleFilter` in `StabilizedNavigationConfig`, validation of `particleCount` (100 ... 5000).
- [ ] 2.5 Tasks 1.1 to 1.3 pass: `swift test --filter ParticleFilterMotionTests`, `--filter ParticleFilterPropertyTests`, `--filter ParticleRandomTests`.

## 3. Tests first, then estimator core

- [ ] 3.1 `ParticleFilterLikelihoodTests.swift`: "Closer particle wins by the Gaussian ratio" (1.386 within 0.1 %), "Offset hypothesis is favoured", "Invalid RSSI values are dropped" (counter 4), "Silent beacon penalises a near particle", "Parameters are shared with gridBayes" (change the exponent in the profile, assert both strategies' `mu` change), "Degenerate evidence" (all weights `1/N`, no NaN).
- [ ] 3.2 `ParticleFilterResamplingTests.swift`: ESS values (2.6667, 4, 1), systematic resampling counts [2,1,1,0] for positions 0.025/0.275/0.525/0.775, copy counts `floor`/`ceil` over 500 seeded weights, "High ESS does not resample", roughening keeps the first copy exact, roughened particles stay walkable, injection count `max(1, round(0.02 N))` and injected particles walkable, "Recovery after a teleport" (prints the epoch count; asserts recovery within 60 epochs).
- [ ] 3.3 `ParticleFilterOutputTests.swift`: "Medoid differs from the mean for a bimodal cloud" (rawPoint (3.3, 1.5), point (2.5, 1.5), spread 2.638, confidence 0.8), "Point is never inside a shelf", "Aisle posterior sums", "Single beacon widens instead of freezing", `nil` point before the first valid epoch, strategy id `particleFilter`, tie-break to the first minimal index.
- [ ] 3.4 `ParticleFilterSchedulerTests.swift`: ticks every 0.35 s with `epochSeconds = 1.0` give exactly 10 updates in 10 s and cached values in between; silent epochs widen the spread; the first update waits for an observation; `calibrate` snaps and seeds; `reset()` restarts the generator; `reconfigure` re-initialises without restarting it.
- [ ] 3.5 `Nav/ParticleFilter/ParticleFilterEstimator.swift`: `ParticleFilterEstimator: PositionEstimating` with the update pipeline of D3 to D7 (motion, offset walk, likelihood, ESS, resampling, roughening, injection, outputs) in the draw order of D5. `observe(MotionObservation)` stores nothing.
- [ ] 3.6 Registration: add the registry case (factory, `PositioningStrategyID.particleFilter`, `availableIDs`), DEBUG selection via the EP-05 mechanism, `indooro-replay --strategy particleFilter`; test that the default is `trilateration`, that invalid `particleCount` and unusable layouts produce the specified errors, and that the registry lists `particleFilter`.
- [ ] 3.7 Tasks 3.1 to 3.4 and 3.6 pass: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter ParticleFilter`.

## 4. Determinism and consistency

- [ ] 4.1 `ParticleFilterDeterminismTests.swift`: same seed gives bit-identical tick sequences over `NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl` replayed through `NavigationReplay.run` with the strategy (EP-05 overload); different seeds differ and both satisfy the map-constraint property; `reset()` reproducibility; the draw-order test (a counting RNG records the sequence of draw kinds for one update and compares it with D5).
- [ ] 4.2 `ParticleFilterConsistencyTests.swift` (information): on a clean model trace from `SyntheticWalk` with matching parameters, run `gridBayes` and `particleFilter` (`N = 2000`) side by side; print the median and P90 distance between their `rawPoint` after 10 s, and the per-strategy median error against the truth. Assert only the relative sanity bound: each strategy's median error is below the median error of the constant guess "centroid of all walkable cells". No numeric agreement bound is claimed; the printed values go into the research note (8.1).
- [ ] 4.3 `ParticleFilterSeedStudyTests.swift`: one recording, 10 seeds, print min/median/max over seeds of median error, P90 error and jump count; assert completion and the map-constraint property only.
- [ ] 4.4 Replay twice and compare: `swift run --package-path swift/indooro-EinkaeuferFinal/Packages/IndooroKit indooro-replay ... --strategy particleFilter` (flags as merged in EP-05) on the synthetic test-room recording; the two output files are byte-identical; write the command lines into the PR.

## 5. Performance and benchmark

- [ ] 5.1 `ParticleFilterPerformanceTests.swift`: 1 000 updates, demo layout, 40 beacons, `N` 200, 500, 2000; print P50 and P95 and the memory delta; no assertion on values.
- [ ] 5.2 If 5.1 shows P95 above 4 x the provisional budget of D10 on the CI runner, apply the first reduction of D10 only then (not preventively) and record why.
- [ ] 5.3 Benchmark registration (needs EP-09 merged): add `particleFilter` to the strategy lists of the `smoke` and `scoring` suites in `tools/sim-lab/benchmark/corpus.json`, add its entry (sources of reference RSSI, exponent, shelf loss, device offset: EP-06's, with file and symbol) to `tools/sim-lab/benchmark/estimator-defaults.json`; `cd tools/sim-lab && python3 -I -m simlab benchmark audit --suite scoring` exits 0 (use the exact invocation from the merged EP-09 README). Run the scoring suite once with `trilateration`, `gridBayes`, `particleFilter` and commit the report as `tools/sim-lab/benchmark/PARTICLE-FILTER-COMPARISON.md` with the contents listed in `design.md` D11 and the SIMULATED banner. Do not change `baseline.json` (that is an explicit separate decision).
- [ ] 5.4 Information only: on the demo layout compare the cell-quantised shelf term with exact per-particle crossing counts for 1 000 random particles and one beacon; print the share of particles whose shelf loss differs and the maximum difference in dB; put the numbers in the research note.

## 6. Local and device checks

- [ ] 6.1 (Lokal: macOS/Xcode) Build the app target with the new registry case and select `particleFilter` in a DEBUG build in the simulator; confirm it does not change the Release default and does not crash with an empty beacon list. Edit app files only if the EP-05 selection path needs a case (minimal edit).
- [ ] 6.2 (Lokal: macOS/Xcode) `cd swift/indooro-EinkaeuferFinal && swift test` and the Xcode test plan; the new `ParticleFilterPerformanceTests` information values written into the PR.
- [ ] 6.3 (Gerät: iPhone + Beacons) Instruments (Time Profiler, Allocations) on the oldest supported iPhone, 60 s walk, estimator on a utility-QoS serial queue; write device model, iOS version, P95 update time and resident memory into the PR; confirm or replace the provisional budget of D10.
- [ ] 6.4 (Mensch: Team-Entscheid) Read `PARTICLE-FILTER-COMPARISON.md` and decide: keep as experimental strategy, add a CI gate, or remove; answer the AD-2 question of `design.md`.

## 7. Documentation

- [ ] 7.1 `docs/engineering/research/particle-filter-implementation.md`: parameter table with evidence classes, the draw order, the consistency and seed-study numbers (from 4.2, 4.3, 5.4), known differences to `gridBayes` (continuous state, medoid, no reachable-set restriction, shelf term quantised by cell), measured performance. No accuracy claims; every number labelled `simulated`.
- [ ] 7.2 `swift/indooro-EinkaeuferFinal/TESTING.md`: how to run `swift test --filter ParticleFilter`, the seed study and the replay command.
- [ ] 7.3 `docs/engineering/CHANGE-BACKLOG.md` and `backlog.yaml`: status of this change updated by the implementer (not ticking other changes).

## 8. Verification and hand-over

- [ ] 8.1 Run `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test`, `cd swift/indooro-EinkaeuferFinal && swift test` (macOS), `python3 -I -m unittest discover -s tools/sim-lab` (path as in the merged EP-08 README), `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'`.
- [ ] 8.2 Run `npx -y @fission-ai/openspec@1.3.1 validate add-particle-filter-position-estimator --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 8.3 Update the task checkboxes of this file; write the status note in the PR description (merged dependencies, names read in 0.2 and 0.3, open local/device/human tasks, comparison report link); small logical commits pushed often on branch `eng/add-particle-filter-position-estimator`.
- [ ] 8.4 Archive only after 6.3 and 6.4 are done: `npx -y @fission-ai/openspec@1.3.1 archive add-particle-filter-position-estimator`. (Mensch: Entscheidung ueber Vergleich und Archivierung)
