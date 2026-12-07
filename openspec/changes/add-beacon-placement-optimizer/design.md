## Context

Verified state in the repository (branch base `eng/integration`):

- Planner `scripts/beacon-planner/` (stdlib Python): `candidates.py::generate_candidates` returns `Candidate(id, x, y, mount, notes)` with mounts `shelf-top`, `wall`, `checkout-top` (spacing 2.0 m, minimum separation 0.25 m, exclusion keywords for coolers, entrance interior excluded); `selection.py::plan_beacons(layout, rule, params, candidates)` is greedy with pruning; `coverage.py::hdop`, `readiness_report`; `outputs.py::CSV_HEADER` `minor,x_m,y_m,mount,notes`. Rule file `coverage-rule.json`: `radiusMeters` 8.0, `minBeaconsPerCell` 3, `maxLowCoverageShare` 0.05. Shared vectors `scripts/beacon-planner/fixtures/vectors.json`.
- Lab `tools/beacon-lab/src/planning/variants.ts::suggestBeacon`: greedy single addition ranked by `objectiveScore` (`share-within` or `worst10`) on a reduced single-epoch simulation; never applied automatically; export `beaconsToCsv` writes `minor,x_le,y_le,mount,notes`.
- Simulator today: `tools/sim-lab/indooro_sim/{signal,layout,walker,metrics,estimators}.py` with `SignalSimulator.mean_rssi(b, pos, heading)`, `StoreGrid.walkable_cells/crossings/aisle_labels`, `plan_beacons_grid(grid, spacing_m, mount)`. EP-08 (design D5) promises that adding a beacon leaves the other beacons' packet streams unchanged (common random numbers); EP-09 promises the runner, `replay_adapter`, `metrics`, `stats`, `audit`; EP-17 promises `plan_eval.{inputs,coverage,sweep,hotspots,loo,compare,report}`, the `coverage-tour` scenario, world `device-low` and the suite files. Those three changes are specified but not merged: every name below that belongs to them is quoted from their design documents and is re-checked in task 0.
- Seed ranges already reserved: benchmark tuning 1 to 10, scoring 1001 to 1010, sensitivity studies 2001 to 2999 (EP-26), plan evaluation default 1 to 5 (EP-17).

## Goals / Non-Goals

Goals:
- Given a layout and a beacon budget N, propose N positions (from the planner's admissible mounting positions) with the best simulated aisle correctness found within a stated search effort, and say how much better that is than the planner's plan and than a uniform grid of N beacons, on worlds and seeds the search never saw.
- Make the proposal impossible to confuse with a measurement, a recommendation to buy, or evidence for a readiness stage.

Non-Goals:
- Deciding how many beacons to buy or mount, prices, hardware (TD-5), thresholds of the coverage rule (US-31), global optimality, mount height, any editor or Lab UI, any change of planner, Lab or estimators.

## Decisions

### D1 Command, modules, exit codes
`simlab plan-optimize --layout L.json --budget N [N2 ...] [--baseline-plan P.csv] [--fixed-plan F.csv] [--candidates-csv C.csv] [--suite default|quick] [--strategy ID ...] [--max-evals N] [--time-limit-min M] [--no-replay] [--seed S] [--out DIR]`. Code in `tools/sim-lab/indooro_sim/optimize/{inputs,candidates,surrogate,objective,search,heldout,proposal,report}.py`; suites `tools/sim-lab/optimize/suites/{default,quick}.json`; schema `tools/sim-lab/optimize/schema/indooro-plan-proposal-1.schema.json`. Exit codes: 0 done (also when no improvement was found, `improved: false`), 2 invalid input, 3 generation or replay failure. No pass/fail exit code.

### D2 Inputs and validation
- `--budget N [N2 ...]`: positive integers, at most 200 (the planner's `max_beacons` default), at least 3 for a walking evaluation (fewer: only stage 1, warning `W_TOO_FEW_BEACONS`). The budget is the total number of beacons of the proposal including fixed ones.
- `--fixed-plan`: planner CSV (header as `outputs.CSV_HEADER`) of beacons already mounted; they stay at their position in every candidate plan and count against the budget; N must be at least their count (`E_BUDGET_BELOW_FIXED`). Parsing is the EP-17 `plan_eval.inputs` parser (planner header and Lab header `x_le,y_le`), so one parser exists.
- `--baseline-plan`: the plan to compare with (typically the planner's `beacons-plan.csv`). Default when omitted: the planner is run in process on the layout with the rule defaults and its result is used; its count is reported next to the budget (the planner's count is a result, the budget is an input).
- Layout hash (SHA-256 of bytes), plan hashes, rule hash, suite hash go into the output. Inputs are read, never written. Positions outside `gridSize` are `E_PLAN_OUTSIDE_LAYOUT` (exit 2).

### D3 Candidates
The default candidate set is exactly `scripts/beacon-planner/candidates.py::generate_candidates(layout)` (same keywords, same entrance and checkout defaults as `plan.py`), loaded read-only from the repository path (`--planner-dir` overrides). The planner modules import each other by bare name (`from layout import Element, Layout`), so the loader puts the planner directory on `sys.path` for the import only, removes it afterwards and fails with `E_NO_CANDIDATES` when a top-level module `layout` from elsewhere is already loaded; the modules are stdlib-only and have no import side effects. If it cannot be loaded (installed package without the repository), `--candidates-csv` with header `id,x_m,y_m,mount,notes` is required (error `E_NO_CANDIDATES`). Candidates are sorted by `(x, y, mount)`; the candidate index is the stable id used for noise streams (D7). Coupling to the planner module is a deliberate choice: duplicating the mounting rules would drift (see Alternatives). A conformance test pins the candidate count and first rows of the demo layout `backend/indooro_server/src/main/resources/default-layout.json` so a planner change is noticed.
Every proposed beacon is a candidate or a fixed beacon; this is stated in the output and checked in the schema tests. It means "admissible by the planner's rules", not "mountable in the store".

### D4 Stage 1: surrogate and start plan (no Swift)
Per design world (D6) and per walkable cell centre `c` and candidate `j`: audible probability `p[c, j] = Phi((mu - sensitivity) / sigma_tot) * (1 - loss_base)` with `mu` from `SignalSimulator.mean_rssi` with random terms off (shelf loss along the line included), the same expectation as EP-17 D3 `modelCoverage` (the function is reused, not re-implemented). Cell score for a set `S`: `s_c(S) = min(1, sum_{j in S} p[c, j] / k) * (hdopOk_c(S) ? 1 : 0.5)` with `k = minBeaconsPerCell` and `hdopOk` the planner's `coverage.hdop` rule (limit 2.5) on the audible set at `p >= 0.5`. Surrogate score = mean of `s_c` over walkable cells and design worlds. The matrix is computed once per world (cells x candidates, float32; limit `maxMatrixCells` 2,000,000, otherwise candidates are thinned deterministically and `thinned: true` is stored).
Start plans for budget N: (a) `surrogate-greedy`: fixed beacons first, then forward selection by largest surrogate gain (ties: lower candidate index), then one exchange pass (swap each non-fixed beacon with the best unused candidate while the score rises, in index order); (b) `baseline-fitted`: the baseline plan snapped to the nearest candidates, trimmed by least marginal surrogate loss when above N or extended by surrogate gain when below N. The surrogate is a pre-filter only. It does not claim to predict aisle correctness (audit 02: the radius and HDOP rules are unvalidated); stage 2 corrects it. `--no-replay` stops after stage 1 and labels the proposal "model coverage only; no estimator run".

### D5 Stage 2: objective and local search on the real strategies
Objective for a plan `P` and strategy `s`: `J(P, s) = mean over design runs of aisleCorrect` (EP-09 four-way partition: correct, wrong, undecided, failed over epochs whose truth lies in a labelled aisle), with `wrongAisle` as first and P90 error as second tie-breaker. With several strategies (default `trilateration`, plus `gridBayes` when available) the objective is the mean over strategies of the per-strategy mean, and the report also lists each strategy alone; a proposal that improves one strategy and worsens another by more than `strategyRegressionPp` (provisional 1.0) is flagged `strategyConflict`.
Design runs: suite `default` = scenarios `coverage-tour` and `aisle-change` (EP-17 generator and EP-08 catalogue), worlds `nominal` and `pessimistic`, seeds 3001 to 3003; `quick` = `coverage-tour`, world `pessimistic`, seeds 3001 to 3002 (provisional). Walks and seeds are identical for every evaluated plan. Because EP-08 keys noise streams by beacon id, a moved beacon keeps its id (candidate-index based id) and its streams; the common-random-numbers property holds for the unmoved beacons.
Search: start from the better of the two start plans by `J` (two evaluations, plus the uniform grid reference, D6). Repeat passes: order the non-fixed beacons by ascending marginal surrogate contribution (least useful first); for each beacon try its `neighbours` (default 6) nearest unused candidates plus the nearest unused candidate of each other mount type within 6 m; evaluate each trial plan; accept the first trial whose paired gain over the current plan is at least `minGainPp` (provisional 0.5 percentage points) and whose paired difference (bootstrap interval over runs, `bench.stats`) has a lower bound above 0 for the mean over strategies; then restart the pass. Stop when a full pass accepts nothing (`converged: true`), when `--max-evals` (default 120) is reached or when `--time-limit-min` (default 45) elapses (`complete: false`, best plan so far is written). Order, tie-breaks and bootstrap seed are fixed, so equal inputs give an identical trace.
Cost: one evaluation is 2 scenarios x 2 worlds x 3 seeds = 12 recordings per strategy; default 120 evaluations is about 1,500 recordings per strategy and budget. The runtime budget is measured in task 5.3 and written into `PLAN_OPTIMIZATION.md`.

### D6 Reference plans and held-out evaluation
References, each with exactly N beacons: `baseline` (D2; if its count differs from N, shown with its own count and also `baseline-fitted` of D4), `uniform-grid` (EP-08 `plan_beacons_grid` with the spacing that yields the count closest to N, then trimmed or filled by farthest-point choice among the candidates, ties by lower candidate id; the result is deterministic and has exactly N beacons; the grid is the null hypothesis "no optimisation needed"). Both are scored on the design runs (for the gain) and on the held-out runs.
Held-out: the proposal and the references are evaluated with the EP-17 sweep on the suite named by `heldOutSuite` (`default` for the design suite `default`, EP-17 `quick` for the design suite `quick`, which has no `device-low`; the report lists the worlds used), here described for `default` of EP-17 (scenarios `coverage-tour`, `aisle-change`, `pause`; worlds `nominal`, `pessimistic`, `optimistic`, `device-low`; seeds 1 to 5), which differs from the design runs in seeds, in one scenario and in two worlds, and the headline is the worst world's mean aisle-correct as in EP-17 D4. Output per plan: design score, held-out headline, paired difference to `baseline` and to `uniform-grid` with bootstrap interval, "not distinguishable" when the interval contains 0. `overfitSuspected` is true when `heldOutGain < overfitFraction * designGain` with `overfitFraction` 0.5 (provisional) and `designGain > 0`. A proposal that is not distinguishable from the uniform grid on held-out runs is reported as such; the report never says the optimisation "worked" or the positions are "best".
Reserved seed range: design seeds 3001 to 3999 are reserved for this change; every design seed must lie in 3001 to 3999, which is disjoint from EP-09 (1 to 10, 1001 to 1010), EP-26 (2001 to 2999) and EP-17 (default 1 to 5, leave-one-out 1 to 3); this change runs its own audit check `design-held-out` (stored in `audit.checks`, EP-09 files unchanged): design seeds and the seeds of EP-09, EP-17 and EP-26 are disjoint (`E_SEED_OVERLAP`, exit 2 on a suite file that violates it).

### D7 Budget table
With several budgets the command runs the search per budget (budgets sorted ascending, the best plan of a smaller budget is not reused as start of a larger one, to keep results independent) and writes `budget-curve.csv`: per budget the design score, held-out headline with interval, count of beacons per 100 m2 of walkable area, the same for the uniform grid and the baseline. The Markdown names the sort key and states "no budget is singled out; the number of beacons to buy is a decision of the team". There is no cost column, no price, no "knee" detection.

### D8 Output and report format `indooro-plan-proposal/1`
Files (with several budgets the per-budget files are `beacons-proposal-N.csv` and `proposal-map-N.svg`): `plan-proposal.json`, `plan-proposal.md`, `beacons-proposal.csv`, `proposal-map.svg`, `search-trace.csv`, `budget-curve.csv` (several budgets). JSON fields: `schema`, `origin: "simulated"`, `label: "Modellvorschlag, keine Messung, keine Kaufentscheidung"`, `labelEn: "SIMULATED: model-based proposal, not a measurement, not a purchase decision"`, `advisory: true`, `proposal: true`, `layout {file, sha256, gridSize, walkableCells}`, `candidates {source, count, sha256, thinned}`, `fixed[]`, `budgets[] {n, startPlan, plan {positions[] {minor, x_m, y_m, mount, candidateId}}, surrogate {before, after}, design {suiteSha256, seeds, scoreBaseline, scoreProposal, scoreUniformGrid}, heldOut {...}, search {evals, accepted, converged, complete, trace[]}, flags {overfitSuspected, strategyConflict, notDistinguishableFromUniformGrid}}`, `strategies[]`, `audit {checks[]}` (each check has `holds`, never `passed`, because a pass/fail field is forbidden), `remainingFieldChecks[]` (the fixed list of EP-17 D9, imported, not copied), `limits[]` (EP-17 D8 plus: search finds a local optimum, the surrogate is a heuristic, the estimator and the simulator share assumptions), `noPurchaseDecision` text. No wall-clock time in the JSON; identical inputs and binary give byte-identical files. `beacons-proposal.csv` uses the planner header, minors numbered from 1 in `(y, x)` order after the fixed beacons' minors, `notes` begins with "Vorschlag (simuliert)". The map SVG draws baseline beacons hollow, proposal beacons filled, moved beacons with a connector, and carries the German label in its footer.
There is no `passed`, no `recommended`, no evidence envelope: the proposal is deliberately not an input for `COVERAGE_PLANNED`; a team that adopts a proposal mounts it and evaluates it with `simlab plan-eval` (EP-17) and the commissioning walk (EP-18).

### D9 Determinism and limits
`--seed` (default 1) only seeds tie-breaking among exactly equal scores and the bootstrap; there are no other random choices. Evaluations run in a process pool; results are sorted before use, so order never depends on scheduling. Matrix and trace sizes are bounded (`maxMatrixCells`, trace entries at most `max-evals`). A generation or replay failure stops with exit 3 and names plan, scenario, world and seed.

## Alternatives considered

- Re-implement candidate generation in sim-lab. Rejected: two copies of the mounting rules would drift (the planner has team-decision defaults for entrance edge and checkout tops, US-31). Cost of the chosen way: a path coupling to `scripts/beacon-planner`, mitigated by `--candidates-csv` and the conformance test.
- Optimise on the Lab's single-epoch simulation (`suggestBeacon`). Rejected: AD-6 forbids decisions on lab approximations; the objective here must be the real estimators on walking scenarios.
- Global search (simulated annealing, genetic algorithm). Rejected for the first version: the objective is noisy and expensive; first-improvement local search from a surrogate start is cheaper to explain and to make deterministic. Open question below.
- Optimise the radius-rule coverage only (a better planner). Rejected: that is what the planner does and the rule is the unvalidated part.
- Reusing the best plan of the smaller budget as start for a larger one. Rejected: budgets would no longer be independent comparisons.
- Treat the proposal as evidence for `COVERAGE_PLANNED`. Rejected: a proposal is not an evaluation of an existing plan, and AD-9/AD-11 bind evidence to what was tested.

## Risks / Trade-offs

- Overfitting to the simulator (shared model family, AD-2 amendment). Mitigation: reserved design seeds, held-out worlds and scenario, uniform-grid null, `overfitSuspected`, labels, remaining field checks.
- Noisy objective makes small gains meaningless. Mitigation: `minGainPp`, paired intervals, common walks, `not distinguishable` marks.
- Local optimum and start dependence. Mitigation: two start plans, stated limit, trace file; global search is an open question.
- Runtime. Mitigation: `quick` suite, `--max-evals`, `--time-limit-min`, partial result flagged `complete: false`.
- Proposed positions may be unmountable (power, ceiling, shelf material). Mitigation: candidates are only planner-admissible, the field checks list mounting, and the proposal is advisory.
- Coupling to three unmerged changes (EP-08, EP-09, EP-17). Mitigation: task 0 re-checks every quoted name; only public functions are used; the stub replay binary allows tests without Swift.

## Migration Plan

Additive command and files. No data migration, no CI requirement beyond running the new tests in the existing sim-lab workflow (`.github/workflows/sim-lab.yaml` of EP-08, test path `tools/sim-lab/tests`). Rollback: delete the subpackage, the suite files and the CLI subcommand.

## Test Strategy

- Linux cloud: unit tests for input parsing and errors (`E_BUDGET_BELOW_FIXED`, `E_PLAN_OUTSIDE_LAYOUT`, `E_NO_CANDIDATES`), candidate conformance with the planner on the demo layout, surrogate on a hand-checkable two-candidate layout (one beacon gains where it covers more cells; HDOP penalty), start plans, exchange pass monotonicity, local-search logic with a deterministic stub objective (acceptance rule, stop conditions, partial result, tie-breaks), seed disjointness check, uniform-grid reference count, overfit flag arithmetic, schema validation of samples, label presence in JSON, Markdown, CSV notes and SVG, absence of the words "recommended", "best", price and cost, byte-identical reruns, `--no-replay` mode; integration test with the stub replay binary of EP-09; one run with the real `indooro-replay` in the CI container on the demo layout with `quick`.
- macOS/Xcode and devices: none. Mounting and verification of a proposal is `add-store-commissioning-walk` (Gerät: iPhone + Beacons) and a team step (Mensch).

## Definition of Done

- `simlab plan-optimize --layout default-layout.json --budget 20 --suite quick` writes a schema-valid proposal, map, trace and held-out comparison with the baseline and the uniform grid; every output carries the label; `beacons-proposal.csv` is accepted by `simlab plan-eval` without changes.
- Two runs with the same inputs are byte-identical.
- Unit tests green without Swift; integration run green with the real binary in CI.
- `npx -y @fission-ai/openspec@1.3.1 validate add-beacon-placement-optimizer --strict` passes.

## Open Questions (for the team, not decided here)

- Provisional values: `minGainPp` 0.5, `overfitFraction` 0.5, `strategyRegressionPp` 1.0, `neighbours` 6, design seeds 3001 to 3003, design worlds. Review with the first real layout (Mensch).
- Is a local search enough, or should a global method (annealing, population) be added after the first proposals are judged on the held-out report?
- Should the planner export its candidate list as a CSV so that sim-lab does not load planner code by path (a small planner change in a separate change)?
- Should existing mounted beacons be allowed to move at a stated cost (`--fixed-plan` forbids it today)?
- Where should proposals be shown to people (editor overlay of EP-53, Lab)? Not in this change.
