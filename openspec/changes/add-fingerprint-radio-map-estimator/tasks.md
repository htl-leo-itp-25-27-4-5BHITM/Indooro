## 0. Preconditions

- [ ] 0.1 Check merged dependencies: `git fetch origin && git log --oneline origin/eng/integration | grep -i "strategy\|datasets\|simulation-lab"`; `ls swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PositionEstimating.swift tools/sim-lab/pyproject.toml tools/sim-lab/indooro_sim/datasets`. Required: EP-05 (`add-positioning-strategy-interface`) and EP-10 (`import-external-ble-datasets`), through them EP-01, EP-03, EP-08. If one is missing, stop and report; do not copy its code.
- [ ] 0.2 Read the merged EP-05 code and write the real names into the PR description: protocol `PositionEstimating`, `PositionEstimate`, `PositioningStrategyContext`, `PositioningStrategyRegistry`, how a strategy gets an extra input (D9: `radioMapURL` is a placeholder), whether `reconfigure` can throw, the `indooro-replay` option parser. Adapt this change to them; do not rename them.
- [ ] 0.3 Read the merged EP-08 layout of `tools/sim-lab`: package name, CLI entry file (`indooro_sim/cli.py`), recording reader/writer, test directory and how tests import the package (`pip install -e tools/sim-lab`). Write the real paths into the PR. If the package has a recording reader, use it in the builder instead of the small parser of task 3.2.
- [ ] 0.4 Baseline on Linux: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` is green; the sim-lab test command of EP-08 is green.
- [ ] 0.5 Check how EP-08 writes standing points (truth holds with a marker or constant position, or only continuous truth). Open question 3 of `design.md`: if only continuous truth exists, stop group 3 at 3.4 and report; do not invent a holding rule.

## 1. Fixtures and Python reference first

- [ ] 1.1 `tools/sim-lab/indooro_sim/radiomap/reference.py`: pure-Python reference of design D3 to D5 (`query_vector`, `distances`, `knn_estimate`) without numpy, about 60 lines. Test `tools/sim-lab/tests/radiomap/test_reference.py` with the three-point, three-beacon vectors of the spec (distances 0 / 9.4281 / 13.1233, offset 9.0, `none` mode 9.0 / 15.5242 / 18.0093, `rawPoint` (5.914, 2.0), spread 1.5095, confidence 1.0 and 0.25, `k = 1`, tie order).
- [ ] 1.2 Fixture maps under `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests/Resources/radiomap/`: `three-points.radiomap.json` (the spec vectors, origin `simulated`), `testraum-9-points.radiomap.json` for the synthetic test room (`NavigationFixtures/synthetic/layout-synthetic-testraum.json`, beacons `Indooro1..4`; values generated once by a documented script from `tools/sim-lab`, origin `simulated`, note says "fixture"), and invalid variants (`bad-origin`, `bad-length`, `duplicate-id`). A script `tools/sim-lab/radiomap/make_fixtures.py` regenerates the valid ones; a Python test regenerates into a temp directory and compares byte for byte.
- [ ] 1.3 Add the directory to the resources of the test target in `Packages/IndooroKit/Package.swift` (same mechanism as the existing `Resources`); check that `Bundle.module` loading works on Linux.

## 2. Radio map model and validation (Swift, tests first)

- [ ] 2.1 Tests `Tests/IndooroNavigationTests/FingerprintRadioMapTests.swift`: valid load keeps order; `unknown` / missing origin, wrong schema, wrong `rssi` length, out-of-range mean, duplicate ids, fewer than 3 points or 2 beacons, `missingFillDbm` out of range each fail with `radioMapInvalid` naming the field; no timestamps or device keys are accepted (unknown keys are ignored, not stored).
- [ ] 2.2 `Nav/Fingerprint/RadioMap.swift` (`RadioMap`, `RadioMapOrigin`, `RadioMapPoint`, `RadioMapCell`, `RadioMap.load(from:)`, `FingerprintError`) and `Nav/Fingerprint/RadioMapValidation.swift`. No Apple frameworks.
- [ ] 2.3 Tests `FingerprintStalenessTests.swift`: grid mismatch, one shared beacon, beacon moved 0.8 m (refused, names beacon and distance), moved 0.4 m (accepted), ignored beacon counts, `reconfigure` with a moved beacon makes `estimate` return the no-estimate result and sets `lastError`. Implement the check (`design.md` D7).

## 3. Python builder and verifier (tests first)

- [ ] 3.1 Tests `tools/sim-lab/tests/radiomap/test_build.py` with tiny hand-made recordings: hold detection (marker, no marker with `P<n>`, tolerance 0.05 m), trim, `min-epochs` skip, statistics (spec scenario: mean -70.5, std 1.290994, heardFraction 0.8), beacons outside the layout dropped and reported, deterministic bytes, exit 2 for `unknown` origin, mixed origins, role `evaluation` (and the `--allow-evaluation` warning), duplicate hold ids, exit 3 for fewer than 3 points, SHA-256 of inputs in `source`.
- [ ] 3.2 `tools/sim-lab/indooro_sim/radiomap/build.py` and `schema.py` (writer, sorted keys, 6 decimals); JSON Schema `tools/sim-lab/radiomap/schema/indooro-radio-map-1.schema.json`; test that the fixtures validate against it and the invalid ones do not (use the validator the repository already uses for the recording schema; if none, a hand-written check in `schema.py`).
- [ ] 3.3 Tests `test_verify.py`, then `verify.py`: exit 0 for disjoint, exit 4 naming the recordings for overlap.
- [ ] 3.4 Register the subcommands `simlab radiomap build|verify` in the CLI of EP-08 (one entry, no other change to `cli.py`); test via the CLI entry point, exit codes as in the spec.

## 4. Estimator (Swift, tests first)

- [ ] 4.1 Tests `FingerprintMathTests.swift`: query window mean (spec scenario), validity filter (0, 127, out of range counted), unknown beacons ignored, the distance scenarios (exact match, +9 dB with `commonShift`, `none`, one shared beacon gives offset 0), clamp at ±24, `k`, weights, tie order, `k = 1`, `rawPoint`/`spread`/`confidence` values of the spec, confidence factor with one and three beacons.
- [ ] 4.2 `Nav/Fingerprint/FingerprintMath.swift`: pure functions on arrays (`queryVector`, `distances`, `neighbours`, `weightedEstimate`) without graph or clock; deterministic ordering.
- [ ] 4.3 Tests `FingerprintEstimatorTests.swift`: silence gives no estimate, `point` is the `WalkableProjector` projection of `rawPoint` (inside-shelf case on the test-room layout), `aisleID`/`aisleProbability` nil, `wasHeld` false, motion observations ignored, `reset`, `calibrate` returns the projected point and keeps no state, determinism (two runs equal), default strategy is `trilateration`, creation without map throws `radioMapMissing`.
- [ ] 4.4 `Nav/Fingerprint/FingerprintEstimator.swift`: `FingerprintConfig`, class `FingerprintEstimator: PositionEstimating`, in-memory initialiser, `provenance`, debug counters.
- [ ] 4.5 Cross-check test `FingerprintCrossCheckTests.swift`: loads `crosscheck-*.json` vectors (20 seeded random maps and queries with expected `rawPoint`, `spreadMeters`, `confidence` from `reference.py`, written by `tools/sim-lab/radiomap/make_crosscheck_vectors.py`; a Python test regenerates and compares) and checks 1e-9. Add the vector files to the test resources.
- [ ] 4.6 Registration: registry case `fingerprintKNN`, optional `radioMapURL` in the context (or the mechanism found in 0.2), error mapping; test that an unreadable or invalid file throws `radioMapInvalid` with a reason.
- [ ] 4.7 `indooro-replay`: option `--radio-map`, exit code 2 when missing for `fingerprintKNN`, `warnings` line with map origin and map SHA-256 and, for `simulated`, the ranking-only sentence. Tests in `Tests/IndooroReplayTests` (twice-run byte equality on `NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl` with `testraum-9-points.radiomap.json`; warning text; exit code 2 case). Record the exact command lines in the PR.
- [ ] 4.8 Information test `FingerprintPerformanceTests.swift`: 1 000 estimates on a generated 500-point, 40-beacon map, prints P50/P95, asserts nothing.

## 5. Benchmark integration (only when EP-09 is merged)

- [ ] 5.1 Check how the benchmark runner of EP-09 passes strategy arguments. Add `fingerprintKNN` with its `--radio-map` argument to the strategy list; the map for a run is built by `simlab radiomap build` from the benchmark's tuning-suite recordings and checked with `simlab radiomap verify --against` on every scoring recording before the run starts (the run aborts on exit 4). Test with the fixtures.
- [ ] 5.2 First run on two sources, each report labelled with the map origin: (a) `simulated` map from tuning-suite recordings, scored on the scoring suite (label includes "map and scoring data from the same simulator; ranking only"); (b) `external` map from the UJI calibration campaign (EP-10 roles), scored on the evaluation campaign, with a map that includes aisle points, not corridors only (the caveat of `RESULTS.md`). Commit the reports under the benchmark's report folder as the harness prescribes; no gate, no baseline entry, no accuracy claim. If the data of (b) is not available in the cloud session, leave (b) unticked and list it.
- [ ] 5.3 `(Mensch: Team)` Team answers open question 1 of `design.md` (is a map from the commissioning walk acceptable at all) and decides from the two reports whether the strategy is kept, extended (censored term, rank distance) or removed.

## 6. Documentation

- [ ] 6.1 `tools/sim-lab/docs/RADIOMAP.md`: format, builder usage, the staleness limit (shelf changes are not detected), the origin and circularity rules, no survey requirement, example commands from the tests.
- [ ] 6.2 `swift/indooro-EinkaeuferFinal/TESTING.md`: how to run the fingerprint tests, regenerate fixtures and vectors, and run the replay with a map.
- [ ] 6.3 Parameter table with evidence class (`ASM` for every default of `FingerprintConfig`, `ASM` for the fill value, UJI-derived `external` mention for k = 3) in `docs/engineering/research/` as `fingerprint-estimator-notes.md`; no accuracy claims.

## 7. Local verification

- [ ] 7.1 `(Lokal: macOS/Xcode)` `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` and `cd swift/indooro-EinkaeuferFinal && swift test` on macOS; report the result in the PR.

## 8. Verification and hand-over

- [ ] 8.1 Run `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test`, the sim-lab test command of EP-08 for `tools/sim-lab/tests/radiomap`, and the replay smoke run of 4.7 twice with `cmp` on the outputs.
- [ ] 8.2 Run `npx -y @fission-ai/openspec@1.3.1 validate add-fingerprint-radio-map-estimator --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 8.3 Tick finished tasks, keep the PR description current (merged dependencies, real names from 0.2 and 0.3, test results, open `(Lokal)` and `(Mensch)` tasks, group 5 status). Small logical commits on `eng/add-fingerprint-radio-map-estimator`.
- [ ] 8.4 `(Mensch: Team)` Archive only after the team decided in 5.3: `npx -y @fission-ai/openspec@1.3.1 archive add-fingerprint-radio-map-estimator`.
