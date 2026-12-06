# Beacon plan evaluation (`simlab plan-eval`)

`simlab plan-eval` compares candidate beacon plans for a store by walking virtual shoppers through it under varied radio worlds,
with the **real Swift estimators** (headless `indooro-replay`, through the benchmark's replay adapter). Requirements:
`openspec/changes/evaluate-beacon-plans-by-simulation/specs/beacon-plan-evaluation/spec.md`; decisions: the change's `design.md` (D1 to D11).

**Every output is a model prediction: `origin: simulated`, `advisory: true`, label "Modellprognose, keine Messung" (English: "SIMULATED: model
prediction, not a measurement").** It is never a measurement and never a field verification. It can reveal weak plans and compare plans under
the same assumptions; it cannot promise accuracy. A chosen plan is checked in the store by the commissioning walk
(`add-store-commissioning-walk`).

## Command

```bash
export INDOORO_REPLAY_BIN=/path/to/indooro-replay            # build: docs/BENCHMARK.md
simlab plan-eval --layout L.json --plan planner.csv --plan variant.csv --plan-id planner --plan-id variant --suite quick --jobs 4 --out out/eval
simlab plan-eval --layout L.json --plan planner.csv --no-replay --out out/coverage     # geometry and coverage only, no Swift needed
```

| option | meaning |
|---|---|
| `--layout` | layout JSON, 1 unit = 1 m (read, never written) |
| `--plan` | planner `beacons-plan.csv` (`minor,x_m,y_m,mount,notes`) or the Lab export (`minor,x_le,y_le,mount,notes`); repeatable. **The first plan is the reference** of all paired differences |
| `--plan-layout` | layout JSON whose `beacon` elements are the plan (`beaconMinor`, else order); repeatable |
| `--plan-id` | ids in the order of `--plan` then `--plan-layout`; default is the file stem (characters outside `[A-Za-z0-9_.-]` become `-`); ids must be unique |
| `--suite` | `default`, `quick` or a suite JSON file (`plan_eval/suites/*.json`, schema `indooro-plan-eval-suite/1`) |
| `--strategy` | strategy id of the replay binary, repeatable; default `trilateration` (plus `gridBayes` when the binary lists it) |
| `--seeds N` | first N seeds of the suite (a smaller sweep; leave-one-out is then skipped when its seeds are no longer part of it) |
| `--jobs N` | worker processes; results do not depend on N |
| `--no-replay` | geometry, rule coverage and model coverage only; the report says "coverage only; no estimator run" |
| `--rule`, `--rule-profile` | coverage rule file (default: the shared readiness rule `coverage-rule.json`, profile `market`) |
| `--replay-bin`, `--work`, `--verbose` | replay binary (default `$INDOORO_REPLAY_BIN`), work directory (default temporary), progress on stderr |

Exit codes: 0 done, 2 invalid input (message code such as `E_PLAN_OUTSIDE_LAYOUT`, `E_PLAN_DUPLICATE_ID`, `E_PLAN_DUPLICATE_PLAN_ID`,
`E_PLAN_HEADER`, `E_LAYOUT_UNREADABLE`), 3 generation or replay failure (the message names plan, scenario, world and seed).
**There is no pass/fail exit code**: the evaluation is advisory. A plan with fewer than 3 beacons is evaluated for coverage only
(warning `W_TOO_FEW_BEACONS`).

## Outputs

| file | content |
|---|---|
| `plan-report.json` | `indooro-plan-evaluation/1`, schema `plan_eval/schema/indooro-plan-evaluation-1.schema.json` (valid and invalid samples next to it) |
| `plan-report.md` | the same for people; starts with the label in German and English; ends with "Remaining field checks" and "Limits" |
| `plan-comparison.csv` | the comparison table; first line is a comment with the label |
| `hotspots.<plan>.<strategy>.svg` / `.json` | wrong-aisle map and grid |
| `model-coverage.<plan>.<world>.svg` / `.json` | model coverage map per world |

The files contain no wall-clock time and no absolute paths; identical inputs, suite and replay binary give byte-identical files.

## How to read it

**Rule coverage** is the planner's rule: the share of readiness-walkable cells with at least `minBeaconsPerCell` beacons within `radiusMeters` (8 m, 3 beacons;
the shared rule file). It reproduces `scripts/beacon-planner/fixtures/vectors.json` and equals the planner's own readiness check for the same plan. The
walkable cells here are the readiness rule's (only beacons and entrances do not block). **Model coverage** is a different physics: the share of walkable cells
(the spatial model's cells) whose summed audible probability `Phi((mu - sensitivity) / sigma_total) * (1 - loss_base)` over all beacons is at least the same
count; `mu` is the simulator's mean RSSI with shelf loss along the direct line and without random terms, per radio world. Both are shown side by side; they
need not agree. `beaconsPer100m2` uses the spatial model's walkable cells (1 cell = 1 m2).

**Walking evaluation.** Scenarios: `coverage-tour` (generated: every aisle centre line in nearest-neighbour order with shortest paths between, 1.0 m/s), `aisle-change` and
`pause` of the simulator's catalogue, under the worlds `nominal`, `pessimistic`, `optimistic` and `device-low` (nominal radio values, receiver 8 dB weaker). Walks
and seeds are identical for every plan, so differences between plans are paired. Per world the report gives the mean shares of epochs whose truth lies in an aisle:
`aisle-correct`, `wrong-aisle`, `undecided`, `failed`, plus the failure rate.

**Why the headline is the worst world.** The nominal world is the one the simulator's parameters were chosen around; a plan that only works there is a plan that
only works if the radio behaves as assumed. The headline is therefore the mean aisle-correct share of the **worst world** (the report names it), with a 95 percent
bootstrap interval over (scenario, seed) runs; nominal is one column among the others and never the headline.

**Hot spots.** Per 1 m cell with an aisle label: `n` evaluated epochs with the truth in the cell (all scenarios, worlds, seeds), `aisleCorrectShare`, `wrongAisleShare`,
`failedShare`. A cell with fewer than 10 epochs is `insufficient`: grey on the map, no share, never read as zero, not in the top lists. The map colours the wrong-aisle
share (light yellow 0, dark red 1); beacons are numbered by their minor. A hot spot is a cell with at least 10 epochs and a wrong-aisle share above 0.25 (provisional).

**Leave-one-beacon-out.** For each beacon (or, for plans with more than `looMaxBeacons` beacons, a deterministic subset: every k-th minor, `sampled = true`) the
`coverage-tour` is generated in the worlds `nominal` and `pessimistic` with that beacon dead from the start **while the declared configuration still lists it** (the
app does not know it is dead). `delta` is the change of mean aisle-correct against the intact plan on the same walks. `criticalBeacons` are those with a drop of at least
5.0 percentage points (provisional), `minAisleCorrect` is the lowest aisle-correct over all removed beacons.

**Comparison.** One row per plan and strategy: beacon count, density, rule and model coverage, the headline with its interval, nominal, wrong-aisle in the worst world, hot-spot
cell count, leave-one-out minimum and critical beacons. For every plan except the first, the paired difference of the headline to the reference (resampling the same runs
for both plans) with a bootstrap interval; an interval containing 0 is marked "not distinguishable". The table is sorted by the named key
(`aisleCorrectWorstWorld`, descending); this is a sort order, not a verdict, and the report never calls a plan recommended or best.

**Audit checks** (`audit.checks`): `blind-input` (no truth line reached the estimator; a failure aborts), `identical-walks`, `dead-but-declared`, `labels`, and
`world-mismatch` (whether the worlds `pessimistic` and `device-low` differ from each strategy's declared model defaults by the benchmark's margins; a world that
coincides with a default is reported as a warning because in it the estimator is matched on that parameter).

## Limits (also in every report)

Two-dimensional model (no mount height, ceiling versus shelf mounting not modelled); shelf loss is an assumption (the UJI fit of about 1 dB per crossed shelf is for library
stacks); the radio parameters are literature, external or assumption values (`docs/MODEL.md`), swept but not measured in this store; the walkers are scripted, not shoppers;
no interference, no moving carts, no crowd beyond the world files; CoreLocation `accuracy` and the 1 s aggregation are emulated; plans sharing beacon ids share random noise
streams at different positions (the paired intervals account for this only partly).

## Remaining field checks (also in every report)

1. Beacons heard at their planned places and identities verified by a commissioning walk.
2. Reference RSSI at 1 m and path-loss exponent measured on site (`docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md`).
3. TX power and advertising interval set per `BEACON_STANDARD.md` and read back.
4. Mounting height and shelf material checked at the listed hot spots.
5. A marker walk through every hot-spot aisle.
6. Power supply and mounting practicalities.

## Evidence envelope for staged readiness

`plan-report.json` carries `evidence` (`kind: "coverage-planned"`) for the stage `COVERAGE_PLANNED` of `add-staged-store-readiness`: origin and advisory flag, the label, `layoutSha256`,
`planSha256` per plan id, the generator (`indooro-sim-lab` and its version), `suiteSha256` and a scalar `summary` per plan (`beaconsPer100m2`, `ruleCoverage`,
`modelCoverageWorst`, `aisleCorrectWorstWorld`, `minAisleCorrectLoo`, the last two for the first strategy; `null` in `--no-replay` mode). There is **no** `passed`, `ok` or
`verdict` field and the schema forbids them: the stage rule is owned by the readiness change and may compare the scalars with thresholds it defines. A consumer detects
stale evidence by comparing `layoutSha256` and `planSha256` with the hashes of the current layout and plan (`indooro_sim.plan_eval.evidence.is_stale`). Report generation does not
depend on the readiness change.

## Relation to the planner and the Lab

The planner (`scripts/beacon-planner`) proposes positions with a radius rule; this command only reads its CSV. The Lab's placement simulation
(`tools/beacon-lab/src/planning/simulate.ts`) is a single-epoch Monte-Carlo without filtering and stays untouched. Neither the planner, the coverage rule values nor the
editor are changed by this command; proposing or optimising plans is out of scope.

## Runtime

Measured on a shared 4-core machine under load (load average about 15), `--jobs 2`, real `indooro-replay`, demo layout (40 x 60 m, 37 aisle segments), planner plan
(73 beacons) and a hand variant (one beacon moved by 3 m, one removed); recording about 5 s each (generation about 1 s, replay and metrics the rest):

| run | recordings | wall time |
|---|---|---|
| `quick`, 2 plans (leave-one-out sampled to 8 beacons) | 72 | 3 min 49 s |
| `default`, 2 plans (leave-one-out sampled to 40 beacons; 60 walking and 240 leave-one-out recordings per plan) | 558 | 19 min 32 s |
| `--no-replay`, 1 plan of 73 beacons (4 worlds) | 0 | about 7 s |

About 10 min per plan for `default` and about 2 min per plan for `quick` with 2 jobs; the budget (under 30 and 5 minutes per plan with 4 jobs) holds. The leave-one-out set is
about 86 percent of the `default` recordings. Numbers of the CI runner with 4 jobs are expected to be lower; they are provisional until measured there.
