## 0. Preconditions

- [x] 0.1 Confirm `add-simulation-lab-core` is merged: `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]" && simlab describe scenarios`; check that the scenario schema accepts `beacons.plan: "csv"` and the event `beacon_dead`, and that the world sets `nominal`, `pessimistic`, `optimistic` exist under `tools/sim-lab/scenarios/worlds/`.
- [x] 0.2 Confirm `add-positioning-benchmark-harness` is merged: `simlab benchmark --help`, `ls tools/sim-lab/benchmark/corpus.json`, and read the public functions of `indooro_sim/bench/{replay_adapter,metrics,stats,audit}.py` (names used in design D4 to D7); list the actual names in the PR description.
- [x] 0.3 Confirm `define-spatial-store-model` is merged (`ls spatial/vectors/*.json`) and `indooro_sim.spatial` exposes walkable cells, aisle segments with ids and aisle labels per cell.
- [x] 0.4 Confirm the replay binary builds and runs: `INDOORO_REPLAY_BIN=... $INDOORO_REPLAY_BIN --help` (container as in the benchmark workflow); without it only the `--no-replay` parts can be tested locally.
- [x] 0.5 Record the starting state: `git log -1 --format=%H`, `ls tools/sim-lab/indooro_sim`, `python3 -I scripts/beacon-planner/plan.py backend/indooro_server/src/main/resources/default-layout.json --out $(mktemp -d)` (note beacon count and exit code).
- [x] 0.6 Create branch `eng/evaluate-beacon-plans-by-simulation`; run `npx -y @fission-ai/openspec@1.3.1 validate evaluate-beacon-plans-by-simulation --strict`.

## 1. Inputs and geometry (tests first)

- [x] 1.1 Write `tests/plan_eval/test_inputs.py`: planner CSV (copy the header and rows of `scripts/beacon-planner/fixtures/beacons-plan.sample.csv` into a test fixture), Lab export header with `x_le,y_le`, layout with beacon elements, errors `E_PLAN_OUTSIDE_LAYOUT` and `E_PLAN_DUPLICATE_ID`, duplicate plan ids, file hashes, input files unchanged; expect failures.
- [x] 1.2 Implement `indooro_sim/plan_eval/inputs.py` (parsers, validation, hashes, exit code 2 mapping) until green.
- [x] 1.3 Write `tests/plan_eval/test_coverage_vectors.py` running every entry of `scripts/beacon-planner/fixtures/vectors.json` through `plan_eval.coverage.rule_coverage` and comparing with `expected`; implement `coverage.py` (`beaconCount`, `beaconsPer100m2`, `ruleCoverage` with `coverage-rule.json` and `--rule`).
- [x] 1.4 Implement `model_coverage` in `coverage.py` (design D3) with the hand-checkable single-beacon test and the nominal-versus-pessimistic monotonicity test; write the per-cell map as JSON and SVG (shared SVG helper with fixed number formats).

## 2. Suites and walking evaluation

- [x] 2.1 Add `tools/sim-lab/plan_eval/suites/default.json` and `quick.json` (scenarios, worlds, seeds, `looMaxBeacons` 40, `criticalDropPp` 5.0, hot-spot share 0.25, minimum sample 10) and the world file `tools/sim-lab/plan_eval/worlds/device-low.json` (device offset -8 dB, other values as `nominal`); validate against the world schema of `add-simulation-lab-core`.
- [x] 2.2 Implement the generated scenario `coverage-tour` in `plan_eval/sweep.py`: waypoints from the aisle segment centrelines and cross connections of the derived spatial model in nearest-neighbour order, built as an in-memory EP-08 scenario with `walker.kind = route`; tests: every aisle id is visited, all truth cells walkable, deterministic.
- [x] 2.3 Implement the sweep runner (`sweep.py`) on top of the benchmark runner: generate recordings per plan x scenario x world x seed with identical walks for all plans, run the strategies through `replay_adapter` with truth stripped, collect per-epoch records; test with the benchmark stub replay binary (blind input, same truth tracks across plans, headline worst world arithmetic).
- [x] 2.4 Implement aggregation per plan and strategy (per-world means, headline worst world with bootstrap interval from `bench.stats`, nominal column); test with fixed stub results.

## 3. Hot spots, robustness, comparison

- [x] 3.1 Implement `hotspots.py` (per-cell shares, `insufficient` rule, top-ten list, grid JSON, deterministic SVG with label footer); tests for the three spec scenarios.
- [x] 3.2 Implement `loo.py` (dead beacons from 0 s with declared configuration unchanged, deltas versus intact on the same walks, worst and critical beacons, `minAisleCorrect`, deterministic subset when N exceeds `looMaxBeacons`, `sampled` flag); tests with the stub and a recording check that the replay layout still lists the dead beacon.
- [x] 3.3 Implement `compare.py` (table, paired differences to the reference plan with bootstrap, "not distinguishable", named sort key, `plan-comparison.csv`); test that the words "recommended" and "best" never appear in generated text.

## 4. Report, schema, CLI

- [x] 4.1 Write `plan_eval/schema/indooro-plan-evaluation-1.schema.json` (forbid `passed`, `ok`, `verdict` in `evidence`) with valid and invalid samples and `tests/plan_eval/test_report_schema.py`.
- [x] 4.2 Implement `report.py` and `evidence.py`: JSON assembly (design D9, D10), Markdown with German and English label banner, sections "Remaining field checks" and "Limits", determinism (sorted, fixed formats, no timestamps or absolute paths); golden-file test with the stub.
- [x] 4.3 Add the `plan-eval` subcommand to `indooro_sim/cli.py` (options of design D1, exit codes 0/2/3, `--no-replay`, `--suite`, `--jobs`) and tests via `subprocess` (coverage-only mode without a replay binary, failure message naming plan/scenario/world/seed).
- [x] 4.4 Write `tools/sim-lab/docs/PLAN_EVALUATION.md` (inputs, how to read each table and map, why the headline is the worst world, limits, remaining field checks, how the evidence envelope is meant to be consumed, relation to the planner and the Lab's placement simulation) and link it from `tools/sim-lab/README.md`.

## 5. Real run

- [x] 5.1 Run the planner on the demo layout, create a variant plan by hand (one beacon moved by 3 m, one removed), and run `simlab plan-eval` with `--suite quick` using the real `indooro-replay` in the CI container; confirm that `ruleCoverage` equals the planner's reported coverage for the unmodified plan.
- [x] 5.2 Run the default suite for the same two plans; inspect the hot-spot SVG and the comparison table; record in the PR description the headline numbers, the label check and whether the variant is distinguishable from the reference (do not call any plan best).
- [x] 5.3 Measure runtimes (quick, default, leave-one-out part) on the CI runner with `--jobs 4`; adjust the suite sizes within the spec (quick fixed by the spec) and write the numbers into `design.md` and `PLAN_EVALUATION.md`.
- [x] 5.4 Add a CI job step (in `.github/workflows/benchmark.yaml` created by the harness change, or a new `plan-eval.yaml` if that file is not owned by this change) that runs `simlab plan-eval --suite quick` on the demo layout with the stub binary on pull requests touching `tools/sim-lab/indooro_sim/plan_eval/**`, and the real binary nightly.

## 6. Interfaces and hand-over

- [ ] 6.1 (Mensch: offen beim Abschluss) Send the evidence envelope field names (design D10) to the owner of `add-staged-store-readiness` through a PR comment on that change and record any change request in `design.md` Open Questions; do not edit that change.
- [ ] 6.2 (Mensch: team) Review the report wording ("Modellprognose, keine Messung", remaining field checks, limits) with the person who talks to the store contact; record edits.
- [x] 6.3 Run `pytest tools/sim-lab/tests/plan_eval -q` (no Swift needed) and the integration run of 5.1; run `npx -y @fission-ai/openspec@1.3.1 validate evaluate-beacon-plans-by-simulation --strict` and `validate --all --strict`.
- [x] 6.4 Tick finished checkboxes; write the PR status note (interfaces confirmed in 0.2 and 0.3, runtimes, headline numbers for the demo plan with the explicit statement that they are simulated, open questions); small logical commits pushed often on branch `eng/evaluate-beacon-plans-by-simulation`.
- [ ] 6.5 (Mensch: offen beim Abschluss) (Integration, needs `add-staged-store-readiness` merged) Verify an advisory report can be attached through its evidence endpoint as `COVERAGE_PLAN`. Report and envelope work can finish independently.
