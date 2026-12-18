# benchmark-html-report Specification

## Purpose
Research tooling in `tools/sim-lab/indooro_sim/bench/htmlreport` (`simlab benchmark html`): renders one benchmark result file as a self-contained, script-free HTML report. Every figure carries the origin of its data; simulated results are labelled as model predictions, not measurements.
## Requirements
### Requirement: A command renders one benchmark result as a self-contained HTML report
`simlab benchmark html --result FILE --out FILE.html` SHALL validate the result against the `indooro-benchmark-result/1` schema and SHALL write one HTML file that contains its own CSS and inline SVG, no script, no external resource and no embedded timestamp, so that equal inputs give byte-identical output. Invalid input SHALL give exit code 2 and no output file.

#### Scenario: Valid result
- **GIVEN** a committed stub result of origin `simulated`
- **WHEN** the command runs twice
- **THEN** it exits with code 0 and both output files are byte-identical

#### Scenario: Self-contained
- **WHEN** a report is generated
- **THEN** the file contains no `<script`, no `http://`, no `https://` and no `<img`

#### Scenario: Unknown schema
- **GIVEN** a result whose `schema` is `indooro-benchmark-result/2`
- **WHEN** the command runs
- **THEN** it exits with code 2 and names the schema value

#### Scenario: Input text is escaped
- **GIVEN** a result whose strategy id is `<b>x</b>"`
- **WHEN** the report is generated
- **THEN** the id appears only in escaped form in text, attributes and SVG

### Requirement: Every figure and table carries the data origin
Every `<figure>`, `<svg>` and `<table>` in the report SHALL carry the origin of the result as the attribute `data-origin`, and every SVG SHALL contain a visible text element with the origin, the first 8 hexadecimal characters of the corpus hash and the suite, so that an exported or copied figure keeps its label. The builders for figures and tables SHALL refuse to emit an element without a provenance value. The report SHALL generate its text for `simulated`, `external` and `measured` from one table and SHALL NOT combine results of different origins.

#### Scenario: Simulated figure keeps its label
- **GIVEN** a report generated from a `simulated` result
- **WHEN** one SVG is cut out of the file
- **THEN** it contains the text "SIMULATED", the corpus hash prefix and the suite name

#### Scenario: Builder without provenance
- **WHEN** the figure builder is called without a provenance value
- **THEN** it raises `MissingProvenance` and no markup is produced

#### Scenario: Self-check fails on a stripped label
- **GIVEN** generated HTML in which one `data-origin` attribute is removed
- **WHEN** `check_provenance` runs on it
- **THEN** it reports that element and the command (when it detects this) exits with code 3 without writing the file

#### Scenario: Mixed origins
- **GIVEN** a result with top-level origin `simulated` and one run marked `external`
- **WHEN** the command runs
- **THEN** it exits with code 2 and the message contains "mixed origins"

#### Scenario: External result
- **GIVEN** a result of origin `external` with a dataset name
- **WHEN** the report is generated
- **THEN** the banner says "EXTERNAL" with the dataset name and the word "SIMULATED" appears nowhere in the file

### Requirement: The report shows the primary metrics completely and without verdicts
The report SHALL begin with a banner that states the origin text, the audit status, the suite, the corpus version and hash and the replay binary identity, SHALL show the four aisle shares (`aisleCorrect`, `wrongAisle`, `aisleUndecided`, `aisleFailed`) together wherever one of them is shown, SHALL show the number of seeds with every interval, SHALL list exploratory cells, and SHALL NOT contain a pass or fail statement, a target or a baseline comparison.

#### Scenario: Four shares together
- **GIVEN** a result with two strategies
- **WHEN** the headline figure and its table are generated
- **THEN** each strategy and family row lists all four shares and the number of seeds

#### Scenario: Failed audit stays visible
- **GIVEN** a result whose `audit.checks` contains a failed check `held-out`
- **WHEN** the report is generated
- **THEN** the banner contains "AUDIT FAILED" and "held-out", and the command still exits with code 0

#### Scenario: Smoke suite
- **GIVEN** a result of suite `smoke`
- **WHEN** the report is generated
- **THEN** the banner contains "smoke suite: not a score"

#### Scenario: No verdict wording
- **WHEN** any report is generated
- **THEN** the text contains the sentence "It contains no pass or fail verdict" and does not contain the words "PASS" or "REGRESSION"

### Requirement: Error distribution and zone figures come from kept replay files and are cross-checked
With `--replay-dir`, the report SHALL compute pooled error CDFs per strategy and error per zone (truth aisle segment id, 0 as open area, one panel per layout) from the per-epoch records of `compute_run_metrics`, SHALL draw a zone with fewer than 30 epochs as insufficient data and never as zero, SHALL state the number of failed epochs not contained in a CDF, and SHALL verify that the recomputed run metrics, rounded to six decimals like the result file, equal the values in the result within 1e-9, otherwise exit with code 2 naming the run. Without `--replay-dir` the report SHALL show percentile markers with intervals (no connecting line) and a notice that the CDF and the zone view need `--keep-replay` files.

#### Scenario: CDF from kept runs
- **GIVEN** a stub result and the kept replay directory of the same run
- **WHEN** the report is generated with `--replay-dir`
- **THEN** it contains one CDF curve per strategy and the pooled epoch count in the table below it

#### Scenario: Zone with little data
- **GIVEN** a zone with 12 epochs
- **WHEN** the zone figure is generated
- **THEN** that zone is marked "insufficient data (n=12)" in figure and table

#### Scenario: Inconsistent replay files
- **GIVEN** a replay directory whose recording yields a different `wrongAisle` than the result for the same run
- **WHEN** the command runs
- **THEN** it exits with code 2 and names the run id

#### Scenario: No replay directory
- **WHEN** the command runs without `--replay-dir`
- **THEN** the report contains percentile markers for P50, P75, P90 and P95, no CDF curve and the notice naming `--keep-replay`

### Requirement: Figures are readable without colour and every figure has its data table
Every figure SHALL use distinct markers or hatch patterns in addition to colour, SHALL be followed by a table with the plotted values, and SHALL carry a text alternative (`aria-label` and `<title>`). A difference whose interval contains zero SHALL be described in the table as "no clear difference".

#### Scenario: Table beside figure
- **WHEN** a report with N figures is generated
- **THEN** it contains at least N tables, each directly after its figure and with the same `data-origin`

#### Scenario: Interval contains zero
- **GIVEN** a paired difference of 0.01 with interval [-0.02, 0.04]
- **WHEN** the difference table is generated
- **THEN** the row says "no clear difference" and the marker is drawn hollow

