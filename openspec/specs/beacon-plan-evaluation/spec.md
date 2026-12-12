# beacon-plan-evaluation Specification

## Purpose
Research tooling in `tools/sim-lab` (`simlab plan-eval`): compares beacon plans by rule coverage, model coverage and virtual shoppers walked through the real Swift estimators on simulated worlds, with hot spots and a leave-one-beacon-out test. Reports are model predictions labelled as such, never field evidence. The evidence envelope for staged readiness has no consumer yet.
## Requirements
### Requirement: Plans are read from planner CSV, Lab export or layout beacon elements and validated
`simlab plan-eval` SHALL accept one or more beacon plans as CSV with header `minor,x_m,y_m,mount,notes` (planner), CSV with header `minor,x_le,y_le,mount,notes` (Lab export, 1 layout unit = 1 m), or a layout JSON whose elements of type `beacon` give positions. It SHALL exit with code 2 and a message code for an unreadable layout or plan, a position outside `gridSize` (`E_PLAN_OUTSIDE_LAYOUT`), duplicate minors (`E_PLAN_DUPLICATE_ID`) or duplicate plan ids, SHALL accept positions on shelf elements, SHALL NOT modify the layout or plan files, and SHALL record the SHA-256 of the layout and of every plan in the report.

#### Scenario: Planner output
- **GIVEN** the demo layout and the `beacons-plan.csv` written by `scripts/beacon-planner/plan.py` for it
- **WHEN** `simlab plan-eval --layout default-layout.json --plan beacons-plan.csv --out OUT` runs
- **THEN** it exits with code 0 and `plan-report.json` lists every beacon position of the CSV

#### Scenario: Beacon outside the layout
- **GIVEN** a plan with a beacon at x = 55 in a layout of width 40
- **WHEN** the command runs
- **THEN** it exits with code 2 and prints `E_PLAN_OUTSIDE_LAYOUT` with the minor

#### Scenario: Input files unchanged
- **WHEN** the command finishes
- **THEN** the SHA-256 of the layout and plan files equals the value before the run

### Requirement: Coverage by the planner rule matches the planner and readiness vectors
For each plan the evaluation SHALL report `beaconCount`, `beaconsPer100m2` (beacons per 100 m2 of walkable area, 1 cell = 1 m2) and `ruleCoverage`, the share of walkable cells with at least `minBeaconsPerCell` beacons within `radiusMeters`, with both parameters read from `coverage-rule.json` (or `--rule`). The `ruleCoverage` implementation SHALL reproduce `expected` for every entry of `scripts/beacon-planner/fixtures/vectors.json`.

#### Scenario: Vector conformance
- **WHEN** the test runs every entry of `vectors.json`
- **THEN** the computed counts and shares equal the `expected` values

#### Scenario: Density figure
- **GIVEN** a layout with 1000 walkable cells and a plan with 12 beacons
- **WHEN** the evaluation runs
- **THEN** `beaconsPer100m2` is 1.2

### Requirement: Model coverage is reported per world next to rule coverage
The evaluation SHALL report `modelCoverage` per world, the share of walkable cells for which the sum over beacons of the audible probability `Phi((mu - sensitivity) / sigma_total) * (1 - loss_base)` is at least `minBeaconsPerCell`, with `mu` the mean RSSI of the simulator model including shelf loss along the direct line and `sigma_total = sqrt(sigma_shadow^2 + sigma_fast^2)`, and SHALL write the per-cell values as a map. Rule coverage and model coverage SHALL be shown side by side.

#### Scenario: Single beacon
- **GIVEN** one beacon in an empty 10 x 10 layout and `minBeaconsPerCell = 1`
- **WHEN** model coverage is computed for the nominal world
- **THEN** the cell nearest to the beacon has a sum of probabilities above 0.8 and the cell farthest from it has a sum below the nearest cell's, with the values matching a hand calculation within 1e-6

#### Scenario: Pessimistic world covers less
- **WHEN** model coverage is computed for `nominal` and `pessimistic`
- **THEN** the `pessimistic` share is not greater than the `nominal` share

### Requirement: Walking evaluation uses the real strategies on identical walks under swept worlds
Unless `--no-replay` is given, the evaluation SHALL generate the walking scenarios of the suite (`coverage-tour` through every aisle segment, `aisle-change`, `pause`) for every world (`nominal`, `pessimistic`, `optimistic`, `device-low`) and seed, SHALL use identical walks and seeds for every plan, SHALL run every selected strategy through the benchmark's replay adapter on truth-stripped copies, and SHALL report per plan and strategy the mean aisle-correct, wrong-aisle and failure shares per world. The headline value SHALL be the worst world's mean aisle-correct; the nominal value SHALL be shown as one column and never as the headline.

#### Scenario: Worst world is the headline
- **GIVEN** per-world aisle-correct means 0.82 (nominal), 0.64 (pessimistic), 0.88 (optimistic), 0.70 (device-low)
- **WHEN** the report is generated
- **THEN** the headline aisle-correct is 0.64 and is labelled "worst world: pessimistic"

#### Scenario: Same walks for all plans
- **GIVEN** two plans evaluated in one run
- **WHEN** the truth tracks of scenario `coverage-tour`, world `nominal`, seed 1 are compared
- **THEN** they are identical for both plans

#### Scenario: Blind input
- **WHEN** the replay stub records its input lines
- **THEN** it saw no `truth` line and the report's audit check `blind-input` is true

### Requirement: Wrong-aisle hot spots are mapped with a minimum-sample rule
For every plan and strategy the evaluation SHALL compute, per 1 m cell whose aisle label is above 0, the number of evaluated epochs with truth in that cell (`n`), `aisleCorrectShare`, `wrongAisleShare` and `failedShare` over all scenarios, worlds and seeds, SHALL mark cells with `n < 10` as insufficient and not as zero, SHALL write the grid as JSON and as a deterministic SVG map with the label in its footer, and SHALL list the ten cells and the aisle segments with the highest `wrongAisleShare` among cells with `n >= 10`.

#### Scenario: Insufficient cell
- **GIVEN** a cell with 4 evaluated epochs, 2 of them wrong-aisle
- **WHEN** the hot-spot grid is written
- **THEN** the cell has `insufficient = true`, no share value is drawn in red and the cell is not in the top-ten list

#### Scenario: Hot-spot ordering
- **GIVEN** cells with `wrongAisleShare` 0.6 (n = 30), 0.5 (n = 12), 0.9 (n = 5)
- **WHEN** the top-ten list is built
- **THEN** the list starts with the 0.6 cell, then the 0.5 cell, and does not contain the 0.9 cell

#### Scenario: Deterministic map
- **WHEN** the same evaluation runs twice
- **THEN** the SVG files are byte-identical

### Requirement: Robustness is measured by leave-one-beacon-out with dead beacons the app still expects
For every beacon of a plan (or a deterministic subset when the plan has more than `looMaxBeacons` beacons, recorded as `sampled = true`) the evaluation SHALL generate the `coverage-tour` in worlds `nominal` and `pessimistic` with that beacon dead from the start while the declared configuration still lists it, SHALL report the change of mean aisle-correct against the intact plan on the same walks, SHALL name the worst beacon and the critical beacons (drop of at least the suite's `criticalDropPp`, provisional 5.0 percentage points), and SHALL report `minAisleCorrect` over all removed beacons.

#### Scenario: Dead but declared
- **WHEN** a leave-one-out recording is generated for beacon `P07`
- **THEN** it contains no `measurement` line for `P07` and the replay layout still contains `P07`

#### Scenario: Critical beacon
- **GIVEN** a stub result in which removing beacon `P03` lowers mean aisle-correct by 8 percentage points and removing every other beacon by less than 2
- **WHEN** the robustness table is built
- **THEN** `P03` is the worst beacon and the only critical beacon

#### Scenario: Sampling flag
- **GIVEN** a plan with 60 beacons and `looMaxBeacons = 40`
- **WHEN** the robustness part runs
- **THEN** at most 40 beacons are evaluated, chosen deterministically, and `sampled` is true

### Requirement: Plans are compared with intervals and without a recommendation
When several plans are evaluated the report SHALL contain a comparison table with, per plan and strategy, beacon count, beacons per 100 m2, rule coverage, model coverage (nominal and pessimistic), headline worst-world aisle-correct with a 95 percent bootstrap interval, nominal aisle-correct, worst-world wrong-aisle, hot-spot cell count, `minAisleCorrect` and critical beacon count; SHALL show for each plan except the first (the reference) the paired difference of the headline metric to the reference with a bootstrap interval; SHALL mark differences whose interval contains 0 as "not distinguishable"; SHALL name the sort key of the table; and SHALL NOT contain the words "recommended" or "best" as a verdict.

#### Scenario: Not distinguishable
- **GIVEN** two plans whose paired difference interval is [-0.02, 0.03]
- **WHEN** the comparison is written
- **THEN** the row of the second plan shows "not distinguishable"

#### Scenario: No verdict wording
- **WHEN** the test searches `plan-report.md` and the table CSV
- **THEN** neither contains the words "recommended" or "best"

### Requirement: Every output is labelled as a model prediction and lists the remaining field checks
`plan-report.json` SHALL contain `origin: "simulated"`, `advisory: true`, `label: "Modellprognose, keine Messung"` and `labelEn: "SIMULATED: model prediction, not a measurement"`; `plan-report.md`, `plan-comparison.csv` (comment line or column) and every SVG SHALL carry the German label; the report SHALL contain the section "Remaining field checks" with the fixed items (beacons heard at their places and identities verified by a commissioning walk; reference RSSI at 1 m and exponent measured on site; TX power and advertising interval set and read back; mounting height and shelf material checked at the listed hot spots; marker walk through every hot-spot aisle; power and mounting practicalities) and the section "Limits" naming at least: two-dimensional model without mount height, shelf loss is an assumption, radio parameters not measured in this store, scripted walkers, emulated CoreLocation `accuracy`.

#### Scenario: Labels present
- **WHEN** a full evaluation completes
- **THEN** the JSON fields, the first lines of the Markdown, the CSV and the footer of every SVG contain the label

#### Scenario: Field checks section
- **WHEN** the Markdown report is read
- **THEN** it contains the heading "Remaining field checks" with at least the six listed items and the heading "Limits"

### Requirement: The report carries an evidence envelope for staged readiness without a verdict
`plan-report.json` SHALL contain `evidence` with `kind: "coverage-planned"`, `origin: "simulated"`, `advisory: true`, the label, `layoutSha256`, `planSha256` per plan id, the generator name and version, `suiteSha256` and a scalar `summary` per plan (`beaconsPer100m2`, `ruleCoverage`, `modelCoverageWorst`, `aisleCorrectWorstWorld`, `minAisleCorrectLoo`). It SHALL NOT contain a pass/fail field, SHALL NOT contain the term "field-verified", and a consumer SHALL be able to detect stale evidence by comparing the hashes with the current layout and plan.

> **Status 2026-12-12 — NOT WIRED:** `simlab plan-eval` writes the `evidence` block (`tools/sim-lab/indooro_sim/plan_eval/evidence.py`), but no backend or admin code reads it (no `COVERAGE_PLANNED` consumer; only admin-ui test fixtures contain `coverage-planned`). Tracked: add-staged-store-readiness.

#### Scenario: No verdict field
- **WHEN** the report schema test validates the envelope
- **THEN** the schema forbids additional properties named `passed`, `ok` or `verdict`

#### Scenario: Stale detection
- **GIVEN** a layout edited after the report was written
- **WHEN** its SHA-256 is compared with `evidence.layoutSha256`
- **THEN** they differ

### Requirement: Report files are schema-valid and deterministic
The report SHALL conform to `tools/sim-lab/plan_eval/schema/indooro-plan-evaluation-1.schema.json` (valid and invalid samples under the same directory), SHALL contain no wall-clock timestamps or absolute paths, and identical inputs, suite and replay binary SHALL produce byte-identical `plan-report.json`, `plan-comparison.csv` and SVG files.

#### Scenario: Schema samples
- **WHEN** the test validates all valid and invalid samples
- **THEN** valid samples pass and invalid samples fail

#### Scenario: Rerun
- **WHEN** the evaluation runs twice with the stub replay binary
- **THEN** all output files are byte-identical

### Requirement: Modes and failures are explicit
`--no-replay` SHALL produce only geometry, rule coverage and model coverage with the label and the limits, and SHALL state "coverage only; no estimator run" in the report. A plan with fewer than 3 beacons SHALL be evaluated for coverage only with the warning `W_TOO_FEW_BEACONS`. A generation or replay failure SHALL stop the run with exit code 3 naming plan, scenario, world and seed. The `quick` suite SHALL contain only the scenario `coverage-tour`, the worlds `nominal` and `pessimistic` and 2 seeds.

#### Scenario: Coverage only
- **WHEN** `simlab plan-eval ... --no-replay` runs without a replay binary
- **THEN** it exits with code 0, the report contains no walking results and contains the text "coverage only; no estimator run"

#### Scenario: Replay failure
- **GIVEN** a replay stub that exits with code 1 for plan `B`, scenario `pause`, world `nominal`, seed 2
- **WHEN** the full evaluation runs
- **THEN** it exits with code 3 and the message names exactly that combination

