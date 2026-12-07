# positioning-lab Specification

## Purpose
TBD - created by archiving change add-lab-aisle-correctness-metric. Update Purpose after archive.
## Requirements
### Requirement: Evaluation results report aisle correctness from positions only

When an aisle model is available for the campaign, `runPositioning` SHALL add an `aisle` object to the `EvaluationResult`. For every estimate with a truth position inside an aisle segment of the spatial model, the outcome SHALL be `correct` (estimate in the same aisle), `wrong` (estimate in another aisle), `undecided` (estimate outside every aisle) or `failed` (no estimate). The four shares SHALL always be reported together and sum to 1. The figure SHALL be computed from the truth position and the estimated position only; it SHALL NOT read or publish a spread, a confidence or an aisle probability.

#### Scenario: Estimate in the same aisle is correct

- **GIVEN** a layout with two parallel aisles A1 and A2 and a run whose truth is in A1 at 10 epochs
- **WHEN** the estimates of 8 epochs lie in A1, 1 in A2 and 1 outside every aisle
- **THEN** `aisle.all` has `epochs` 10, `correct` 8, `wrong` 1, `undecided` 1, `failed` 0
- **AND** `correctShare` is 0.8 and the four shares sum to 1

#### Scenario: A failed estimate counts in the denominator

- **GIVEN** the same run
- **WHEN** 2 of the 10 epochs have no estimate (`position` null) and 8 are in A1
- **THEN** `failed` is 2 and `correctShare` is 0.8, not 1.0

#### Scenario: Truth outside every aisle is reported but not counted

- **GIVEN** a run with 12 epochs with truth, 2 of them in an open area that belongs to no aisle
- **WHEN** the aisle figure is computed
- **THEN** `truthOutsideAisle` is 2 and `all.epochs` is 10

#### Scenario: Non-finite estimate does not crash

- **GIVEN** an estimate whose position has `x` NaN
- **WHEN** the aisle figure is computed
- **THEN** the epoch counts as `undecided` and no exception is thrown

### Requirement: Aisle segments come from the shared spatial model

The aisle model of the Lab SHALL be derived from the layout document with `deriveAisleModel` of `src/spatial/spatialModel.ts`. The Lab SHALL NOT contain a second aisle segmentation, a hand-written aisle table or a conversion from `FloorPlan` elements. The layout document SHALL be stored as `Campaign.layoutDocument` when a layout file is imported and SHALL be taken from `--layout` in the headless CLI.

#### Scenario: CLI derives the model from the layout file

- **GIVEN** a layout file with two aisles and a simulated recording with continuous truth
- **WHEN** the headless command runs with `--layout`
- **THEN** the results JSON has `results[0].aisle` with `model.aisleCount` 2

#### Scenario: Wrapped layout documents are accepted

- **GIVEN** a layout in the form `{"layout": {"gridSize": ..., "elements": [...]}}`
- **WHEN** the aisle model is derived
- **THEN** it equals the model of the unwrapped document

### Requirement: Walking epochs are reported separately from holds

The `aisle` object SHALL contain the figure for all epochs with truth (`all`) and for epochs outside marker holds (`walking`). Without holds both SHALL be equal.

#### Scenario: Hold epochs are excluded from the walking figure

- **GIVEN** a run with one marker hold of 5 epochs that are all wrong-aisle and 10 walking epochs that are all correct
- **WHEN** the aisle figure is computed
- **THEN** `walking.correctShare` is 1.0 and `all.correctShare` is 10/15

### Requirement: Missing layout or aisles gives no figure and says why

Without a layout document the result SHALL NOT contain an `aisle` key and results SHALL be identical to results before this change. A layout without aisle segments SHALL give `aisle` with zero epochs and null shares and the note "Layout enthält keine Gänge". If the layout scale is not 1 m per cell, a warning SHALL state that the aisle evaluation is on the cell grid.

#### Scenario: No layout document leaves results unchanged

- **GIVEN** the CLI golden recording evaluated without `--layout` (built-in demo plan)
- **WHEN** the results are written
- **THEN** the output has no `aisle` key and every other value equals the output before this change

#### Scenario: Layout without aisles

- **GIVEN** a layout whose shelves fill the grid so that no aisle segment exists
- **WHEN** a run is evaluated
- **THEN** `aisle.all.epochs` is 0, all shares are null and the note says the layout contains no aisles

#### Scenario: Scale other than one metre per cell

- **GIVEN** a campaign with `metersPerUnit` 0.5
- **WHEN** a run is evaluated with an aisle model
- **THEN** the warnings contain the cell-grid notice

### Requirement: Aisle figures carry origin and uncertainty, and set no threshold

Every display and export of the aisle figure SHALL show the origin of the run and the label "Lab-Näherung". `correctShare` SHALL be reported with a Wilson interval, and `exploratory` SHALL be true below 100 epochs in aisles. The Lab SHALL NOT show a pass or fail mark, a threshold or a gate for it. Figures computed on simulator or dataset truth SHALL NOT be called benchmark figures.

#### Scenario: Few epochs are exploratory

- **GIVEN** a run with 30 epochs with truth in aisles
- **WHEN** the figure is computed
- **THEN** `exploratory` is true and the report text says the figure is not reliable

#### Scenario: Simulated run is labelled

- **GIVEN** a run with origin `simulated` evaluated with a layout
- **WHEN** the Positioning page, the report and the CSV export are produced
- **THEN** each shows "SIMULIERT" and "Lab-Näherung" next to the aisle figure
- **AND** none shows a pass/fail mark

### Requirement: Aisle figure is visible in the Lab and the exports

The Positioning page, the Report model, the results CSV and JSON exports and the headless CLI output SHALL contain the aisle figure when the result has one, and SHALL NOT add empty columns or rows when it has none.

#### Scenario: Report table row

- **GIVEN** a result with an `aisle` object
- **WHEN** the report model is built
- **THEN** it has a row "Im richtigen Gang" with the share, the interval and the epoch count

#### Scenario: CSV without aisle keeps its columns

- **GIVEN** results without `aisle`
- **WHEN** the CSV export is produced
- **THEN** the header equals the header before this change

### Requirement: Lab test suite stays green under parallel machine load
The Lab unit and integration suite (`npm test` in `tools/beacon-lab`) SHALL pass when a second copy of the suite runs on the same machine at the same time. Every test that takes longer than 1000 ms when run alone SHALL declare its own timeout of about ten times that duration; the Vitest default and a global timeout raise SHALL NOT be the means of making it pass. A test that asserts a wall-clock limit SHALL scale that limit by a measured CPU load factor between 1 and 5 and SHALL keep the base limit as its meaning, so that a slowdown of one order of magnitude still fails the test. The change SHALL NOT alter what the affected tests assert about behaviour.

#### Scenario: Two suites run at the same time
- **GIVEN** an otherwise idle machine
- **WHEN** `npm run test:load` starts two `vitest run` processes of the Lab suite at the same time
- **THEN** both processes report zero failed tests

#### Scenario: Slow test declares its timeout
- **GIVEN** a test that needs more than 1000 ms alone
- **WHEN** the timeout audit script (`npm run test:slow`) runs
- **THEN** the test has an explicit timeout in its source and the script exits with code 0; a slow test without a timeout makes it exit non-zero and names the test

#### Scenario: Idle machine keeps the base limit
- **GIVEN** an idle machine where the calibration loop takes the reference time
- **WHEN** `perfBudgetMs(3000)` is called
- **THEN** it returns 3000

#### Scenario: Busy machine scales the limit within bounds
- **GIVEN** a calibration loop that takes three times the reference time
- **WHEN** `perfBudgetMs(2000)` is called
- **THEN** it returns 6000; for a calibration of twenty times the reference it returns 10000 (factor clamped at 5)

#### Scenario: Real regression still fails
- **GIVEN** a calibration at the reference time (factor 1) and a measured duration of ten times the alone duration of the 200k-row CSV import (about 19 000 ms)
- **WHEN** the duration is compared with `perfBudgetMs(3000)`
- **THEN** the comparison fails (19 000 is not below 3000)

#### Scenario: Slack never exceeds five times the base
- **GIVEN** any calibration result, including one hundred times the reference time
- **WHEN** `perfBudgetMs(base)` is called
- **THEN** it returns at most `5 * base`, and a calibration below the reference returns `base`

