## Why

Beacon placement is modelled twice with different physics and neither model reaches the quality the product is judged on (audit 02 section 5): the Python planner `scripts/beacon-planner` selects positions with a radius rule (8 m, at least 3 beacons per cell, HDOP at most 2.5, shared rule file `backend/indooro_server/src/main/resources/readiness/coverage-rule.json`), and the Lab's placement simulation (`tools/beacon-lab/src/planning/simulate.ts`) runs a single-epoch Monte-Carlo with i.i.d. noise and no filtering. Neither says what AD-1 asks: how often does a customer standing or walking in an aisle see the right aisle, where are the wrong-aisle spots, and what happens when a beacon fails. The radius rule is also unvalidated against any signal data.

With the simulator (`add-simulation-lab-core`) and the benchmark runner that executes the real Swift estimators (`add-positioning-benchmark-harness`), a plan can be evaluated by walking virtual shoppers through the store under varied radio worlds. The team and the store contact then get a comparison of candidate plans before drilling or mounting anything. Because the result is a model prediction, it must be labelled as such and must not be confused with a field verification (AD-9, AD-11: simulated coverage is never shown as field-verified).

## What Changes

- New CLI `simlab plan-eval --layout L.json --plan P.csv [--plan Q.csv ...]` (inputs: the planner's `beacons-plan.csv` with columns `minor,x_m,y_m,mount,notes`, the Lab's export with `x_le,y_le`, or a layout JSON with beacon elements from the editor).
- Per plan: beacons per 100 m2 of walkable area; coverage by the planner rule (same rule file) and by the signal model; aisle-correct and wrong-aisle rates from walking scenarios under a sweep of radio worlds (nominal, pessimistic, optimistic, low device gain), using the real strategies through the benchmark runner; wrong-aisle hot-spot map (SVG and JSON grid); leave-one-beacon-out robustness with dead beacons while the app still expects them; comparison table with paired differences.
- Output `plan-report.json` (`indooro-plan-evaluation/1`, JSON Schema), `plan-report.md`, SVG maps and `plan-comparison.csv`; always `origin: simulated`, `advisory: true`, label "Modellprognose, keine Messung", and a fixed section "Remaining field checks".
- An evidence envelope inside the report (layout and plan hashes, generator identity, scalar summary, no pass/fail verdict) that `add-staged-store-readiness` can attach as evidence for the stage `COVERAGE_PLANNED`; report generation is independent of the readiness integration check.

## Capabilities

### New Capabilities
- `beacon-plan-evaluation`: plan inputs, metrics, world sweeps, hot spots, robustness, comparison, report format, labelling and evidence envelope.

### Modified Capabilities
- none. `beacon-placement-planning` (planner and editor overlay) is unchanged; its CSV is only read.

## Impact

- New: `tools/sim-lab/indooro_sim/plan_eval/*`, `tools/sim-lab/plan_eval/suites/*.json`, `tools/sim-lab/plan_eval/schema/*`, tests with small fixtures, `tools/sim-lab/docs/PLAN_EVALUATION.md`; `simlab` gets the subcommand `plan-eval`. No change to the planner, backend, admin UI or Lab.
- Depends on `add-simulation-lab-core` (signal model, walkers, worlds, recording writer), `add-positioning-benchmark-harness` (runner, replay adapter, metrics, corpus loader, anti-circularity checks), `define-spatial-store-model` (walkable cells and aisle segments), and transitively on `port-navigation-core-to-linux` and `add-positioning-strategy-interface` for the replay binary. Interface only to `add-staged-store-readiness` (EP-16, stage `COVERAGE_PLANNED`) and `add-store-commissioning-walk` (EP-18, the field check that follows).
- Cloud class 1 (Linux, replay binary from the CI container). The model-only mode (`--no-replay`) needs no Swift.
- Out of scope: proposing or optimising plans (the planner does that), changing coverage rules or thresholds, a UI in the editor or the Lab, backend storage or API for the evidence, mount-height modelling (the model is two-dimensional), any claim of real accuracy.
- Coordination: reuses benchmark modules read-only; `indooro_sim/cli.py` gains one subcommand (merge conflict risk with `add-positioning-benchmark-harness`, which adds `benchmark`); the evidence field names must be agreed with `add-staged-store-readiness` before both merge.
