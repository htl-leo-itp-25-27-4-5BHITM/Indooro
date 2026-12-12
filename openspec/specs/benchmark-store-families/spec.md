# benchmark-store-families Specification

## Purpose
Research tooling in `tools/sim-lab` (suite `store-families` in `tools/sim-lab/benchmark/corpus.json`): committed generated store families (8 layouts from the synthetic store generator) used as a held-out scoring suite of the positioning benchmark. Layouts and results are synthetic and simulated; the suite runs on the nightly and labelled benchmark job, not on every pull request.
## Requirements
### Requirement: Generated store families are committed corpus data that reproduce byte for byte
The benchmark corpus SHALL contain a suite `store-families` whose layouts are generated stores produced by `simlab storegen family`, committed under `tools/sim-lab/benchmark/corpus/` together with their generator manifests, a family manifest and one beacon plan per layout produced by `scripts/beacon-planner/plan.py`. `simlab benchmark corpus verify-families` SHALL regenerate these files into a temporary directory and SHALL fail with exit code 5 when any committed byte differs. `simlab benchmark corpus build-families` SHALL NOT overwrite existing files without `--force`. Every layout SHALL carry the synthetic label of its manifest.

#### Scenario: Reproduction
- **GIVEN** the committed families and an unchanged generator and archetype set
- **WHEN** `verify-families` runs twice
- **THEN** both runs exit 0

#### Scenario: Archetype file changed
- **GIVEN** one value of an archetype file is edited without rebuilding the corpus
- **WHEN** `verify-families` runs
- **THEN** it exits 5 and names the first differing file

#### Scenario: No silent overwrite
- **GIVEN** committed family files
- **WHEN** `build-families` runs without `--force`
- **THEN** it exits 2 and changes no file

#### Scenario: Planner target not reached
- **GIVEN** a layout for which the planner exits with 2 (target not reached)
- **WHEN** `build-families` runs
- **THEN** the plan is written, the family manifest records `planTargetReached: false` with the printed coverage, and the build continues

### Requirement: The store-families suite is held out from tuning by structure
Every layout of `store-families` SHALL have a layout id different from every layout of the `tuning` and `scoring` suites, SHALL have an EP-58 fingerprint distance of at least the family minimum distance from every `tuning` layout and from every other `scoring` layout, and SHALL use simulation seeds that no `tuning` run uses. `simlab benchmark audit --suite store-families` SHALL record these facts as the check `store-family-held-out` in `audit.checks[]`, and a candidate store below the distance SHALL be skipped with the reason `NEAR_EXISTING` in the family manifest.

#### Scenario: Shared layout id
- **GIVEN** a `store-families` layout with the id `testroom`
- **WHEN** the audit runs
- **THEN** `store-family-held-out.passed` is false and names the id

#### Scenario: Too close to a tuning layout
- **GIVEN** a generated `supermarket` store whose fingerprint distance to `demo-supermarket` is below the minimum
- **WHEN** `build-families` selects stores
- **THEN** the store is skipped with `NEAR_EXISTING` and the nearest distance is recorded

#### Scenario: Shared seed
- **GIVEN** the seed 5 appears in `tuning` and in `store-families`
- **WHEN** the audit runs
- **THEN** the check fails and lists the seed

### Requirement: Scenario applicability is explicit
`corpus.json` SHALL list, per layout of the suite, the scenarios that do not apply, each with a reason code `NO_CROSS_AISLE`, `FEWER_THAN_TWO_AISLES` or `NOT_GENERATABLE` and a note. `build-families` SHALL generate every (layout, scenario) pair with the nominal world and seed 1, SHALL fail on a generation error that has no listed exclusion, SHALL reject an exclusion whose reason contradicts the layout, and SHALL skip a layout with fewer than 11 applicable scenarios (reason `TOO_FEW_SCENARIOS`). Results SHALL contain only cells that exist; exclusions SHALL be listed by the audit and the report.

#### Scenario: Unexplained generation failure
- **GIVEN** the scenario `aisle-change` fails to generate on a layout without an exclusion entry
- **WHEN** `build-families` runs
- **THEN** it exits 3 and names the layout and the scenario

#### Scenario: Contradicting reason
- **GIVEN** an exclusion `NO_CROSS_AISLE` for a layout whose manifest shows two cross aisles
- **WHEN** `build-families` runs
- **THEN** it exits 3 and names the contradiction

#### Scenario: Too few scenarios
- **GIVEN** a layout with 10 applicable scenarios
- **WHEN** `build-families` runs
- **THEN** the layout is skipped with `TOO_FEW_SCENARIOS` and recorded in the family manifest

### Requirement: Adding the suite leaves the existing suites unchanged
The sections of `corpus.json` for `smoke`, `tuning` and `scoring` SHALL be identical before and after the suite is added, and the baseline revision that follows SHALL state in its `changeReason` that the new suite was added and that the aggregates of `smoke` and `scoring` did not change beyond the float tolerance of EP-09.

#### Scenario: Edited existing section
- **GIVEN** the `scoring` section of `corpus.json` has a changed seed list
- **WHEN** the corpus test runs
- **THEN** it fails and names the section

#### Scenario: Baseline after the edit
- **GIVEN** `corpus.json` with the new suite and the old `baseline.json`
- **WHEN** `simlab benchmark check` runs
- **THEN** it exits 5 (corpus hash differs) until a new baseline revision with a reason is committed

### Requirement: Results are reported per archetype and gated like the scoring suite
For the suite `store-families` the report SHALL contain a table per archetype with the aggregate of the stores of that archetype (stores as strata, seeds within), the number of stores and seeds, the four aisle shares together, the calibration counts and the worst store, SHALL mark a stratum with fewer than two stores as exploratory, and SHALL print a headline "worst archetype" per gated metric next to the headline of the scenario families. The regression rule of `regression-rule.json` SHALL apply to the per-(strategy, scenario) aggregates of the suite with the same tolerances as for `scoring`, and a stratum of one store SHALL NOT be gated. Every result and report SHALL carry the origin `simulated` and the benchmark label.

#### Scenario: Two archetypes in the report
- **GIVEN** a result with stores of the archetypes `convenience` and `supermarket`
- **WHEN** `simlab benchmark report` runs
- **THEN** the report has one row group per archetype with store count, seed count and the worst store, and the headline names the worst archetype

#### Scenario: Single-store stratum
- **GIVEN** an archetype with one store in the suite
- **WHEN** the regression check runs
- **THEN** that stratum is reported as exploratory and does not cause exit 4

#### Scenario: Regression in the suite
- **GIVEN** a baseline for `store-families` and a result whose `aisleCorrect` for one strategy and scenario drops by more than the tolerance
- **WHEN** `simlab benchmark check` runs
- **THEN** it exits 4 and names the strategy, scenario and metric

### Requirement: The suite runs with the scoring schedule, not on every pull request
The continuous integration job that runs the `scoring` suite SHALL also run `store-families` on the same triggers (schedule, manual dispatch, label `run-benchmark`) and SHALL upload its result as a separate artefact. The pull request gate SHALL NOT run `store-families`.

#### Scenario: Pull request without label
- **GIVEN** a pull request without the label `run-benchmark`
- **WHEN** the workflow runs
- **THEN** only the smoke suite runs

