## Context

Verified state (worktree base `origin/eng/integration` `c08bcd7b`):

- `tools/sim-lab/indooro_sim/` today holds `signal.py` (`SignalParams` with `p1m_dbm`, `path_loss_n`, `sigma_shadow_db`, `sigma_fast_db`, `adv_interval_s`, `loss_base`, `sensitivity_dbm`, `ranging_period_s`, `with_()`), `layout.py` (`plan_beacons_grid(grid, spacing_m, mount)`), `walker.py`, `estimators.py`, `metrics.py`, and `experiments/{sprint_beacon_signal,uji_library}.py`. There is no CLI, no test, no study format. The CLI `simlab`, scenario files, world files, the parameter registry and the recording writer arrive with `add-simulation-lab-core` (EP-08); the blind runner, metric core, bootstrap and replay adapter arrive with `add-positioning-benchmark-harness` (EP-09). Both exist today only as OpenSpec changes in `openspec/changes/`. Names used below are the ones those designs fix (EP-08 D1, D2, D4, D7, D8, D11; EP-09 D1 to D8); task 0 re-checks them against the merged code.
- EP-08 D7: a scenario has `beacons: {plan: "grid"|"csv"|"layout", spacingM?|path?}`, `declared: {measuredPowerDeltaDb?}`, `world: {<SignalParams overrides>}`, `device`. EP-08 D4: the declared measured power of a beacon defaults to `round(p1m_world)`; `declared.measuredPowerDeltaDb` shifts it without changing the radio.
- EP-08 D5: random streams are keyed by (seed, name, beacon id), so adding or removing a beacon does not change the draws of the others, and changing one world value does not change the walker. This gives common random numbers across levels of a sweep, which makes paired differences to the base level meaningful.
- EP-09 D2 reserves seeds 1 to 10 for `tuning` and 1001 to 1010 for `scoring`; EP-09 D9 check 4 forbids shared seeds between those suites. EP-09 D4 defines the metrics and `compute_run_metrics`; D6 defines the bootstrap (2000 resamples, `bootstrapSeed`, 95 percent, `exploratory` when n < 10) and paired differences; D8 forbids mixing origins.
- The research notes name the parameters that matter and their evidence class: `p1m_dbm` is class LIT with unknown installed TX power, `adv_interval_s` and `loss_base` are ASM, `sigma_shadow_db` LIT+EXT, `sigma_fast_db` EXT (`research/beacon-signal/PARAMETERS.md`). The datasheet curve quoted there (TX -12 dBm gives about -66 to -68 dBm at 1 m, 0 dBm about -56 to -59) is roughly one dB of RSSI per dB of TX power, which justifies the 1:1 mapping in D2.
- The prototype sweeps (`experiments/sprint_beacon_signal.py`) use their own metric function and Python estimators; their numbers in `RESULTS.md` stay as history and are not re-labelled by this change.

## Goals / Non-Goals

Goals:
- A command that, from a committed study file, runs one-factor and two-factor sweeps through the same blind pipeline as the benchmark and writes a result, a Markdown report and CSV, all labelled simulated.
- Rank factors by effect size on the primary metrics, with uncertainty, so the team sees which hardware or placement question matters most before measuring.
- Make misreading hard: reserved seeds, no baseline writes, explicit "sensitivity study" wording, range-of-validity statement per factor.

Non-Goals:
- Accuracy targets, tuning or default-strategy decisions (AD-1, AD-2).
- Variance-based global sensitivity analysis. OAT and pair grids show local response around a stated base point and one interaction at a time; they do not apportion variance.
- New physics. The sweep only varies inputs the simulator already has (AD-6: no ray tracing).
- Regression gating in CI (EP-61) or HTML reports (EP-62).

## Decisions

### D1 Package layout and CLI
`tools/sim-lab/indooro_sim/sensitivity/{study,factors,design,radio_metrics,runner,aggregate,report}.py`; data in `tools/sim-lab/studies/*.json`, schema `tools/sim-lab/studies/schema/indooro-sensitivity-study-1.schema.json` and `indooro-sensitivity-result-1.schema.json`, samples under `studies/schema/samples/{valid,invalid}/`. CLI, added as one group in `indooro_sim/cli.py`:

- `simlab sensitivity list`: ids and one-line descriptions of the committed studies.
- `simlab sensitivity validate STUDY.json`: schema, factor registry, budget, seed range; exit 0 or 2.
- `simlab sensitivity run STUDY.json --out DIR [--replay-bin PATH] [--no-replay] [--strategy ID ...] [--jobs N] [--max-runs N] [--keep-going]`: writes `result.json`, `levels.csv`, `run.json` (timing, host, binary; the only file with wall-clock data).
- `simlab sensitivity report DIR [--out report.md]`: writes the Markdown report from `result.json`.

Exit codes: 0 ok; 2 invalid input (study, unknown factor or strategy, budget exceeded, seeds outside the reserved range, mixed origins, missing replay binary without `--no-replay`); 3 a generation or replay run failed (names recording and level; `--keep-going` continues and still exits 3).

### D2 Factor registry (each factor is a function from a level to scenario overrides)
`factors.py` defines `FACTORS: dict[str, Factor]` with `id`, `unit`, `kind` (`world` | `plan` | `declared`), `apply(scenario, level, variant) -> scenario`, `validRange` (hard limits that make the model meaningful), `registryRef` (key of the EP-08 parameter registry, so `describe params` and the factor stay linked) and `evidenceClass` copied from the registry at run time (never retyped here).

| factor id | what it changes | mapping | hard range |
|---|---|---|---|
| `beaconSpacingM` | beacon density | scenario `beacons = {plan: "grid", spacingM: level}` and the report adds beacons per 100 m2 from the plan actually produced | 3.0 to 20.0 |
| `txPowerShiftDb` | transmit power relative to the base world | `world.p1m_dbm = base.p1m_dbm + level`; variant `follows` (default): declared measured power follows (EP-08 default `round(p1m_world)`); variant `stale`: `declared.measuredPowerDeltaDb["*"] = -level`, so the declared value stays at the base value | -20 to +10 dB |
| `advIntervalS` | advertising interval | `world.adv_interval_s = level` | 0.1 to 2.0 s |
| `sigmaShadowDb` | slow shadowing std | `world.sigma_shadow_db = level` | 0 to 12 dB |
| `sigmaFastDb` | per-packet fading std | `world.sigma_fast_db = level` | 0 to 8 dB |

The mapping of TX power to `p1m_dbm` at 1 dB per dB is an assumption stated in the report (class `assumption`, basis: datasheet curve in PARAMETERS.md); a real beacon's output at 1 m can differ, and this is exactly why the `stale` variant exists (a mis-declared measured power is the more likely real mistake). `sigma_shadow_db` and `sigma_fast_db` are separate factors because the first is correlated in space and the second is independent per packet; a combined "noise" factor would hide which one hurts the aisle decision. Adding a factor later is one registry entry plus a test; unknown factor ids in a study are errors.

Beacon density produces a different plan, not a different number of draws: with EP-08 D5 streams keyed by beacon id, beacons that exist at two spacings do not share ids (ids are index-based) so noise is not common across spacings. The report therefore marks `beaconSpacingM` paired differences as "not common random numbers" and uses independent bootstrap for that factor (D6).

### D3 Study file `indooro-sensitivity-study/1`
`{schema, id, description, base: {layouts: [builtin:...|file], scenarios: [catalogue ids], world: "nominal"|"pessimistic"|"optimistic"|<file>, device: {...}?}, seeds: [int], strategies: [id], factors: [{id, levels: [number], baseLevel: number, variant?: string}], design: {kind: "oat"} | {kind: "grid", factors: [id, id]}, thresholds?: [{metric, op, value}], notes}`. Unknown keys are errors.
- `baseLevel` is the level of the base point; it must appear in `levels`. For OAT, each factor is varied while the others sit at the base world; the base point is run once and shared by all factors of the study (so the table shows the same base row everywhere).
- `grid` takes exactly two factors and the full product of their levels; more than two factors is an error with a message pointing to OAT (a full factorial over four to five factors with 5 levels, 10 seeds, 2 layouts and 4 scenarios is 125000+ runs; it also invites reading interactions that 10 seeds cannot resolve).
- At least 3 and at most 9 levels per factor; levels strictly increasing; all inside `validRange`.
- Seeds: 1 to 30 values, all in the reserved range 2001 to 2999; fewer than 10 make every cell `exploratory` (D6); committed studies use 10. Tuning and scoring use 1 to 10 and 1001 to 1010 (EP-09 D2). A seed outside the range is exit 2. This keeps study results from contaminating a scoring decision and lets anybody exceed 10 seeds without touching other suites.
- Layouts: one or more; a study with one layout carries `layoutCount: 1` into the result and the report repeats AD-6's wording that it is a sensitivity study only. Committed studies use the two tuning layouts `builtin:demo-supermarket` and `builtin:testroom` (EP-09 D2), not the held-out generated layouts, so a sensitivity look never consumes the held-out layouts.
- Scenarios: any subset of the 13 catalogue ids; committed studies use `standing`, `straight`, `aisle-change`, `pause` (steady-state aisle decision, jitter, an aisle switch, and standing windows inside a walk). Scenario deviations (`beacons-dead`, `misplaced-beacon`, ...) are not mixed into sensitivity sweeps: they would confound the factor. Fault tolerance belongs to the benchmark and to EP-17.
- `thresholds` (optional): rules like `{metric: "aisleCorrect", op: ">=", value: 0.9}` used only to report the first level at which a rule stops holding. They are descriptive; the committed studies carry none, because AD-1 sets targets only after a first baseline.

### D4 Run expansion and budget
`design.py` expands a study to a list of `Point = (factorValues, layout, scenario, seed)`; run count = points x strategies is not multiplied (strategies share one recording). Recordings are generated once per point; each strategy is replayed on the blind copy (EP-09 D3 `strip_for_estimator`). The expansion is deterministic and sorted by (factor id, level, layout, scenario, seed). `--max-runs` (default 2000) counts recordings. Committed `overview.json`: 5 factors x up to 5 levels (base shared) = at most 21 points x 2 layouts x 4 scenarios x 10 seeds = 1680 recordings, inside the budget; the real number is measured in task 5.3 and recorded in `docs/SENSITIVITY.md`.

### D5 Metrics per point
Positioning metrics: call EP-09 `compute_run_metrics` unchanged and keep `aisleCorrect`, `wrongAisle`, `aisleUndecided`, `aisleFailed` (always together), `failureRate`, `p90`, `jumpRate`, `timeToFirstFix`, `noFix`. Nothing is re-defined here; if EP-09 changes a definition this change follows.
Radio-only metrics, computed by `radio_metrics.py` from the recording's `measurement` lines and the truth track, no estimator involved: per epoch of the EP-09 epoch grid (1 s, after warm-up) the number of distinct beacons with a measurement in the freshness window (`freshnessSeconds` from the corpus, default 2.0), reduced per run to `heardMedian`, `heard3Share` (share of epochs with at least 3) and `heardZeroShare`. These three explain the positioning curves (a drop in aisle-correct rate that coincides with `heard3Share` falling is a coverage effect, not an estimator effect) and are the only metrics available with `--no-replay`. They do not depend on declared measured power or on the strategy.

### D6 Aggregation and uncertainty
Cell = (factor, level, variant, strategy, metric); replication unit = seed, pooled across layouts and scenarios with equal weight per (layout, scenario) cell as in EP-09 D6. Report mean, standard deviation, min, max, `n`, 95 percent percentile bootstrap interval over seeds (2000 resamples, generator seeded by the study's `bootstrapSeed`, default 20261205). Paired difference of each level to the base level per (layout, scenario, seed); for `beaconSpacingM` independent bootstrap (D2). `exploratory = true` when `n < 10`. Per factor:
- `rangeEffect(metric)` = max minus min of the level means.
- `monotone(metric)` = `increasing` | `decreasing` | `non-monotone` | `flat`, where flat means every level mean is inside the base interval; `non-monotone` is reported as measured and not smoothed.
- Ranking table: factors ordered by `rangeEffect(wrongAisle)`, ties by `rangeEffect(aisleCorrect)`. The range effect depends on the chosen level ranges (a factor looks important when its range is wide), so the table prints the range next to the effect and the report says so; it is never printed without the ranges.

### D7 Result, labels, report
Result `indooro-sensitivity-result/1`: `schema`, `origin: "simulated"`, `label`, `kind: "sensitivity-study"`, `study {id, sha256}`, `corpus {version, sha256}` (hash of the study, base world, layouts and scenario files via the EP-09 hash function), `simlab {version}`, `replay {binary, version}|null`, `layoutCount`, `seeds`, `factors[] {id, unit, base, levels[], variant, evidenceClass, assumptionNote, points[] {level, metrics{metric: {mean, sd, min, max, n, ci95[2]}}, radio{...}, pairedToBase{metric: {mean, ci95[2]}}|null}, rangeEffect, monotone}`, `ranking[]`, `grid[]` (for pair grids: cells with the same metric structure), `warnings[]`. No wall-clock time in `result.json` (equal inputs give equal bytes); timing is in `run.json`. Label text: "SIMULATED sensitivity study: model prediction on synthetic recordings, not a measurement of the real system or of a real store." Report layout: banner with label and the sentence "Local response around the base point, not a forecast."; study identity and hashes; base world listing with evidence class of every parameter that is varied; per factor a table (level, beacons per 100 m2 where relevant, the four aisle shares together, failure rate, P90, `heard3Share`) with intervals and a plain text direction statement; ranking table with ranges; pair grid as a table (no colour-only encoding); exploratory cells; warnings. CSV `levels.csv` repeats the label in a leading `#` comment line and has one row per (factor, level, strategy).
The result also records, per factor, whether any level equals the estimator default of a strategy listed in `benchmark/estimator-defaults.json` (EP-09 D9) and prints that as an informational note. This is not a gate: a sweep must cross the default to be useful. It only makes visible where the estimator is "tuned" to the swept value.

### D8 Isolation from the benchmark gate
The `sensitivity` modules import `indooro_sim.bench` read-only and never import `bench.regression` or `bench.baseline`; a test greps the package for those imports and a second test runs a study with `baseline.json` made read-only. Results carry `kind: "sensitivity-study"`; `simlab benchmark check` rejects such a file (exit 2) because its schema id differs. Mixing origins: the runner reads the `origin` of every generated recording and refuses (exit 2) when it is not `simulated`; `external` or `measured` recordings are not supported here.

### D9 Determinism and errors
Same study, package version, pinned numpy and replay binary give byte-identical `result.json`. Points are processed in a process pool and sorted before aggregation. Errors: invalid study (exit 2, the message lists every violation, not only the first); a generation error such as `E_WALK_NOT_WALKABLE` at an extreme spacing is a run failure (exit 3 naming factor, level, layout, scenario, seed), except that a spacing that leaves a region with no beacon is valid and shows up as `heardZeroShare`. A replay crash on one recording is exit 3 naming strategy and recording.

## Risks / Trade-offs

- OAT misses interactions, and local effects around a base point need not hold elsewhere. Mitigation: pair grid for the one interaction the team already suspects (density x TX power), the base point is printed, the report says "local response". Global methods are an open question.
- Range-dependent ranking: a wide range makes a factor look dominant. Mitigation: ranges printed next to effects; committed ranges come from the registry `low`/`high` of EP-08 and are justified in `docs/SENSITIVITY.md`.
- The TX power mapping is an assumption (1 dB per dB). Mitigation: label, `assumptionNote` in the result, `stale` variant, listed under TD-5 as hardware fact still unknown.
- Circularity: simulator and estimator share a model family (AD-2 amendment). A sensitivity curve shows the response of the estimator to the simulator's physics, not to the building. Mitigation: label, held-out-free but separate seeds, and the statement in the report that the study cannot be used to set targets.
- EP-25 (merged) kept the `SignalParams` names (`channel/README.md`, "Name mapping of legacy parameters"); a later rename is still possible. Mitigation: only `factors.py` knows parameter names; a test checks every factor's `registryRef` against `simlab describe params --format json`, so a rename fails loudly.
- Run time: up to about 1700 recordings per overview study. Mitigation: `--jobs`, `--max-runs`, nightly or on-demand only; no CI job in this change.

## Migration Plan

Additive. Nothing existing is edited except one new group in `indooro_sim/cli.py` and one paragraph in `tools/sim-lab/README.md`. Rollback: delete `indooro_sim/sensitivity/`, `studies/`, the CLI group and `docs/SENSITIVITY.md`. The prototype experiments and `RESULTS.md` stay unchanged.

## Test Strategy

- Linux cloud (all of it): unit tests for the factor registry (mapping to overrides, ranges, `registryRef` check), study validation (every invalid sample, seed range, budget, level order), design expansion (counts, determinism, shared base point), radio metrics on hand-made recordings, aggregation (bootstrap reproducibility, paired differences, monotonicity classification, ranking), result schema, report banner and label, isolation tests (D8). Integration tests run a tiny study (3 levels, 2 seeds, one layout, scenario `standing`) with the EP-09 stub replay and with `--no-replay`. One optional test runs the real `indooro-replay` when `INDOORO_REPLAY_BIN` is set.
- Plausibility tests on the simulator itself (no Swift): `heard3Share` is non-increasing as `beaconSpacingM` grows and as `txPowerShiftDb` falls, on the `demo-supermarket` layout with 5 seeds; `heardZeroShare` is at least 0.9 at the lowest TX power in the range (task 5.2). These are model self-checks, not claims about stores.
- macOS/Xcode and devices: none.

## Definition of Done

- `simlab sensitivity validate` passes for all committed studies; `simlab sensitivity run studies/density.json --no-replay` and with the stub replay finish and produce a result valid against the schema, a report with the banner and label, and CSV.
- Isolation, labelling, seed-range and budget requirements have tests; `pytest tools/sim-lab/tests -q` is green without Swift.
- `docs/SENSITIVITY.md` states factors, ranges, mapping assumptions, how to read the report and what it does not show.
- `npx -y @fission-ai/openspec@1.3.1 validate add-simulation-sensitivity-studies --strict` passes.

## Open Questions

- Should a later change add a global method (Morris screening or Sobol indices) once the first benchmark baseline exists? Needs a statistician's view on 10 to 30 seeds per point; not decided here.
- Is 1 dB of `p1m_dbm` per dB of TX power acceptable, or should the registry hold a measured TX-to-RSSI table once the team measures the pilot beacons (TD-5)? Until then the `stale` variant is the guard.
- Which thresholds, if any, should the committed studies carry once AD-1 targets exist? None now.
- Should the advertising interval also change the packet-loss model (collisions grow with shorter intervals)? The simulator has only `loss_base`; the study shows the effect of the interval through averaging and freshness only, and says so in the report.
- Which EP-17 world names should the density study re-use if both are run on the same layout? Non-blocking; both read world files by name.
