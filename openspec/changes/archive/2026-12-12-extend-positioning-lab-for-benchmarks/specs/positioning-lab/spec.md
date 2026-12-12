## ADDED Requirements

### Requirement: The Lab displays the complete benchmark aisle partition and calibration
The Lab SHALL display all four aisle shares together, along with aisle reliability, expected calibration error and spread-radius coverage with sample counts. It SHALL display pooled-epoch percentiles and run-level intervals from the benchmark result.

#### Scenario: A run contains failures and cross-aisle estimates
- **GIVEN** a benchmark result with nonzero failed and undecided shares
- **WHEN** the result is opened in the Lab
- **THEN** the view shows correct, wrong, undecided and failed shares together

### Requirement: Provenance of loaded data is visible on every page and in every export
The Lab SHALL show a non-dismissible provenance bar on every route, including the start page and the benchmark section, listing the origin of all loaded data from the single origin table (measured, external with dataset name, simulated, legacy synthetic, unknown for recordings without a declared origin), and SHALL show "keine Daten geladen" when nothing is loaded. Every table of metrics, chart, report page and export SHALL carry the origin text of its data (HTML text, CSV column `origin`, JSON field `origin`). Aggregates SHALL NOT pool data of different origins.

#### Scenario: Simulated data on the benchmark page
- **GIVEN** a benchmark result with origin `simulated` is loaded
- **WHEN** the page `#/benchmark/compare` is shown
- **THEN** the provenance bar contains "SIMULIERT" and the result's label text, and every metric row shows its origin

#### Scenario: External data
- **GIVEN** a recording with origin `external` and dataset "uji-ble-db"
- **WHEN** any campaign page showing its metrics is opened
- **THEN** the bar shows "EXTERN: uji-ble-db" and the report export contains the dataset citation

#### Scenario: Mixed origins
- **GIVEN** a measured run and a simulated run in one campaign
- **WHEN** the statistics page is opened
- **THEN** each origin appears with its own badge and no aggregate combines the two

#### Scenario: Every origin has a label
- **WHEN** the unit test enumerates all values of the origin type
- **THEN** each has a non-empty label and title in the origin table

### Requirement: Benchmark result files can be imported and are validated
The Lab SHALL import `indooro-benchmark-result/1` files, SHALL validate them with the issue codes `benchmark-json`, `benchmark-schema`, `benchmark-version` and `benchmark-origin-missing`, SHALL reject a result without `origin` or with an unsupported major version, and SHALL accept and reject exactly the files that the benchmark's `schema/samples/valid` and `schema/samples/invalid` directories label as valid and invalid.

#### Scenario: Valid sample
- **WHEN** a valid sample file is imported
- **THEN** the import succeeds, the overview shows suite, corpus version and hash, simulator version, replay binary identity and the audit table

#### Scenario: Missing origin
- **GIVEN** a result file without the field `origin`
- **WHEN** it is imported
- **THEN** the import fails with the code `benchmark-origin-missing` and nothing is added to the state

#### Scenario: Newer major version
- **GIVEN** a file with schema `indooro-benchmark-result/2`
- **WHEN** it is imported
- **THEN** the import fails with the code `benchmark-version` and the message names the supported version

### Requirement: Estimators are compared from the benchmark file with uncertainty and audit status
The benchmark comparison page SHALL display, for a chosen scenario family and scenario, the strategies of the loaded result with mean, 95 percent interval and number of seeds for every gated metric, SHALL mark cells flagged exploratory, SHALL display the paired difference between two chosen strategies when the file contains it, SHALL display the audit checks and warnings of the file, and SHALL label benchmark strategies "iOS-Kern (Swift)" and the Lab's own algorithms "Lab-Näherung". The page SHALL display numbers from the file without recomputing statistics.

#### Scenario: Interval shown
- **GIVEN** a result with two strategies and 10 seeds in a cell
- **WHEN** the comparison page is opened for that cell
- **THEN** each metric shows its mean, its interval and n = 10 for both strategies

#### Scenario: Exploratory cell
- **GIVEN** a cell with 4 seeds flagged exploratory
- **WHEN** it is shown
- **THEN** a visible "explorativ" marker is attached to its values

#### Scenario: Role statement
- **WHEN** the comparison page is opened
- **THEN** it shows the text "Lab-Algorithmen sind Näherungen und nicht Grundlage von Entscheidungen; Entscheidungen beruhen auf dem Benchmark."

### Requirement: Position comparison files with several strategies can be inspected per run
The Lab SHALL import `indooro-position-comparison/2` (and keep importing `/1`) with any number of strategies, SHALL take truth from the file or from the paired recording and layout, SHALL reject a pair whose recording SHA-256 differs from the one named in the file, SHALL show error over time per strategy with failures as gaps, and SHALL show the recording's `source` (scenario and seed, or dataset citation).

#### Scenario: Three strategies, error over time
- **GIVEN** a comparison file with three strategies and a paired recording
- **WHEN** the run page is opened
- **THEN** the chart contains one line per strategy, gaps where the estimate is null, and the truth speed as a band

#### Scenario: Mismatched recording
- **GIVEN** a comparison file whose `recordingSha256` equals neither the SHA-256 of the loaded recording nor the SHA-256 of its blind copy (truth lines removed and simulator `source` values replaced as the benchmark harness does before replay)
- **WHEN** both are imported as a pair
- **THEN** the pairing is refused with an error naming both hashes

#### Scenario: Kept benchmark run
- **GIVEN** a run kept by `simlab benchmark run --keep-replay` whose comparison file names the hash of the blind copy
- **WHEN** it is imported together with the kept recording
- **THEN** the pairing is accepted and the truth of the recording is used

#### Scenario: Version 1 file
- **WHEN** `samples/synthetic-position-comparison.json` is imported
- **THEN** it still imports and shows its two methods

### Requirement: Aisle metrics use the shared spatial model and the benchmark metric definitions
The Lab SHALL compute aisle-correct, wrong-aisle, undecided and failed shares, along-aisle and cross-aisle error, jump rate, standing jitter and time to first fix for a run using the aisle segmentation of the TypeScript implementation of `spatial-store-model` and SHALL reproduce the expected values of `tools/sim-lab/benchmark/vectors/metrics/*.json`. The Lab SHALL NOT contain its own aisle segmentation algorithm. The aisle view SHALL show a confusion table of truth aisle by estimated aisle and the floor plan with wrong-aisle epochs marked.

#### Scenario: Vector conformance
- **WHEN** the Vitest suite runs every metric vector
- **THEN** all expected values are reproduced within 1e-9 for rates and 1e-6 m for distances

#### Scenario: Aisle confusion
- **GIVEN** a run with 10 epochs in aisle 3 of which 2 are estimated in aisle 4
- **WHEN** the aisle view is opened
- **THEN** the confusion table shows 2 in the cell (truth 3, estimate 4) and the map marks those 2 epochs

#### Scenario: No second algorithm
- **WHEN** the test scans `tools/beacon-lab/src` for the aisle segmentation function name used by the spatial runner
- **THEN** it is defined only in the spatial module and imported elsewhere

### Requirement: Replay can show an estimator's belief when a debug stream is loaded
The Replay page SHALL offer the layer "Belief" with the cell probabilities and the aisle posterior at the replay time only when an `indooro-estimator-debug/1` file whose `recordingSha256` matches the run is loaded, and SHALL otherwise state "Keine Debug-Daten geladen" without error.

#### Scenario: Debug file loaded
- **GIVEN** a run and a matching debug stream sample
- **WHEN** the replay time is moved to an epoch present in the stream
- **THEN** the belief layer shows the cells of that epoch and the aisle posterior sums to at most 1

#### Scenario: No debug file
- **WHEN** the Replay page opens without a debug file
- **THEN** the layer control is disabled and the text "Keine Debug-Daten geladen" is shown

### Requirement: Lab algorithms stay approximations and are described as such
The Lab SHALL NOT add or change estimator algorithms in this change, `docs/ALGORITHMS.md` SHALL begin with a paragraph stating that Lab algorithms are principle-level approximations that are not the iOS implementation and are not a basis for decisions, and the Lab's algorithm comparison page title SHALL contain "Lab-Näherung".

#### Scenario: Documentation role paragraph
- **WHEN** the documentation test reads `docs/ALGORITHMS.md`
- **THEN** the first section contains the text "nicht Grundlage von Entscheidungen" and a link to the benchmark documentation

### Requirement: Package scripts refer to existing files and documentation does not hard-code test counts
Every script in `tools/beacon-lab/package.json` that names a file below `scripts/` SHALL refer to an existing file, the script `generate:samples` SHALL NOT exist unless its file exists, and `docs/TESTING.md` SHALL describe the test commands without stating numeric test or file counts.

#### Scenario: Dead script removed
- **WHEN** `src/data/packageScripts.test.ts` runs
- **THEN** it passes and `package.json` contains no `generate:samples`

#### Scenario: Counts removed
- **WHEN** `docs/TESTING.md` is searched for the pattern `[0-9]+ Tests`
- **THEN** there is no match

### Requirement: Schema and vector changes of the benchmark trigger the Lab tests
The workflow `.github/workflows/beacon-lab.yaml` SHALL list `tools/sim-lab/benchmark/schema/**` and `tools/sim-lab/benchmark/vectors/**` in the path filters of both the pull request and push triggers.

#### Scenario: Vector change
- **GIVEN** a pull request changing only `tools/sim-lab/benchmark/vectors/metrics/jump.json`
- **WHEN** the trigger paths are evaluated
- **THEN** the Positioning Lab workflow runs
