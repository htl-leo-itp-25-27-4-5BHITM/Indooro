## 0. Preconditions

- [x] 0.1 Confirm `add-simulation-lab-core` (EP-08) is merged: `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]" && simlab describe scenarios`; check that `SignalSimulator.mean_rssi`, `StoreGrid`, `plan_beacons_grid`, the world files and the common-random-numbers property (adding a beacon leaves other beacons' packets unchanged) exist as quoted in `design.md`; correct the names in this change's documents, not in EP-08.
- [x] 0.2 Confirm `add-positioning-benchmark-harness` (EP-09) is merged: `simlab benchmark --help`, public functions of `tools/sim-lab/indooro_sim/bench/{runner,replay_adapter,metrics,stats,audit}.py`, and the stub replay binary `tests/bench/stub_replay.py`.
- [x] 0.3 Confirm `evaluate-beacon-plans-by-simulation` (EP-17) is merged: `simlab plan-eval --help`, `tools/sim-lab/indooro_sim/plan_eval/{inputs,coverage,sweep,report}.py`, suite files `tools/sim-lab/plan_eval/suites/default.json` and the world `device-low`; record the exact function names used by design D2, D4, D6, D8.
- [x] 0.4 Confirm the planner still exposes what D3 needs: `python3 -I -c "import sys; sys.path.insert(0,'scripts/beacon-planner'); import candidates, layout; print(candidates.generate_candidates)"` and run `python3 -I scripts/beacon-planner/plan.py backend/indooro_server/src/main/resources/default-layout.json --out $(mktemp -d)`; note beacon count and exit code.
- [x] 0.5 Check seed ranges: `grep -rn "seeds" tools/sim-lab/benchmark/corpus.json tools/sim-lab/studies tools/sim-lab/plan_eval/suites` shows no use of 3001 to 3999; if used, move this change's design range and record it in `design.md` D5 and D6.
- [x] 0.6 Check no simlab-lane change is `in-progress` in `docs/engineering/backlog.yaml`; create branch `eng/add-beacon-placement-optimizer`; run `npx -y @fission-ai/openspec@1.3.1 validate add-beacon-placement-optimizer --strict`.

## 1. Inputs and candidates (tests first)

- [x] 1.1 Write `tools/sim-lab/tests/optimize/test_inputs.py`: budget parsing and limits, `E_BUDGET_BELOW_FIXED`, `E_PLAN_OUTSIDE_LAYOUT`, planner and Lab CSV headers (copy rows of `scripts/beacon-planner/fixtures/beacons-plan.sample.csv` into a test fixture), unchanged input hashes, default baseline from the planner.
- [x] 1.2 Implement `tools/sim-lab/indooro_sim/optimize/inputs.py` (reusing the EP-17 plan parser) until green.
- [x] 1.3 Write `tools/sim-lab/tests/optimize/test_candidates.py`: candidate list of `default-layout.json` equals the planner's (count and first 10 rows pinned), ids stable and sorted by `(x, y, mount)`, `E_NO_CANDIDATES`, `--candidates-csv` with header `id,x_m,y_m,mount,notes`.
- [x] 1.4 Implement `indooro_sim/optimize/candidates.py` (read-only load of `scripts/beacon-planner/candidates.py` by path with `importlib`, `--planner-dir` override, CSV fallback, hash) until green.

## 2. Surrogate and start plans (tests first)

- [x] 2.1 Write `tests/optimize/test_surrogate.py`: two-candidate hand-checkable layout (centre beats corner), HDOP penalty case, matrix thinning flag above `maxMatrixCells`, the audible probability equals EP-17 `model_coverage` for the same inputs.
- [x] 2.2 Implement `indooro_sim/optimize/surrogate.py` (matrix per design world, score function, incremental gain, `surrogate-greedy`, exchange pass, `baseline-fitted`, trimming and extension) until green; tests for the 30-to-20 trimming scenario and determinism.
- [x] 2.3 Implement the uniform-grid reference (`plan_beacons_grid` spacing search, trim or fill by candidate order) in `indooro_sim/optimize/surrogate.py` or `search.py`; test that budget 20 gives exactly 20 beacons.

## 3. Objective and search (tests first)

- [x] 3.1 Add `tools/sim-lab/optimize/suites/default.json` and `quick.json` (design scenarios, worlds, seeds 3001 to 3003 and 3001 to 3002, `minGainPp` 0.5, `neighbours` 6, `strategyRegressionPp` 1.0, `overfitFraction` 0.5, `maxMatrixCells` 2000000, `maxEvals` 120, `timeLimitMin` 45); write `tests/optimize/test_suites.py` for `E_SEED_OVERLAP` against the seed ranges of EP-09, EP-17, EP-26 and for suite hash stability.
- [x] 3.2 Write `tests/optimize/test_search.py` with a deterministic stub objective: move accepted above and rejected below `minGainPp`, the interval rule, stop at `--max-evals` with `complete` false, convergence, tie-breaks by candidate index, identical trace on rerun, fixed beacons never moved.
- [x] 3.3 Implement `indooro_sim/optimize/objective.py` (plan to recordings on common walks through the EP-08 generator and the EP-09 runner with truth-stripped copies; mean aisle-correct, wrong-aisle, P90 tie-breakers; per-strategy values; `strategyConflict`) and `search.py` (ordering by marginal surrogate contribution, neighbour moves, first improvement, restart pass, limits, trace) until green; integration test with the stub replay binary.

## 4. Held-out evaluation, report, CLI

- [x] 4.1 Write `tests/optimize/test_heldout.py`: overfit flag arithmetic (4.0 and 1.0 points), "not distinguishable" marking, paired differences to baseline and uniform grid on stub results, budgets searched independently.
- [x] 4.2 Implement `indooro_sim/optimize/heldout.py` (calls the EP-17 sweep and `bench.stats` public functions; no copy of their logic) until green.
- [x] 4.3 Add the schema `tools/sim-lab/optimize/schema/indooro-plan-proposal-1.schema.json` with a valid sample, invalid samples (`passed`, `recommended`, `evidence`, missing label), and `tests/optimize/test_schema.py`.
- [x] 4.4 Write `tests/optimize/test_report.py`: label in JSON, Markdown first line, SVG footer, every `beacons-proposal.csv` note, forbidden whole words, case-insensitive ("empfohlen", "recommended", "best", "Preis", "price", "cost") absent from all outputs, `remainingFieldChecks` imported from EP-17 and non-empty, CSV accepted by `simlab plan-eval --no-replay`, byte-identical rerun.
- [x] 4.5 Implement `proposal.py` and `report.py` (JSON, Markdown, CSV files with fixed number formats, before-and-after SVG with moved-beacon connectors, `budget-curve.csv`) until green.
- [x] 4.6 Add the subcommand `plan-optimize` to `tools/sim-lab/indooro_sim/cli.py` (own group, exit codes 0, 2, 3, `--no-replay`, `--max-evals`, `--time-limit-min`); test exit codes and `--help`.

## 5. Real-binary run and documentation

- [x] 5.1 Run `simlab plan-optimize --layout backend/indooro_server/src/main/resources/default-layout.json --budget 20 --suite quick --out $(mktemp -d)` with the real `indooro-replay` (CI container, `INDOORO_REPLAY_BIN`); check the schema, the held-out comparison with the baseline and the uniform grid, and that `simlab plan-eval --plan beacons-proposal.csv` accepts the proposal.
- [x] 5.2 Add one integration test guarded by `INDOORO_REPLAY_BIN` (skipped without it) that runs the quick suite on the small test layout and asserts schema validity and determinism.
- [x] 5.3 Measure runtime of the default and the quick suite on the CI runner; write the numbers and the provisional parameters into `tools/sim-lab/docs/PLAN_OPTIMIZATION.md` together with the limits (local optimum, shared assumptions of simulator and estimator, no mount height) and the statement that a proposal is neither evidence nor a purchase decision; add one paragraph to `tools/sim-lab/README.md`.
- [ ] 5.4 (Mensch) Review the provisional values and the open questions of `design.md` with the first real layout; decide whether a global search is needed.
- [ ] 5.5 (Gerät: iPhone + Beacons) Mounting a proposal and its verification are done by `add-store-commissioning-walk`; this change claims nothing about them.

## 6. Final verification

- [x] 6.1 `cd tools/sim-lab && python -m pytest tests/optimize -q` (no Swift needed) and the whole `python -m pytest tests -q` pass.
- [x] 6.2 `python3 -m unittest discover -s scripts/beacon-planner -p "test_*.py"` still passes: the planner is unchanged (`git diff --stat -- scripts/beacon-planner tools/beacon-lab` is empty).
- [x] 6.3 Run the command twice on the same inputs and `diff -r` the output directories: no difference.
- [x] 6.4 `npx -y @fission-ai/openspec@1.3.1 validate add-beacon-placement-optimizer --strict` passes; update the status of EP-60 in `docs/engineering/backlog.yaml` in the implementing PR. _Validated 2026-12-06; status set by the orchestrator in the merge bookkeeping commit (PR #419)._
