# Beacon placement proposal by simulation (`simlab plan-optimize`)

> Modellvorschlag, keine Messung, keine Kaufentscheidung.
> SIMULATED: model-based proposal, not a measurement, not a purchase decision.

`simlab plan-optimize` answers one question: with exactly N beacons (a number people choose), which of the planner's admissible mounting positions give the best
simulated aisle correctness found within a stated search effort, and how much better is that than the planner's plan and than an even grid of N beacons on runs the search never saw.
It writes a proposal file. It never decides how many beacons to buy, never names a price or a hardware model and is never evidence for a readiness stage
(`COVERAGE_PLANNED` or any other). A team that adopts a proposal mounts it, evaluates the mounted plan with `simlab plan-eval` and verifies it with the commissioning walk.

## Command

```bash
simlab plan-optimize --layout L.json --budget N [N2 ...] [--baseline-plan P.csv] [--fixed-plan F.csv] [--candidates-csv C.csv] [--planner-dir DIR]
                     [--suite default|quick|FILE] [--strategy ID ...] [--max-evals N] [--time-limit-min M] [--no-replay] [--seed S] [--jobs J] --out DIR
```

Exit codes: 0 done (also when nothing improved), 2 invalid input (named error, nothing written), 3 generation or replay failure (names plan, scenario, world and seed). There is no pass/fail exit code.

| Input | Meaning |
|---|---|
| `--budget N ...` | total number of beacons including fixed ones, 1 to 200; several values give a table, every budget is searched independently |
| `--fixed-plan` | planner or Lab CSV of beacons that are already mounted: they stay and count against the budget (`E_BUDGET_BELOW_FIXED`) |
| `--baseline-plan` | plan to compare with; default: the planner run in process with the rule defaults (its count is a result, the budget is an input) |
| `--candidates-csv` | candidate positions (`id,x_m,y_m,mount,notes`) when the planner module cannot be loaded (`E_NO_CANDIDATES` otherwise) |
| `--no-replay` | stage 1 only: "model coverage only; no estimator run", no replay binary needed |

Candidates are exactly the planner's (`scripts/beacon-planner/candidates.py`, loaded read-only by path): shelf tops, walls, checkout tops with the planner's exclusions.
A conformance test pins the candidate count and the first rows of the demo layout, so a planner change is noticed. "Admissible" means allowed by the planner's rules, not mountable in the store.

## Method

1. **Stage 1, model only (no Swift).** For every design world and walkable cell the audible probability of every candidate comes from the simulator's mean-RSSI model (the term
   `plan-eval` uses for its model coverage). The surrogate score of a plan is the mean over cells of `min(1, sum of probabilities / minBeaconsPerCell)`, halved where the planner's HDOP rule
   (limit 2.5) fails. Start plans: `surrogate-greedy` (forward selection plus one exchange pass) and `baseline-fitted` (the baseline snapped to candidates, trimmed by least surrogate loss or extended by gain).
   The surrogate is a pre-filter. It does not predict aisle correctness.
2. **Stage 2, real strategies.** The better start plan (by the objective) is improved by first-improvement local search: move one non-fixed beacon to one of its nearest unused candidates
   (and the nearest of each other mount type within 6 m). The objective is the mean aisle-correct rate of the real strategies (four-way partition of the benchmark) over the design suite.
   A move is accepted only when the paired gain is at least `minGainPp` and the lower bound of its bootstrap interval is above 0. A moved beacon keeps its simulator id, so unmoved beacons produce identical packets.
3. **Held-out check.** The proposal, the baseline and a uniform grid of the same size are evaluated with the plan-evaluation sweep on its own suite (other seeds, other scenarios, other worlds;
   the default suite includes `device-low`). The headline is the worst world's mean aisle-correct with a 95 percent bootstrap interval. Design gain and held-out gain are shown side by side;
   `overfitSuspected` is set when the held-out gain is below `overfitFraction` times a positive design gain; a difference whose interval contains 0 is "not distinguishable".

Reserved design seeds are 3001 to 3999, disjoint from the benchmark (1 to 10, 1001 to 1010), the sensitivity studies (2001 to 2999) and the plan evaluation (every seed of its suite files).
A suite file that violates this is rejected with `E_SEED_OVERLAP`; the check is also stored in the report (`audit.checks`, id `design-held-out`).

## Outputs

`plan-proposal.json` (`indooro-plan-proposal/1`, JSON Schema in `optimize/schema/`), `plan-proposal.md`, `beacons-proposal.csv` (planner header `minor,x_m,y_m,mount,notes`; fixed beacons keep their
minors, proposed ones are numbered from 1 after them in (y, x) order; accepted unchanged by `simlab plan-eval`), `proposal-map.svg` (baseline hollow, proposal filled, connectors for moved beacons),
`search-trace.csv` and, for several budgets, `budget-curve.csv` (with several budgets the per-budget files are `beacons-proposal-N.csv` and `proposal-map-N.svg`).
Every file carries the label "Modellvorschlag, keine Messung, keine Kaufentscheidung" (JSON `label`, Markdown first line, SVG footer, CSV `notes` starting with "Vorschlag (simuliert)", comment line in the other CSV files).
The JSON has `origin: simulated`, `advisory: true`, `proposal: true`, the fixed list `remainingFieldChecks` of the plan evaluation and the `limits`; the schema rejects `passed`, `recommended` and `evidence`.
Identical inputs, options and replay binary give byte-identical files (no wall-clock time, no absolute paths, sorted results).

## Reused functions (checked against the merged code)

| Need | Function |
|---|---|
| plan parsing, layout, errors | `plan_eval.inputs.load_layout`, `load_plan`, `validate_plan`, `write_normalised_csv`, `PlanEvalError` |
| mean-RSSI audible probability | `plan_eval.coverage.Obstacles`, `signal_params`, `phi`, `model_coverage` (same term as the surrogate); `signal.path_loss_rssi` |
| even grid | `layout.plan_beacons_grid` |
| walks, recordings, replay, metrics | `plan_eval.sweep.build_tasks`, `run_tasks`, `run_matrix`, `bootstrap_headline`, `interval`; `bench.replay_adapter`, `bench.metrics` |
| held-out suite and field checks | `plan_eval.suite.load_suite`, `plan_eval.report.REMAINING_FIELD_CHECKS`, `LIMITS` |
| bootstrap generator, blind-input check | `bench.stats.rng_for`, `bench.audit.blind_input` |

`SignalSimulator.mean_rssi` exists but is per beacon and position; the vectorised audible probability of `plan_eval.coverage` is used instead, so the surrogate and the model coverage of `plan-eval` agree by construction (tested).

## Runtime (measured on the cloud machine, 4 shared cores, `--jobs 2`)

Demo layout (`default-layout.json`, 40 x 60 m, 262 candidates, 1,509 walkable cells), budget 20, real `indooro-replay` (strategy `trilateration`), `--jobs 2`, machine load average about 10 from other jobs:

| Run | Wall time | Notes |
|---|---|---|
| surrogate build (stage 1, one world) | about 17 s | dominated by shelf-loss geometry for 1,509 x 262 pairs; start plans take under 1 s |
| `--suite quick`, `--max-evals 6` | 1 min 5 s | 6 search evaluations, 4 start-plan evaluations, 16 held-out recordings |
| `--suite quick`, default `--max-evals 120` | 3 min 10 s | one full pass of 120 trials, no move accepted, `converged: true` |
| `--suite default`, `--max-evals 10` | 6 min 20 s | 12 recordings per evaluation; 240 held-out recordings (4 plans, 3 scenarios, 4 worlds, 5 seeds) |

One recording takes roughly 0.6 s of wall time at `--jobs 2`. The default suite at `maxEvals` 120 is therefore about 1,440 design recordings plus the held-out sweep, an estimated 20 minutes, inside the 45 minute limit.
The unit tests use the stub replay binary or `--no-replay` and take about a minute for `tests/optimize`; the one real-binary test is skipped without `INDOORO_REPLAY_BIN`.

On the demo layout with the real trilateration strategy the objective is almost flat: aisle-correct is 1 to 5 percent in the pessimistic world (plan evaluation shows the same for the planner's plan), so
the search found no move above `minGainPp` and the proposal equals the start plan. That is the honest outcome of the command, not a defect of it; a layout or world with more signal in the objective (or a strategy that decides more often) is where it can differ.


## Provisional values

`minGainPp` 0.5, `neighbours` 6, `strategyRegressionPp` 1.0, `overfitFraction` 0.5, design seeds 3001 to 3003 (default) and 3001 to 3002 (quick), design worlds `nominal` and `pessimistic`
(`pessimistic` for quick), `maxMatrixCells` 2,000,000, `maxEvals` 120, `timeLimitMin` 45 (`optimize/suites/*.json`). The team reviews them with the first real layout.

## Limits

- The search finds a local optimum from two start plans; a different start or a global method can give other positions. The trace shows every tried move.
- The surrogate is a heuristic; the estimators and the simulator share assumptions (path-loss model family), so a gain found on simulated runs may not exist in the store (AD-2, AD-6).
- Two-dimensional model: mounting height, ceiling versus shelf mounting, power supply and shelf material are not modelled; the remaining field checks of the report list them.
- The objective is noisy: gains below `minGainPp` or with an interval that contains 0 are not accepted and not reported as improvements.
- When the objective is almost flat (for example few correct aisle epochs in the pessimistic world) the search accepts nothing and the proposal equals the start plan; the report says so (`converged`, `accepted: 0`).
- The proposal is neither evidence nor a purchase decision. The number of beacons to buy is a decision of the team.
