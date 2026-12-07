## 0. Preconditions

- [x] 0.1 Check merged dependencies: `git log --oneline origin/main | grep -i "linux\|spatial\|strategy"`; `ls openspec/specs | grep -i "spatial\|strategy"`; `ls swift/indooro-EinkaeuferFinal/Positioning/Engine 2>&1` must say "No such file" after `port-navigation-core-to-linux` (EP-01). Required: EP-01, `define-spatial-store-model` (EP-02), `add-positioning-strategy-interface` (EP-05). If one is missing, stop and report; do not copy its code.
- [x] 0.2 Read the merged EP-05 code and write the actual names into the PR description: protocol `PositionEstimating`, type `PositionEstimate`, the strategy factory, the `positioningStrategy` config key, the `indooro-replay` target. Adapt this change's adapter to them; do not rename them.
- [x] 0.3 Read the merged EP-02 API: how to get walkable cells, `blockedElementId` per cell, aisle labels. If `blockedElementId` is missing, add the request to EP-02's owner and use the fallback described in `design.md` Open Questions only with a documented vector rule.
- [x] 0.4 Check the starting state on Linux: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` is green; `cd tools/sim-lab && python3 -I -c "import numpy, scipy"` works in the cloud environment (install into a venv if not).
- [ ] 0.4a Check the starting state on macOS: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` is green. (Lokal: macOS/Xcode)
- [x] 0.5 Count walkable cells of the demo layout `Packages/IndooroKit/Tests/IndooroNavigationTests/Resources/layout-demosupermarkt.json` with the EP-02 derivation and write `N` into the PR; it replaces the "about 1 500" estimate in `design.md` D11.

## 1. Python vectors first

- [x] 1.1 `tools/sim-lab/experiments/make_gridbayes_vectors.py`: builds the layouts (12 × 8 with two shelf rows and a corridor, 3 to 5 beacons, one on a shelf), runs `OffsetGridBayesFilter` with explicit parameters (offsets −12…12 step 3, `p1m -65`, `n 2.3`, `sigma_db 7`, `shelf_loss_db 3`, `miss_weight 1`, `threshold_dbm -95`, `miss_sigma_db 6`, `speed_mps 1.3`, `floor_prob 1e-4`, `offset_diffusion 0.002`, `conf_radius 3`), writes JSON vectors per `design.md` D10 into `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests/Resources/gridbayes-vectors/`. Seeds fixed; header pins numpy/scipy versions. Command: `python -I tools/sim-lab/experiments/make_gridbayes_vectors.py --out <dir>`.
- [x] 1.2 Vectors: `corridor-clean`, `corridor-noisy` (σ 4 dB, seed fixed), `silence-5-epochs`, `teleport-15m` (records the epoch count when mass within 3 m exceeds 0.5), `single-beacon`, `no-beacon-heard`, `wall-between`, `shelf-mounted-beacon`, `prediction-point-mass` (the 10 × 3 example of the spec), `offset-plus-9`, `logphi-table` (values of `log_ndtr` on −40…+5).
- [x] 1.3 `tools/sim-lab/tests/test_gridbayes_vectors.py` (or `tools/sim-lab/experiments/test_make_gridbayes_vectors.py` if EP-08 has not created `tests/`): regenerate into a temp dir and compare with the committed files within 1e-12; run `python -I -m unittest discover tools/sim-lab`.
- [x] 1.4 Check the numbers quoted in the spec scenarios against the vectors (`prediction-point-mass`, `offset-plus-9`, two-beacon corridor 0.889 / 0.51) and fix the spec text if a value differs.

## 2. Model and numerics (Swift)

- [x] 2.1 `Nav/GridBayes/GridBayesMath.swift`: `logPhi(_:)` (erfc branch and asymptotic branch), helpers for max-subtraction and normalisation. Tests `GridBayesNumericsTests`: `logphi-table` within 1e-9 relative, monotonic, finite for −1e4.
- [x] 2.2 `Nav/GridBayes/StoreRadioProfile.swift` and `GridBayesConfig` (in `StabilizedNavigationConfig.swift`): defaults, comments with evidence class and "provisional", `parametersOrigin`. Test `GridBayesConfigTests`: defaults equal the table in `design.md` D9; per-beacon `measuredPowerDbm` precedence cases.
- [x] 2.3 `Nav/GridBayes/GridBayesModel.swift`: cell list (row-major), neighbour table, beacon order, `mu` table with shelf loss and `crossings` (exact sampling formula of D3). Tests `GridBayesModelTests`: free line −88.00 dB, one shelf −85.90 dB, nine elements capped at 24 dB, beacon on a shelf, beacon outside the grid ignored; `mu` equals the vector entries within 1e-9.
- [x] 2.4 Build the `mu`/`crossings` table off the main thread and cache by `(layout revision, beacon set, profile)`; test that a changed beacon position invalidates the cache.

## 3. Estimator core

- [x] 3.1 `GridBayesEstimator` core: `init(model:config:profile:)`, `reset(to:)`, `predict(dt:motion:)`, `step(t:observations:)` (D4, D5, D7 without scheduling). Tests `GridBayesPredictionTests`: point-mass example (0.20/0.08/0.04/0.12), mass conservation, no mass in blocked cells, `dt = 0`, `a` and `steps` for dt 0.35/1.0/2.5, motion hint no-op, offset diffusion with reflecting edges.
- [x] 3.2 Update step with floor and degeneration guard. Tests `GridBayesLikelihoodTests`: ratio 220.96, silent-beacon values −11.0776/−0.2261, offset +9 identified (mean 6 to 9), invalid RSSI dropped and counted, unknown beacon ignored, floor lower bound, degenerate evidence resets to uniform.
- [x] 3.3 Outputs (D7): point, covariance, spread radius, confidence, aisle posterior, top-3, open-area mass, offset mean; nil before the first valid observation. Tests `GridBayesOutputTests`: two-beacon corridor (point (2.5, 1.5), confidence 0.889 ± 0.005), bimodal belief, aisle masses sum to 1. Test blocked-edge and speed-bound read-outs, hold-time accumulation, relocalisation after sustained fresh contradictory evidence, and timer reset on silence.
- [x] 3.4 Epoch scheduler (D6) and the `PositionEstimating` adapter: converts `PositionEstimate` fields, `strategy id "gridBayes"`, age of the last update, `parametersOrigin`. Test `GridBayesSchedulerTests` (ticks at 0.35 s, silence epochs, first update waits for an observation).
- [x] 3.5 Registration: factory case, config enum value, replay CLI option `--strategy gridBayes` (through the registry; the DEBUG selection in the app is task 7.2); test that the default is `trilateration` and that `gridBayes` is rejected only if the model cannot be built (no beacons, no walkable cells) with a clear error.
- [ ] 3.6 Initialisation tests: `reset(to:)` seed (within 1 m of the cell, confidence > 0.5), `reset(to: nil)` uniform, ten silent epochs widen the spread, relocation epoch count equals the `teleport-15m` vector.
  - NOT MET (open, Found-not-fixed): the spec scenario "Ten epochs of silence" does not hold, because after about five silent epochs the censored term moves the belief toward cells far from every beacon and the spread shrinks again (see `docs/engineering/research/grid-bayes-implementation.md`, Findings). The scenario text is unchanged; `GridBayesOutputTests` pins only the five-epoch behaviour as a characterisation test, not as the requirement. Needs a design decision (smaller `missWeight` for repeated silence or a silence budget).

## 4. Cross-check and determinism

- [x] 4.1 `Tests/IndooroNavigationTests/GridBayesCrossCheckTests.swift`: load every vector, build the model from the vector's arrays (not from EP-02), compare per step with the tolerances of `design.md` D10; print the maximum observed differences.
- [x] 4.2 `GridBayesDeterminismTests`: same trace twice, bit-identical outputs; cell order and neighbour order tests.
- [x] 4.3 Add the vector directory to the test target resources in `Packages/IndooroKit/Package.swift` (`.copy`/`.process` as the existing `Resources`); check that Linux resource loading works (`Bundle.module`) once EP-01 is merged.

## 5. Replay and benchmark

- [x] 5.1 Run `indooro-replay --strategy gridBayes` on `NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl` and on one recording from `add-simulation-lab-core` if merged; check that the output file is identical across two runs and write the command lines into the PR.
- [ ] 5.2 Add `gridBayes` to the benchmark strategy list of `add-positioning-benchmark-harness` (`tools/sim-lab`, strategy names from `indooro-replay`); run the first scoring-suite run, commit the report labelled simulated with the gate table of `design.md` D12. Needs to finish: EP-09 merged and the scored report committed with metre error, wrong-aisle, jump rate and calibration gates. This task does not block implementation start.
  - Gate NOT MET and no valid scored run: the audit (`mismatch-margin`, `no-shared-parameters`) rejects the gridBayes defaults against `heldout-1` and `nominal`; the held-out world was not changed. `gridBayes` is therefore not in the corpus strategy lists. See the PR body, section "Gate not met".
- [ ] 5.3 Write the proposal of numeric tolerances for the gate from the first run into the PR and `docs/engineering/research/` note; the team confirms. (Mensch: Team bestaetigt Toleranzen)

## 6. Performance and memory

- [x] 6.1 `GridBayesPerformanceTests`: 1 000 updates on the demo layout, 40 beacons, 17 offsets; print P50/P95 per update and the memory delta; no assertion on values. Record `N`.
- [x] 6.2 Implement the cheap safe reductions only if 6.1 shows more than 2 × the budget on CI: none is applied preventively.
- [ ] 6.3 Instruments measurement (Time Profiler, Allocations) on the oldest supported iPhone, 60 s walk, estimator on a utility-QoS serial queue; write device model, iOS version, P95 update time, resident memory into the PR. (Gerät: iPhone)

## 7. App wiring (DEBUG only)

- [ ] 7.1 Provide the model inputs in the app: `BeaconCatalog.anchors`, spatial model of the active layout, profile (defaults, `assumedDefaults`), and observations from ranging (`rssi`) and CoreBluetooth samples via the EP-05 adapter; no change of the default path. (Lokal: macOS/Xcode)
- [ ] 7.2 DEBUG setting to choose the strategy and a debug overlay showing spread radius, confidence, top aisle and `parametersOrigin`; German labels („Gitter-Bayes (Test)“). (Lokal: macOS/Xcode)
- [ ] 7.3 Verify in the simulator with the mock API that switching the strategy does not change the Release default and does not crash with an empty beacon list. (Lokal: macOS/Xcode)

## 8. Documentation

- [x] 8.1 `docs/engineering/research/` note `grid-bayes-implementation.md` (or the existing research folder structure): parameter table with evidence classes, vector list, tolerances, known differences to the prototype (cell order, `logPhi`, scheduler), measured performance. No accuracy claims.
- [x] 8.2 `swift/indooro-EinkaeuferFinal/TESTING.md`: how to regenerate the vectors and run the cross-check; `tools/sim-lab` README line (or file header) for `make_gridbayes_vectors.py`.

## 9. Verification and hand-over

- [x] 9.1 Run `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` (Linux, swift:6.2-noble), `python -I -m pytest tools/sim-lab` (the suite is pytest based).
- [ ] 9.1a Run `cd swift/indooro-EinkaeuferFinal && swift test` (macOS). (Lokal: macOS/Xcode)
- [x] 9.2 Run `npx -y @fission-ai/openspec@1.3.1 validate add-grid-bayes-position-estimator --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 9.3 Update task checkboxes; write a short status note in the PR description (merged dependencies, vector tolerances observed, scored benchmark report, open device measurement); small logical commits pushed often on branch `eng/add-grid-bayes-position-estimator`.
- [ ] 9.4 Archive after the scored report is committed and the team has reviewed the gate and device measurement: `npx -y @fission-ai/openspec@1.3.1 archive add-grid-bayes-position-estimator`. (Mensch: Entscheidung ueber Gate und Archivierung)
