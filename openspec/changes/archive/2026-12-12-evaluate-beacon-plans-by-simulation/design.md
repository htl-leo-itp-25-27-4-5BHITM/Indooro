## Context

Verified state:

- Planner `scripts/beacon-planner/` (`plan.py`, `selection.py`, `coverage.py`, `rule.py`, `outputs.py`, stdlib Python): input layout JSON with 1 unit = 1 m; outputs `beacons-plan.csv` with header `minor,x_m,y_m,mount,notes` (`outputs.CSV_HEADER`), coverage SVG and `layout-with-beacons.json` with placeholder UUID `00000000-0000-0000-0000-000000000000`. Rule file `backend/indooro_server/src/main/resources/readiness/coverage-rule.json`: `radiusMeters` 8.0, `minBeaconsPerCell` 3, `maxLowCoverageShare` 0.05, profile `testroom` radius 10. Shared vectors `scripts/beacon-planner/fixtures/vectors.json` (10 entries with `name`, `layout`, `radius`, `minBeacons`, `expected`) are executed by the planner tests, the Java evaluator and the editor overlay (spec `beacon-placement-planning`).
- Lab placement simulation `tools/beacon-lab/src/planning/{simulate,walkable,variants}.ts`: per-cell Monte-Carlo, single epoch, no filter, optional constant obstacle penalty (default 0 dB); export `minor,x_le,y_le,mount,notes` (audit 02 section 5). It stays untouched.
- Demo layout `backend/indooro_server/src/main/resources/default-layout.json` (40 x 60, 48 shelves, no beacon elements). Beacon elements in layouts have `beaconId`, `beaconMajor`, `beaconMinor`, `beaconUUID`, `x`, `y`.
- Hardware and field-check documents exist: `docs/pilot-readiness/hardware/BEACON_STANDARD.md`, `MEASUREMENT_PROTOCOL.md`, `PLANNER.md`, `HARDWARE_SELECTION.md`.
- The simulator (EP-08) offers walkers (`route(waypoints)`, `aisle_change`, `pause_tour`, ...), beacon plans from CSV (`beacons.plan: "csv"`), events `beacon_dead`, world sets `nominal`, `pessimistic`, `optimistic`, and the replay layout writer. The benchmark (EP-09) offers `corpus` loader, `replay_adapter`, `metrics` (aisle partition per run, per-epoch results), `stats` (bootstrap, paired differences), `audit` and the result/label conventions.
- None of this exists on `main` yet; the two dependency changes and EP-02 are being specified in parallel, so names are quoted from their design documents and must be re-checked in task 0.

## Goals / Non-Goals

Goals:
- Rank and compare candidate beacon plans by what the product needs (aisle correctness, hot spots, failure tolerance) under varied radio worlds, with the real estimators.
- Produce a self-describing report file that can later be attached as planning evidence and can never be mistaken for a measurement.

Non-Goals:
- Optimising or generating plans (planner), changing coverage rule values (team decision US-31), mount-height or antenna modelling, editor/Lab/backend UI, deciding pass or fail.

## Decisions

### D1 Command and modules
`simlab plan-eval --layout L.json --plan P1.csv [--plan P2.csv ...] [--plan-layout Q.json ...] [--plan-id NAME ...] [--suite default|quick] [--strategy ID ...] [--seeds N] [--jobs N] [--no-replay] [--out DIR]`. Code in `tools/sim-lab/indooro_sim/plan_eval/{inputs,coverage,sweep,loo,hotspots,compare,report,evidence}.py`; suite files `tools/sim-lab/plan_eval/suites/{default,quick}.json`; schema `tools/sim-lab/plan_eval/schema/indooro-plan-evaluation-1.schema.json` with valid and invalid samples. Exit codes: 0 done, 2 invalid input, 3 generation or replay failure. There is no pass/fail exit code: the evaluation is advisory (D9).

### D2 Inputs
- `--plan` CSV: header `minor,x_m,y_m,mount,notes` (planner) or `minor,x_le,y_le,mount,notes` (Lab export; 1 layout unit = 1 m by the normative convention of `spatial-store-model`, recorded in the report). `--plan-layout` JSON: layout whose `elements` of type `beacon` give positions (`beaconMinor`, else order). Plan id defaults to the file stem; ids must be unique.
- Validation: every position inside `gridSize` (`E_PLAN_OUTSIDE_LAYOUT`), no duplicate minors (`E_PLAN_DUPLICATE_ID`), at least 3 beacons for a walking evaluation (fewer: coverage only, warning `W_TOO_FEW_BEACONS`), positions may lie on shelves (the planner mounts there). `mount` is carried into the report but not modelled (two-dimensional model, D8).
- The planner and the layout file are read, never written. SHA-256 of the layout bytes and of each plan file go into the report.

### D3 Geometry and coverage metrics (no radio simulation)
Walkable cells and aisle segments come from `indooro_sim.spatial` (EP-02 rules). Per plan:
- `beaconCount`, `beaconsPer100m2` = count / (walkable cells / 100) with 1 cell = 1 m2.
- `ruleCoverage`: share of walkable cells with at least `minBeaconsPerCell` beacons within `radiusMeters` (Euclidean), parameters read from `coverage-rule.json` (`--rule` overrides; profile `market` default). Implementation validated against `scripts/beacon-planner/fixtures/vectors.json` (counts must equal `expected` of every vector), so it agrees with the planner and readiness.
- `modelCoverage` per world: for each walkable cell centre and beacon the audible probability `p = Phi((mu - sensitivity) / sigma_tot) * (1 - loss_base)` with `mu` the mean RSSI of the simulator model at that distance including shelf loss along the line (EP-08 `mean_rssi` with random terms off) and `sigma_tot = sqrt(sigma_shadow^2 + sigma_fast^2)`; a cell is model-covered when the sum of `p` over beacons is at least `minBeaconsPerCell`. Reported as the share of walkable cells, per world, and as a map. This is a deterministic expectation, not a simulation.
Both shares are reported side by side because the two physics differ (audit 02).

### D4 Walking evaluation under world sweeps
Suite `default` (`plan_eval/suites/default.json`): scenarios `coverage-tour` (generated: a route through every aisle segment centreline and the cross connections in nearest-neighbour order with shortest paths between, speed 1.0 m/s, one pass), `aisle-change` and `pause` from the EP-08 catalogue; worlds `nominal`, `pessimistic`, `optimistic` (EP-08 world files) and `device-low` (`device.offsetDb` -8, file in `plan_eval/worlds/`); seeds 1 to 5 (provisional; `quick`: scenario `coverage-tour` only, worlds `nominal` and `pessimistic`, 2 seeds). For each plan the runner of EP-09 generates recordings with the plan as `beacons.plan: csv`, passes truth-stripped copies to every selected strategy (default `trilateration`; `gridBayes` when available) and computes the per-run metrics of `positioning-benchmark` (aisle partition, failure, P90, etc.). Walks and seeds are identical for every plan, so paired comparisons between plans use common walks; the per-beacon noise streams are keyed by the beacon id, so plans sharing ids share shadow fields at different positions (documented limitation).
Headline per plan and strategy: the worst world's mean `aisleCorrect` (and the matching `wrongAisle`), not the nominal one; nominal is shown as one column among the others. This is the anti-circularity rule "report worst-case, not matched-only" applied to plans. The `blind-input` check of the benchmark audit is run and stored; the world values are not the strategies' defaults by the same `mismatch-margin` rule for at least the `pessimistic` and `device-low` worlds.

### D5 Wrong-aisle hot spots
From the kept per-epoch results of the walking evaluation, per 1 m cell with aisle label above 0: `n` epochs with truth in the cell (over all seeds, worlds, scenarios), `aisleCorrectShare`, `wrongAisleShare`, `failedShare`. Cells with `n < 10` are `insufficient` and drawn grey, never zero. Output per plan and strategy: grid JSON (`hotspots.<plan>.<strategy>.json`), SVG map (`hotspots.<plan>.<strategy>.svg`: walkable cells coloured by `wrongAisleShare`, shelves grey, beacons numbered, label in the footer) and a top-10 list of cells and aisle segments by `wrongAisleShare` with `n`. The SVG is deterministic (fixed number formats, no timestamps) like the planner's.

### D6 Leave-one-beacon-out robustness
For a plan with N beacons and each beacon i: generate the `coverage-tour` in worlds `nominal` and `pessimistic`, seeds 1 to 3, with the event `beacon_dead` for beacon i from 0 s to the end while the declared configuration still lists it (the app does not know it is dead). `deltaAisleCorrect_i` = mean aisle-correct of that run set minus the same suite with all beacons. Report per plan and strategy: the table of deltas, the worst beacon, `criticalBeacons` (delta at most -5.0 percentage points, provisional threshold in the suite file), and `minAisleCorrect` over i. If N exceeds `looMaxBeacons` (default 40) a deterministic subset (every k-th minor) is evaluated and `sampled = true` is stored. Cost: 6N recordings per strategy.

### D7 Comparison
`plan-comparison.csv` and the Markdown table: per plan and strategy beacon count, beacons per 100 m2, rule coverage, model coverage (nominal, pessimistic), headline worst-world aisle-correct with 95 percent bootstrap interval over (scenario, world, seed) runs (`indooro_sim.bench.stats`), nominal aisle-correct, worst-world wrong-aisle, hot-spot count (cells with `wrongAisleShare` above 0.25 and `n >= 10`, provisional), `minAisleCorrect` from D6, `criticalBeacons`. The first plan given is the reference; for every other plan the paired difference of the headline metric to the reference per (scenario, world, seed) with a bootstrap interval is shown. The report sorts by the headline metric and names that sort key; it never writes "recommended" or "best". Differences whose interval contains 0 are marked "not distinguishable".

### D8 Limits of the model (text in the report, `PLAN_EVALUATION.md`)
Two-dimensional: mount height and ceiling versus shelf mounting are not modelled; shelf loss is an assumption (the UJI fit of about 1 dB per crossed shelf is for library stacks); radio parameters are literature, external or assumption values (see `MODEL.md`), swept over ranges but not measured in the store; Android versus iOS is irrelevant here but CoreLocation `accuracy` is emulated; the walkers are scripted, not shoppers; no interference, no moving carts, no crowd beyond the world files. Therefore the result can reveal weak plans and compare plans under the same assumptions but cannot promise accuracy.

### D9 Report format `indooro-plan-evaluation/1`
JSON fields: `schema`, `origin: "simulated"`, `label: "Modellprognose, keine Messung"`, `labelEn: "SIMULATED: model prediction, not a measurement"`, `advisory: true`, `layout {file, sha256, gridSize, walkableCells, aisleCount}`, `plans[] {id, sha256, beaconCount, positions[], mountSummary}`, `coverage {rule, perPlan}`, `suite {id, sha256, worlds[], scenarios[], seeds[]}`, `strategies[] {id, replayBinaryIdentity}`, `results[] (per plan x strategy)`, `hotspots[]`, `robustness[]`, `comparison`, `audit {checks[]}`, `remainingFieldChecks[]` (fixed list: beacons heard at their places and identities verified by a commissioning walk; reference RSSI at 1 m and exponent measured on site per `MEASUREMENT_PROTOCOL.md`; TX power and advertising interval set per `BEACON_STANDARD.md` and read back; mounting height and shelf material at the listed hot spots checked; a marker walk through every hot-spot aisle; power supply and mounting practicalities), `limits[]` (D8), `evidence` (D10). No wall-clock time in the JSON; determinism: identical inputs and binary give a byte-identical file. The Markdown starts with the label in German and English, and every SVG carries the German label in its footer text.

### D10 Evidence envelope for `COVERAGE_PLANNED` (interface only)
`evidence {kind: "coverage-planned", origin: "simulated", label, advisory: true, layoutSha256, planSha256 (the reference plan or each plan, keyed by id), generator {name: "indooro-sim-lab", version}, suiteSha256, summary {perPlan: {beaconsPer100m2, ruleCoverage, modelCoverageWorst, aisleCorrectWorstWorld, minAisleCorrectLoo}}}`. There is deliberately no `passed` field: the stage rule is owned by `add-staged-store-readiness` (AD-11) and may compare `summary` values with thresholds it defines. A consumer detects stale evidence by comparing `layoutSha256` and `planSha256` with the current layout and plan. The envelope text never uses the word "field-verified".

### D11 Modes, runtime, determinism
`--no-replay` skips D4 to D7 (and the audit), reports only D3 and the limits, and labels the report "coverage only; no estimator run". Runtime budget (provisional, measured in task 5.3): default suite per plan and strategy about 60 recordings plus the LOO set; target under 30 minutes per plan on the CI runner with 4 jobs; `quick` under 5 minutes. Output order and numbers do not depend on scheduling (sorted before writing). Failures in generation or replay stop the run with exit 3 and name the plan, scenario, world and seed.

### Measured runtimes (task 5.3)

Measured on a shared 4-core machine under load (load average about 15), `--jobs 2`, real `indooro-replay`, demo layout (40 x 60 m, 37 aisle segments), planner plan
(73 beacons) and a hand variant (one beacon moved by 3 m, one removed); recording about 5 s each (generation about 1 s, replay and metrics the rest):

| run | recordings | wall time |
|---|---|---|
| `quick`, 2 plans (leave-one-out sampled to 8 beacons) | 72 | 3 min 49 s |
| `default`, 2 plans (leave-one-out sampled to 40 beacons; 60 walking and 240 leave-one-out recordings per plan) | 558 | 19 min 32 s |
| `--no-replay`, 1 plan of 73 beacons (4 worlds) | 0 | about 7 s |

About 10 min per plan for `default` and about 2 min per plan for `quick` with 2 jobs; the budget (under 30 and 5 minutes per plan with 4 jobs) holds. The leave-one-out set is
about 86 percent of the `default` recordings. Numbers of the CI runner with 4 jobs are expected to be lower; they are provisional until measured there.

## Risks / Trade-offs

- A plan that scores well in the model may fail in the store because shelf loss, mounting and RF environment differ. Mitigation: worst-world headline, remaining-field-checks section, label, no verdict, evidence flagged advisory.
- Readers may take the sort order as a recommendation. Mitigation: named sort key, "not distinguishable" marks, no "best".
- Cost of the leave-one-out set for large plans. Mitigation: reduced suite, subset sampling flag, `quick` mode.
- Shared random streams per beacon id make plan differences partly noise-correlated. Mitigation: documented; paired intervals.
- Coupling to benchmark internals. Mitigation: use only its public module functions; tests with the stub replay binary.

## Migration Plan

Additive command and files. No data migration. Rollback: delete the subpackage, the suite files and the CLI subcommand. Before `add-staged-store-readiness` consumes the evidence, agree the field names in D10 with that change (task 6.1).

## Test Strategy

- Linux cloud: unit tests for input parsing (planner CSV from `scripts/beacon-planner/fixtures/beacons-plan.sample.csv`, Lab export header, layout with beacon elements), planner-vector conformance of `ruleCoverage`, model coverage on a hand-checkable two-beacon layout, hot-spot grid on a stub result, LOO delta arithmetic, comparison with paired bootstrap, schema validation of report samples, determinism, label presence in JSON, Markdown and SVG, `--no-replay` mode; integration test with the benchmark stub replay binary; full run with the real `indooro-replay` in the CI container.
- macOS/Xcode and devices: none. Field verification of a chosen plan is `add-store-commissioning-walk` (Gerät: iPhone + Beacons).

## Definition of Done

- `simlab plan-eval` on the demo layout with the planner's plan and one hand-edited variant (one beacon moved, one removed) writes a schema-valid report, maps and comparison within the recorded runtime; `ruleCoverage` equals the planner's value for the same plan.
- Every output carries the label; the report lists the remaining field checks and the limits.
- Unit tests green without Swift; integration run green with the real binary in CI.
- `npx -y @fission-ai/openspec@1.3.1 validate evaluate-beacon-plans-by-simulation --strict` passes.

## Open Questions

- BLOCKER for implementation: EP-08 and EP-09 interfaces (plan CSV scenario input, runner functions, per-epoch results) must be merged; names in this document are quoted from their designs.
- Field names of the evidence envelope versus what `add-staged-store-readiness` stores: to be agreed (non-blocking for this change, blocking for the attachment).
- Are `criticalDropPp` 5.0, hot-spot share 0.25 and `n >= 10` suitable? Provisional; review with the first real plan (Mensch).
- Should the Lab or the editor later show the hot-spot map? Not in this change.
