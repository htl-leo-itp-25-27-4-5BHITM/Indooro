# beacon-placement-optimization Specification

## Purpose
Research tooling in `tools/sim-lab` (`simlab plan-optimize`): proposes positions for a given number of beacons by a model-only start plan and a search with the real strategies on reserved simulated runs. The output is a labelled simulated proposal, not a recommendation and not a purchase decision; no placement was verified in a real store.
## Requirements
### Requirement: Inputs, budget and fixed beacons are validated
The command `simlab plan-optimize` SHALL take a layout JSON and one or more positive integer budgets (at most 200), SHALL read an optional baseline plan and an optional plan of fixed beacons in the planner CSV format (header `minor,x_m,y_m,mount,notes`) or the Lab export format (`minor,x_le,y_le,mount,notes`), SHALL treat the budget as the total number of beacons including fixed ones, and SHALL exit with code 2 and a named error for invalid input. It SHALL NOT write to the layout, the plan files or any backend.

#### Scenario: Budget below the number of fixed beacons
- **GIVEN** a fixed plan with 8 beacons
- **WHEN** the command runs with `--budget 6`
- **THEN** it exits with code 2 and reports `E_BUDGET_BELOW_FIXED`
- **AND** no output file is written

#### Scenario: Position outside the layout
- **GIVEN** a baseline plan with a beacon at x = 55 in a layout whose `gridSize` width is 40
- **WHEN** the command runs
- **THEN** it exits with code 2 and reports `E_PLAN_OUTSIDE_LAYOUT` naming the minor

#### Scenario: Inputs are not modified
- **GIVEN** a layout file and a baseline plan
- **WHEN** the command completes
- **THEN** the SHA-256 of both files is unchanged and the output directory holds the only new files

#### Scenario: Default baseline from the planner
- **GIVEN** no `--baseline-plan`
- **WHEN** the command runs on the demo layout
- **THEN** the baseline is the result of the planner with the rule defaults and the report shows its beacon count next to the budget

### Requirement: Proposed positions come from the planner's admissible mounting positions
Every beacon of a proposal that is not a fixed beacon SHALL be a candidate position produced by the planner's candidate generation (`scripts/beacon-planner/candidates.py`: shelf tops, walls, checkout tops, with the planner's exclusions) or, when that module cannot be loaded, a row of the file given with `--candidates-csv`. The command SHALL record the candidate source, count and hash, SHALL report `E_NO_CANDIDATES` (exit 2) when neither source exists, and SHALL NOT modify the planner.

#### Scenario: Every proposed beacon is a candidate
- **GIVEN** the demo layout and budget 20
- **WHEN** the command completes
- **THEN** every beacon in `beacons-proposal.csv` has a `candidateId` in `plan-proposal.json` that exists in the candidate list, and its `mount` equals the candidate's mount

#### Scenario: Planner module unavailable
- **GIVEN** the planner directory cannot be loaded and no `--candidates-csv` is given
- **WHEN** the command runs
- **THEN** it exits with code 2 and reports `E_NO_CANDIDATES`

#### Scenario: Planner candidate list changes
- **GIVEN** the conformance test that pins the candidate count and the first rows for `default-layout.json`
- **WHEN** the planner's candidate rules change
- **THEN** the test fails and names the changed count or row

### Requirement: Stage 1 builds a start plan from a model-only surrogate
The command SHALL compute, per design world, the expected audible probability of every candidate at every walkable cell with the simulator's mean-RSSI model (random terms off, shelf loss included), SHALL score a plan by the share of cells covered by at least `minBeaconsPerCell` expected audible beacons with a penalty for cells that fail the planner's HDOP limit, and SHALL derive two start plans for the budget (`surrogate-greedy` and `baseline-fitted`) deterministically. With `--no-replay` it SHALL stop after this stage and label the proposal "model coverage only; no estimator run".

#### Scenario: Greedy start plan prefers the candidate that covers more cells
- **GIVEN** a hand-built layout with two candidates, one in a dead-end corner and one in the centre of a corridor, and budget 1
- **WHEN** stage 1 runs
- **THEN** the `surrogate-greedy` plan contains the centre candidate

#### Scenario: Baseline fitted to a smaller budget
- **GIVEN** a baseline plan with 30 beacons and budget 20
- **WHEN** the `baseline-fitted` start plan is built
- **THEN** it has 20 beacons, each snapped to a candidate, and the 10 removed beacons are those with the smallest surrogate loss

#### Scenario: No estimator run
- **GIVEN** `--no-replay`
- **WHEN** the command completes
- **THEN** the report states "model coverage only; no estimator run", contains no aisle-correct figures and does not require the replay binary

### Requirement: Stage 2 searches with the real strategies on reserved design runs
Unless `--no-replay` is given, the command SHALL score candidate plans by the mean aisle-correct rate (EP-09 four-way partition) of the selected strategies over a design suite of scenarios, worlds and seeds identical for every plan, SHALL use first-improvement local search that moves one non-fixed beacon to a nearby unused candidate and accepts a move only when the paired gain is at least `minGainPp` and its bootstrap interval lower bound is above 0, and SHALL stop when a pass accepts nothing, when `--max-evals` is reached or when `--time-limit-min` elapses. The design seeds SHALL be 3001 to 3999 and SHALL be disjoint from the benchmark tuning and scoring seeds, the sensitivity seeds and the plan-evaluation seeds and from the seeds of the held-out suite (`E_SEED_OVERLAP`, exit 2).

#### Scenario: Move accepted only above the minimum gain
- **GIVEN** a stub objective in which a move improves the mean aisle-correct by 0.2 percentage points and `minGainPp` is 0.5
- **WHEN** the search evaluates that move
- **THEN** the move is not accepted and appears in `search-trace.csv` with `accepted = false`

#### Scenario: Stop at the evaluation limit
- **GIVEN** `--max-evals 10` and a stub objective that always offers an improvement
- **WHEN** the search runs
- **THEN** exactly 10 evaluations are made, the best plan so far is written and `complete` is false

#### Scenario: Convergence
- **GIVEN** a stub objective with no improving move
- **WHEN** one full pass finishes
- **THEN** the search stops, `converged` is true and the proposal equals the start plan

#### Scenario: Seed overlap is rejected
- **GIVEN** a suite file whose design seeds include 1001
- **WHEN** the command loads it
- **THEN** it exits with code 2 and reports `E_SEED_OVERLAP`

#### Scenario: Same walks for every plan
- **GIVEN** two candidate plans evaluated in one search
- **WHEN** their recordings are generated
- **THEN** scenario, world and seed lists are identical and the beacons present in both plans at the same id produce identical packet streams

### Requirement: The proposal is compared with reference plans on held-out runs
For every budget the command SHALL evaluate the proposal, the baseline plan and a uniform-grid plan with the same number of beacons on the design runs and on the held-out runs of the plan-evaluation suite (other seeds, other worlds, other scenarios; the `default` plan-evaluation suite includes `device-low`, the `quick` design suite uses the reduced `quick` plan-evaluation suite, and the report lists the held-out scenarios, worlds and seeds), SHALL report the worst-world aisle-correct headline with a bootstrap interval and the paired differences of the proposal to the baseline and to the uniform grid, SHALL mark a difference whose interval contains 0 as "not distinguishable", and SHALL set `overfitSuspected` when the held-out gain is below `overfitFraction` times a positive design gain.

#### Scenario: Gain on design runs does not carry over
- **GIVEN** a design gain of 4.0 percentage points and a held-out gain of 1.0 percentage point with `overfitFraction` 0.5
- **WHEN** the report is written
- **THEN** `overfitSuspected` is true and the Markdown states it next to both figures

#### Scenario: Not distinguishable from the even grid
- **GIVEN** a held-out paired difference to the uniform grid whose interval contains 0
- **WHEN** the report is written
- **THEN** the report states that the proposal is not distinguishable from a uniform grid with the same number of beacons and sets `notDistinguishableFromUniformGrid`

#### Scenario: Uniform grid has the budget count
- **GIVEN** budget 20 on the demo layout
- **WHEN** the uniform-grid reference is built
- **THEN** it has exactly 20 beacons

### Requirement: Several budgets give a table and never a recommendation
When several budgets are given the command SHALL search each budget independently, SHALL write `budget-curve.csv` with beacons, beacons per 100 m2 of walkable area, design score and held-out headline with interval for the proposal, the baseline and the uniform grid, and SHALL NOT contain a recommended budget, a cost, a price, a hardware model or a break-even statement. The Markdown SHALL state that the number of beacons to buy is a decision of the team.

#### Scenario: Two budgets
- **GIVEN** `--budget 16 24`
- **WHEN** the command completes
- **THEN** `budget-curve.csv` has one row per budget and plan, the best plan of budget 16 was not used as start for budget 24, and no output file contains the whole words "empfohlen", "recommended", "best", "Preis", "price" or "cost" (case-insensitive)

#### Scenario: Monotonic table is not interpreted
- **GIVEN** held-out headline values that rise with the budget
- **WHEN** the report is written
- **THEN** it lists the values and the sort key and does not name a knee or an optimal budget

### Requirement: Every output is labelled as a simulated proposal and lists the remaining field checks
Every output file SHALL carry the label "Modellvorschlag, keine Messung, keine Kaufentscheidung" (JSON `label`, Markdown first line, SVG footer text, CSV `notes` column starting with "Vorschlag (simuliert)"), the JSON SHALL contain `origin: "simulated"`, `advisory: true` and `proposal: true`, SHALL list the fixed remaining field checks of the plan evaluation and the limits of the model, and SHALL NOT contain a pass or fail field, a recommendation field or a readiness-evidence envelope.

#### Scenario: Label in every format
- **GIVEN** a completed run
- **WHEN** the output directory is scanned
- **THEN** the JSON, the Markdown, the SVG and every CSV row of `beacons-proposal.csv` carry the label text or the `notes` prefix

#### Scenario: Not usable as readiness evidence
- **GIVEN** `plan-proposal.json`
- **WHEN** it is validated against `indooro-plan-proposal-1.schema.json`
- **THEN** the schema rejects documents that contain `passed`, `recommended` or `evidence`

#### Scenario: Remaining field checks present
- **GIVEN** a completed run
- **WHEN** the report is read
- **THEN** `remainingFieldChecks` is non-empty and includes the commissioning walk and the check of mounting height and shelf material

### Requirement: The proposal file is usable by the existing tools and deterministic
`beacons-proposal.csv` (with several budgets one file `beacons-proposal-N.csv` and one map `proposal-map-N.svg` per budget) SHALL use the planner header `minor,x_m,y_m,mount,notes`, SHALL number minors from 1 in `(y, x)` order after the minors of fixed beacons, and SHALL be accepted unchanged by `simlab plan-eval` and by the planner's CSV reader. Identical inputs, options and replay binary SHALL produce byte-identical output files, and a generation or replay failure SHALL stop the run with exit code 3 naming plan, scenario, world and seed.

#### Scenario: Proposal can be evaluated
- **GIVEN** a completed run
- **WHEN** `simlab plan-eval --layout L.json --plan beacons-proposal.csv --no-replay` runs
- **THEN** it exits with code 0

#### Scenario: Byte-identical rerun
- **GIVEN** two runs with the same layout, budget, suite, seed and stub replay binary
- **WHEN** the output directories are compared
- **THEN** every file is identical

#### Scenario: Replay failure
- **GIVEN** a replay binary that exits with an error for one recording
- **WHEN** the search evaluates a plan
- **THEN** the command exits with code 3 and names the plan, scenario, world and seed of that recording

