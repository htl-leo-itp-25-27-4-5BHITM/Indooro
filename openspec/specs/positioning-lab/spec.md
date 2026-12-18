# positioning-lab Specification

## Purpose
Research tooling in `tools/beacon-lab` (React/Vite browser app with IndexedDB, plus the headless CLI `npm run cli -- evaluate`): imports recordings, checks and calibrates RSSI data, and evaluates positioning with its own TypeScript algorithms, which are independent approximations and not ports of the iOS pipeline, so numeric parity with the app is neither intended nor tested. It also shows benchmark results of `tools/sim-lab`. No product component uses it. It has not evaluated any real-hardware measurement yet; synthetic, simulated and external data must stay labelled with their origin.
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

### Requirement: Lab runs locally and persists campaigns in the browser
The Positioning Lab (`tools/beacon-lab`) SHALL run as a static browser application without a backend, authentication or network access to the Indooro system at runtime. It SHALL persist measurement campaigns, their runs and saved evaluation results in the browser's IndexedDB database `indooro-positioning-lab`, and data SHALL leave the browser only through an export that the user triggers. A campaign SHALL hold metadata (store, device, conditions), a floor plan, beacons and a path-loss model, and SHALL be exportable and re-importable as a JSON campaign bundle that contains the raw runs. A campaign bundle that is malformed or has an unsupported schema or version SHALL be rejected with an error code and SHALL NOT create a campaign.

#### Scenario: Campaign survives a reload
- **GIVEN** a campaign with two imported runs was saved
- **WHEN** the browser tab is closed and the lab is opened again in the same browser
- **THEN** the campaign list shows the campaign and its runs are available without a new import

#### Scenario: Bundle round trip
- **GIVEN** a campaign with runs
- **WHEN** the user exports the campaign bundle and imports it into an empty browser
- **THEN** the campaign, the beacons, the floor plan and the raw runs are restored unchanged

#### Scenario: Broken bundle
- **WHEN** the user imports a bundle whose `schema` is not `indooro-positioning-lab/campaign-bundle` or whose structure is invalid
- **THEN** the lab shows an error with a code such as `bundle-schema` or `bundle-shape` and creates no campaign

#### Scenario: Demo campaign
- **WHEN** the user clicks "Demo-Kampagne laden (synthetisch)"
- **THEN** a campaign on the fictional demo store with 10 beacons, 2 calibration runs and 4 evaluation runs is created and marked synthetic

### Requirement: Import accepts CSV, JSON and Indooro recordings with validation
The lab SHALL import RSSI measurements from CSV (long format, delimiter detected from `;`, tab or `,`), from JSON (array of row objects or the `indooro-lab-json` format) and from the Indooro recording format (JSON Lines of `NavigationRecorder`, format `indooro-jsonl`). For CSV and JSON the user SHALL be able to change the column mapping; the required fields are time, beacon id and RSSI. For `indooro-jsonl`, `measurement` lines SHALL become RSSI samples, `truth` lines SHALL become reference points, `layout` lines SHALL be kept as metadata only, `scan` lines SHALL NOT become samples and SHALL be reported as unmatched iBeacons, and `step`, `heading` and `event` lines SHALL be ignored and counted. A `measurement` line with RSSI 0 SHALL be discarded with a notice. Every discarded row SHALL be reported as an issue with its line number, and the import SHALL be blocked when a required column is missing, the file is unreadable, time formats are mixed, a decimal comma occurs with a delimiter other than `;`, or no valid measurement row remains.

#### Scenario: Recording from the iOS app
- **GIVEN** a `.jsonl` recording with `measurement`, `truth`, `layout`, `scan` and `event` lines
- **WHEN** it is imported into a campaign
- **THEN** the measurements and truth points become a run, the `scan` iBeacons are listed as unmatched, the other line types are counted as ignored, and no error is raised

#### Scenario: Invalid rows are reported, not repaired
- **GIVEN** a CSV with 100 rows of which 3 have RSSI `abc`
- **WHEN** it is imported
- **THEN** the 3 rows are discarded, an issue `rssi-not-numeric` lists up to 5 example line numbers, and the remaining rows are kept

#### Scenario: Missing required column blocks the import
- **GIVEN** a CSV without an RSSI column
- **WHEN** the user imports it
- **THEN** the issue `missing-column` is shown, the "accept" action stays disabled and no run is created

#### Scenario: Ambiguous decimal comma
- **GIVEN** a comma-delimited CSV with values such as `-72,5`
- **WHEN** it is imported
- **THEN** the import is blocked with `decimal-comma-unconverted` and the values are not converted

#### Scenario: RSSI outside the plausible range
- **GIVEN** a row with RSSI `0` or `-120`
- **WHEN** it is imported
- **THEN** the row is discarded with `rssi-out-of-range`; valid RSSI lies between -110 and -1 dBm

### Requirement: Import never corrects data silently and records provenance
Raw samples SHALL stay unchanged after import. The only permitted transformations SHALL be: delimiter detection, decimal comma to decimal point with the delimiter `;`, Unicode minus to ASCII minus, milliseconds to seconds, ISO-8601 to epoch seconds, discarding invalid rows, stable sorting by time, removal of exact duplicates (first occurrence kept) and merging of identical repeated reference points. Each transformation SHALL be recorded with its count in the run's provenance, together with the source format, file name, row counts and the SHA-256 of the file. ISO-8601 timestamps without a time zone SHALL be read as UTC and this SHALL be recorded; impossible calendar dates or times SHALL be treated as invalid timestamps and SHALL NOT roll over to the next day. Relative timestamps with implausible spacing SHALL raise the warning `possible-milliseconds` and SHALL NOT be converted automatically. The lab SHALL NOT smooth, remove outliers, fill missing values or assign unknown beacons during import.

#### Scenario: Milliseconds are converted and logged
- **GIVEN** a file whose time column holds epoch milliseconds
- **WHEN** it is imported
- **THEN** times are stored in seconds and the provenance lists the transformation "milliseconds to seconds" with its row count

#### Scenario: Mixed time formats
- **GIVEN** a file whose time column mixes ISO-8601 strings and relative seconds
- **WHEN** it is imported
- **THEN** the import is blocked with `mixed-time-formats`

#### Scenario: Exact duplicates
- **GIVEN** a file with rows that are identical in time, beacon, RSSI and device
- **WHEN** it is imported
- **THEN** the first occurrence is kept, the number of removed duplicates is recorded, and more than 5 % removed duplicates raise `many-duplicates`

#### Scenario: Impossible date
- **GIVEN** a timestamp `2024-02-31T10:00:00Z`
- **WHEN** it is imported
- **THEN** the row is discarded as an invalid timestamp with its line number and is not shifted to 2 March

#### Scenario: Unknown beacons stay in the data
- **GIVEN** samples with a beacon id that is not part of the campaign
- **WHEN** the run is accepted
- **THEN** the samples are kept, the warning `unknown-beacon` is shown with the ids, and the algorithms ignore those beacons

### Requirement: Runs have a role and a quality assessment
Every run SHALL have a role `calibration` or `evaluation`, a kind `stationary` or `walk`, and an origin `real` or `synthetic`. The lab SHALL assess each run and SHALL mark it as not evaluable, with reasons, when it has no measurements, no ground truth, the role `calibration`, no measurement of a known beacon, any error-level issue, or fewer than 30 measurements. Beacons that are enabled in the campaign but never heard SHALL be reported. Reference points outside the floor plan SHALL be an error that prevents evaluation.

#### Scenario: Run without ground truth
- **GIVEN** a run with RSSI measurements but no reference points
- **WHEN** the quality assessment runs
- **THEN** the run is marked not evaluable with the reason that error metrics cannot be computed without ground truth

#### Scenario: Reference outside the floor plan
- **GIVEN** a floor plan of 30 x 20 units and a reference point at x = 45
- **WHEN** the references are validated
- **THEN** the issue `reference-out-of-bounds` is an error and the run is not evaluable

### Requirement: Distances are shown in metres only with a confirmed scale
Positions SHALL be stored and calculated in layout units (LE) with the origin at the top left and y increasing downwards. A floor plan SHALL start with the convention "1 unit = 1 m" and `scale.confirmed = false`. The lab SHALL display metres only when the scale is confirmed; otherwise errors, distances, scale bars and thresholds SHALL be shown in LE, the thresholds `within2`, `within3` and `within5` SHALL mean 2, 3 and 5 LE, and the map SHALL show the notice "Maßstab nicht bestätigt". Confirming the scale SHALL require the user to enter a review note, and saving a confirmed scale without a note SHALL be impossible.

#### Scenario: Unconfirmed scale
- **GIVEN** a campaign whose scale is not confirmed
- **WHEN** the positioning results are shown
- **THEN** all errors carry the unit "LE", a warning that metres are based on an assumption is part of the result, and no value is labelled "m"

#### Scenario: Confirming the scale
- **GIVEN** the plan page with meters per unit set to 1.0
- **WHEN** the user marks the scale as confirmed without a note
- **THEN** saving is refused with a message that a review note is required
- **AND** after the user enters the note "Regal 4: 10,0 m gemessen = 10 LE" and saves, results are shown in metres

### Requirement: RSSI filters are causal and raw data stays immutable
The RSSI smoothing filters (moving average, EMA, median, trimmed mean, Kalman) SHALL be causal: the filtered value at index i SHALL depend only on the raw values at indices up to i. Filters SHALL operate on copies and SHALL NOT modify the raw samples of a run. The Hampel outlier filter SHALL be documented as a centred offline cleaning step, SHALL be off by default and SHALL replace outliers only in the filtered copy. Epochs SHALL be built at `stepSec` intervals; a beacon SHALL be absent from an epoch when its latest sample is older than `staleSec`; with a filter other than "none" the value SHALL be the latest filtered value, and with "none" the mean of the raw values in the window.

#### Scenario: Future data does not change the past
- **GIVEN** a series filtered with the EMA filter
- **WHEN** a value at the end of the series is changed and the series is filtered again
- **THEN** all filtered values before the changed index are identical

#### Scenario: Raw data after filtering
- **GIVEN** a run that was evaluated with a median filter and Hampel enabled
- **WHEN** the run's raw samples are read afterwards
- **THEN** they are identical to the imported samples

#### Scenario: Stale beacon
- **GIVEN** a beacon whose last sample is older than `staleSec`
- **WHEN** an epoch is built
- **THEN** the beacon is not part of that epoch's observations

### Requirement: Path-loss calibration uses calibration runs only and warns about censoring
The lab SHALL fit the log-distance path-loss model `rssi = A - 10 n log10(d)` by ordinary least squares, globally and per beacon, only from runs with the role `calibration` and their stationary hold points, requiring at least 10 beacon/hold pairs, at least 2 distinct distances and distances of at least 0.1 m. The result SHALL include `r2`, the residual standard deviation, the sample count and the ids of the fitting runs (`fittedOnRunIds`), and SHALL be marked as `fitted`. A model that was not fitted SHALL be marked `default` or `manual`, and results that rely on a `default` model SHALL carry the warning "unkalibriertes Pfadverlustmodell". The calibration SHALL detect censoring by the receiver sensitivity by comparing the receive rate of each beacon/hold pair with the median rate within 5 m, and SHALL warn with a recommended maximum distance from the distance at which at least half of the pairs fall below 50 % of that rate. The user SHALL be able to limit the calibration with a maximum distance, and the lab SHALL NOT choose that limit automatically.

#### Scenario: Calibration warns about far beacons
- **GIVEN** the synthetic demo campaign whose simulated model is A = -70 dBm and n = 2.6
- **WHEN** the model is fitted without a maximum distance
- **THEN** the fit is A = -74.1 and n = 2.05 and a censoring warning with a recommended maximum distance is shown

#### Scenario: Calibration with a maximum distance
- **GIVEN** the same campaign
- **WHEN** the model is fitted with a maximum distance of 8 m
- **THEN** the fit is A = -70.6 and n = 2.54 without a censoring warning

#### Scenario: Evaluation run is rejected for calibration
- **WHEN** a run with the role `evaluation` is passed to the calibration
- **THEN** the calibration fails with a data-leak error and no model is produced

#### Scenario: Too little calibration data
- **GIVEN** calibration runs yielding fewer than 10 beacon/hold pairs
- **WHEN** the fit is started
- **THEN** the result is an error explaining the missing data and the campaign model is not changed

### Requirement: Positioning algorithms share one interface and report failure reasons
The lab SHALL provide four algorithms behind one interface that takes an epoch's observations and a context (beacons, floor plan, path-loss model, parameters, optional fingerprints) and returns either a position in LE or `position = null` with a textual reason: strongest beacon (ties broken by the smallest beacon id), weighted centroid (weights `10^(g * rssi / 10)`), trilateration (distances from the path-loss model clamped to the configured minimum and maximum, Huber-robust Levenberg-Marquardt with at most 100 iterations) and k-nearest-neighbour fingerprinting (median RSSI per hold point of calibration runs). Before estimation the lab SHALL drop non-finite RSSI, values below `rssiThreshold`, and unknown, disabled or position-less beacons, SHALL keep at most `topK` strongest beacons in a deterministic order, and SHALL require at least the larger of the algorithm minimum and `params.minBeacons`. Trilateration SHALL require at least 3 beacons, SHALL fail on collinear beacons with the reason "degenerierte Geometrie (Beacons kollinear)", and SHALL NOT clamp the result to the floor plan. Degenerate or empty input SHALL produce a failure with a reason instead of an exception.

#### Scenario: Too few beacons
- **GIVEN** an epoch with two usable beacons
- **WHEN** trilateration runs
- **THEN** the result is `position = null` with the reason "zu wenige Beacons (2 < 3)"

#### Scenario: Collinear beacons
- **GIVEN** an epoch whose three beacons lie on one line
- **WHEN** trilateration runs
- **THEN** the result is a failure with the reason "degenerierte Geometrie (Beacons kollinear)"

#### Scenario: Tie in strongest beacon
- **GIVEN** two beacons with identical RSSI
- **WHEN** the strongest-beacon algorithm runs
- **THEN** the position of the beacon with the smaller id is returned, every time

#### Scenario: Fingerprinting without calibration data
- **GIVEN** no calibration run with stationary hold points
- **WHEN** kNN fingerprinting is evaluated
- **THEN** every epoch fails with the reason that no fingerprints exist and the result carries the warning "Keine Fingerprints verfügbar"

### Requirement: Temporal filters never invent positions
The optional temporal filter on positions (EMA, constant-velocity Kalman, speed gate) SHALL keep failed epochs as failures and SHALL NOT hold or extrapolate the last position. A failure combined with a time gap larger than three times the median epoch spacing SHALL reset the filter state. The speed gate SHALL limit a step to `maxSpeed * dt` along its direction instead of discarding it. When a temporal filter is active, the result SHALL carry a notice that smoothing reduces jumps but adds delay and is not accuracy.

#### Scenario: Failure inside a smoothed track
- **GIVEN** a track with a failed epoch followed by a gap longer than three median steps
- **WHEN** the temporal filter runs
- **THEN** the failed epoch stays `null`, and the next valid position starts the filter fresh with output equal to input

#### Scenario: Speed gate
- **GIVEN** a step whose implied speed exceeds `maxSpeed`
- **WHEN** the gate is applied
- **THEN** the step is shortened to `maxSpeed * dt` in the same direction

### Requirement: Metrics are defined explicitly and failures are counted
The lab SHALL compute per run and algorithm: epochs with truth, valid estimates, failed estimates, `failureRate = failed / epochsWithTruth`, mean, median, RMSE, maximum, P90 and P95 over valid estimates, and the shares within 2, 3 and 5 units over all epochs with truth, where a failed estimate counts as not within. Percentiles SHALL use linear interpolation between order statistics (Hyndman-Fan type 7, `h = (n - 1) * p / 100`). The error CDF SHALL use the epochs with truth as denominator and therefore end at `1 - failureRate`. With no epoch with truth all metrics SHALL be null. Dynamic metrics SHALL be computed on the final positions: jump rate (steps above `jumpSpeedMps`, default 2, between consecutive valid estimates with `0 < dt <= maxGapSec`, default 2 s), mean step length, lag in seconds for walking runs with interpolated truth (search in [-3, 3] s with step 0.1 s), stationary precision (pooled RMS distance to the own centroid) and stationary bias (distance centroid to hold position). Precision and bias SHALL be reported separately.

#### Scenario: Percentile definition
- **GIVEN** valid errors 1, 2, 3 and 4
- **WHEN** the metrics are computed
- **THEN** mean = 2.5, median = 2.5, RMSE = sqrt(7.5), P90 = 3.7 and P95 = 3.85

#### Scenario: Failures count against the share within a threshold
- **GIVEN** 10 epochs with truth of which 2 have no estimate and 4 valid estimates have an error of at most 2
- **WHEN** the metrics are computed
- **THEN** `failureRate` = 0.2 and `within2` = 0.4, and the failed epochs are not part of the mean

#### Scenario: Hold detection from ground truth
- **GIVEN** two consecutive reference points with identical position
- **WHEN** the reference is resolved for an epoch between their times
- **THEN** the hold position is used as truth for that epoch

#### Scenario: Interpolated truth is flagged
- **GIVEN** a walking run evaluated with interpolated truth
- **WHEN** the result is created
- **THEN** the result carries the warning that a constant walking speed between reference points is assumed

#### Scenario: Small sample
- **GIVEN** a result based on fewer than 100 evaluated epochs
- **WHEN** the result is created
- **THEN** it carries the warning that the figures are exploratory and P90 and P95 are not reliable

### Requirement: Leakage between calibration and evaluation is prevented
`runPositioning` SHALL throw a `LeakageError`, and the user interface SHALL show an error instead of a result, when: the evaluated run has the role `calibration`; a supplied calibration run has the role `evaluation`; a calibration run and the evaluated run have the same id; a calibration run and the evaluated run have the same raw-data SHA-256; or the algorithm requires a path-loss model and the campaign or beacon model was fitted on the evaluated run (`fittedOnRunIds`). Fingerprints SHALL be built only from runs with the role `calibration`. The positioning and comparison pages SHALL NOT offer calibration runs for evaluation.

#### Scenario: Calibration run evaluated
- **WHEN** a run with the role `calibration` is passed to the positioning pipeline
- **THEN** a `LeakageError` is raised and no result is produced

#### Scenario: Same content under another role
- **GIVEN** a file imported once as calibration and once as evaluation, so that both runs have the same SHA-256
- **WHEN** the evaluation run is evaluated with that calibration run supplied
- **THEN** a `LeakageError` names the shared SHA-256 prefix

#### Scenario: Model fitted on the evaluated run
- **GIVEN** a campaign path-loss model whose `fittedOnRunIds` contains the evaluated run
- **WHEN** trilateration is evaluated on that run
- **THEN** a `LeakageError` states that the model was fitted on the same run

### Requirement: Algorithms are compared on a common epoch subset
`compareAlgorithms` SHALL evaluate several configurations on the same run and SHALL return, in addition to each configuration's own metrics, metrics restricted to the epochs at which all configurations had a valid estimate and a reference (`commonEpochs`). On that subset the failure rate SHALL be 0. The individual metrics SHALL remain the basis for availability. Comparison is meaningful only for configurations with the same `stepSec`, because configurations with different steps share few identical timestamps and `commonEpochs` becomes small; this SHALL be documented and `commonEpochs` SHALL always be reported. The comparison SHALL provide an error CDF per configuration and a parameter sweep. The report SHALL NOT rank algorithms.

#### Scenario: Algorithm that skips hard epochs
- **GIVEN** algorithm A fails in epochs where algorithm B delivers large errors
- **WHEN** both are compared
- **THEN** the individual table shows A with a failure rate above 0 and a lower mean, and the common-subset table compares both only on epochs where both had an estimate, and states `commonEpochs`

#### Scenario: Different step sizes
- **GIVEN** two configurations with different `stepSec`
- **WHEN** they are compared
- **THEN** `commonEpochs` is reported and is small, which makes the common-subset metrics visibly thin

### Requirement: Heatmaps show measured values and mark interpolation
Heatmaps SHALL be built from measured values at real positions (RSSI per beacon, position error, beacon coverage, measurement density). The default mode `points` SHALL draw circles only at real measurement positions and SHALL NOT interpolate. The modes `binned` (cell mean, only cells with measurements) and `idw` (inverse-distance weighting, default power 2) SHALL hatch areas without data and label them "keine Daten". IDW SHALL compute no value farther than `maxDistance` (default 3 LE) from a real measurement, SHALL be labelled "INTERPOLIERT (IDW, p=..., max ... LE)" in the legend, SHALL be exact at the data points, and SHALL stay within the range of the measured values. Real measurement points SHALL be drawn on top in every mode. The legend SHALL state title, unit, minimum, maximum and method. Failed position estimates SHALL NOT be drawn at an invented position.

#### Scenario: Default heatmap
- **WHEN** the user opens the heatmap page
- **THEN** only circles at real measurement positions are drawn and there is no interpolated colour field

#### Scenario: IDW heatmap
- **WHEN** the user selects IDW
- **THEN** the legend states that the map is interpolated with its power and maximum distance, cells beyond the maximum distance are hatched as "no data", and real points remain visible

#### Scenario: Failed estimates on the map
- **GIVEN** a result with failed epochs
- **WHEN** the estimates are shown on the map
- **THEN** no point is drawn for the failed epochs and the legend states how many failed and how many epochs have no reference

### Requirement: Replay reproduces a run in time
The replay SHALL play a run's ground truth and estimates over time with play/pause, previous/next epoch, a time slider and speeds 0.5x, 1x, 2x, 5x and 10x. It SHALL show the truth, the estimate, the error line with the current error, a fading trail, the beacons heard in the last 2 s with their RSSI and, in the sidebar, RSSI bars. For a failed epoch it SHALL show "keine Schätzung: <reason>" and no estimate point. Errors SHALL be shown in metres only with a confirmed scale. The replay SHALL NOT calculate a result for a calibration run and SHALL show an error instead. The user SHALL be able to switch the algorithm during replay.

#### Scenario: Pause stops time
- **GIVEN** a running replay
- **WHEN** the user presses pause
- **THEN** the displayed time stays constant until play is pressed again

#### Scenario: Failed epoch
- **GIVEN** an epoch without a valid estimate
- **WHEN** the replay reaches it
- **THEN** the notice "keine Schätzung" with the reason is shown and no estimate marker is drawn

#### Scenario: Calibration run
- **WHEN** the user opens the replay for a calibration run
- **THEN** an error is shown instead of computing positions

### Requirement: Report and exports state limitations and synthetic origin
The lab SHALL generate a printable, self-contained HTML report (no JavaScript, inline CSS, A4 print layout) only from stored data, with the sections: title and metadata, data basis (runs, origin REAL data or SYNTHETIC, row counts, files with SHA-256, transformations, data issues), test environment and beacons, scale and coordinates, algorithms and parameters with a configuration hash per result, calibration, results including the common-subset comparison and dynamic metrics, figures, limitations, team interpretation and reproducibility. The limitations section SHALL be derived only from facts in the data and SHALL list: synthetic data; unconfirmed scale; default or manual path-loss model; fewer than 100 evaluated epochs; no ground truth; only one measurement device; fewer than 3 evaluation runs per run kind; failed estimates; unknown beacons; runs that are not evaluable; data errors; and every warning issued by the evaluation. A report that contains synthetic data SHALL carry the banner "ENTHÄLT SYNTHETISCHE DATEN – KEINE MESSERGEBNISSE". The report SHALL NOT contain hard-coded results, evaluative wording or a ranking, SHALL escape user-entered text, SHALL sanitise embedded SVG, and SHALL show the team's interpretation in its own section labelled as the team's interpretation, or "Keine Interpretation erfasst." when empty. The reproducibility section SHALL state tool version, commit, configuration hashes, seeds of synthetic runs, raw-file hashes and the creation time. The lab SHALL export results as JSON (full configurations, metrics, warnings, optionally all epoch estimates), metrics and epoch estimates as CSV, and the campaign as a bundle.

#### Scenario: Report on the demo campaign
- **GIVEN** a saved result from the demo campaign
- **WHEN** the report preview is opened
- **THEN** it shows the synthetic banner, the configuration hash, the metrics, and the limitations "synthetic data" and "scale not confirmed"

#### Scenario: Interpretation text is escaped
- **GIVEN** the team entered interpretation text containing `<script>`
- **WHEN** the report is rendered
- **THEN** the text appears escaped and no script element is present in the HTML

#### Scenario: Empty interpretation
- **GIVEN** no interpretation was entered
- **WHEN** the report is rendered
- **THEN** the interpretation section reads "Keine Interpretation erfasst."

#### Scenario: Exports
- **WHEN** the user exports a saved result
- **THEN** HTML, JSON and CSV files are offered, and the CSV rows state the unit "LE" when the scale is not confirmed

### Requirement: Synthetic data is deterministic and always labelled
The lab SHALL generate synthetic runs with eight scenarios (`good-coverage`, `poor-coverage`, `high-noise`, `beacon-dropout`, `aisle-walk`, `jumping-between-beacons`, `miscalibrated`, `multipath`) from a seeded pseudo-random generator, without clock or `Math.random`, so that the same campaign, scenario configuration and role SHALL produce byte-identical output. Each generated run SHALL carry `origin = "synthetic"`, `provenance.format = "synthetic"`, the full generator configuration, the SHA-256 of the canonical configuration as its hash, and "SYNTHETISCH" in its name. The origin SHALL be passed to tables, charts, the map badge "SYNTHETISCH" and the report. Stationary calibration and evaluation scenarios SHALL use different point sets. The lab SHALL document that the model has no wall attenuation, body shadowing, device differences or correlated noise, and synthetic results SHALL NOT be presented as measurements of real hardware.

#### Scenario: Reproducible generation
- **WHEN** a scenario is generated twice with the same seed and configuration
- **THEN** the two runs are identical when serialised

#### Scenario: Labelling
- **GIVEN** a generated run
- **WHEN** it is shown in the run list, on the map and in the report
- **THEN** each place marks it as SYNTHETIC

#### Scenario: Changed configuration
- **GIVEN** the user changes the noise of a scenario before generating
- **WHEN** the run is generated
- **THEN** the changed value is stored in `provenance.synthetic` and the run has a different identifier

### Requirement: Uncertainty is reported with every aggregated accuracy figure
The lab SHALL report Wilson score intervals for proportions (share within 2/3/5 units, failure rate) and block-bootstrap percentile intervals (seeded, 2000 iterations by default) for mean, median, P90 and P95. Blocks SHALL be stationary holds or 10-second segments within a run, and whole runs when at least five runs are pooled; with fewer than five blocks no interval SHALL be shown ("n. b."). The statistics page SHALL pool several evaluation runs of one configuration, show per-run and pooled rows, decompose walk-run errors into along-track and cross-track components, and state the interval method, seed and block definition. Calibration runs SHALL NOT be selectable.

#### Scenario: Pooled runs with intervals
- **GIVEN** four evaluation runs of the synthetic demo campaign
- **WHEN** the user evaluates them on the statistics page
- **THEN** a pooled row shows the median with a bracketed interval and states that fewer than five runs only capture within-run spread

#### Scenario: Too few blocks
- **GIVEN** a run with fewer than five blocks
- **WHEN** bootstrap intervals are computed
- **THEN** the interval is reported as not computable instead of a degenerate value

### Requirement: Beacon diagnostics are evidence-based and never a verdict
The lab SHALL offer leave-one-out impact per beacon (difference in median, P95 and failure rate when the beacon is disabled, evaluation runs only), residuals of measured RSSI against the path-loss model within 10 m of stationary holds (bias and spread per beacon, flag above 6 dB), and reception checks (beacon within 5 m of a hold but heard at less than 10 % of the near-field rate). Findings SHALL list neutral possible causes, require minimum data (30 samples, 3 holds) and SHALL report a campaign-wide bias as a model problem rather than as a beacon fault.

#### Scenario: Misplaced beacon
- **GIVEN** a beacon whose registered position is 5 m off its simulated position
- **WHEN** diagnostics run on stationary data
- **THEN** that beacon is flagged with a systematic residual deviation and possible causes

#### Scenario: Insufficient data
- **GIVEN** a beacon with fewer than 30 samples
- **WHEN** diagnostics run
- **THEN** the beacon is reported as "zu wenige Daten" without a finding

### Requirement: Placement simulation is a labelled model prognosis
The lab SHALL predict, per walkable cell, median and P90 error, failure rate, audible beacons and HDOP for a beacon layout with a seeded Monte Carlo signal model, compare an edited variant with the campaign layout using common random numbers, and suggest one additional beacon position as a heuristic. Every view SHALL be labelled "MODELLPROGNOSE – keine Messung"; prognoses SHALL NOT be stored as runs or results, and applying a variant to the campaign SHALL require confirmation that existing measurements refer to the old layout.

#### Scenario: Variant comparison
- **GIVEN** the user adds a beacon in a weakly covered corner in variant B
- **WHEN** both variants are simulated with the same seed
- **THEN** the difference map shows the change caused by the layout only

#### Scenario: Applying a variant
- **WHEN** the user applies variant B to the campaign
- **THEN** a confirmation dialog states that measurements and calibration refer to the old layout before the beacons are saved

### Requirement: Lab offers a headless evaluation command
The Lab SHALL provide a command `evaluate` in `tools/beacon-lab/src/cli/main.ts`, started with `npm run cli -- evaluate`, that reads one recording (any format accepted by the import), an Indooro layout JSON or the built-in fictional plan, an algorithm and optional configuration overrides, runs the same `runPositioning` pipeline as the browser, and writes the result as JSON of format `indooro-positioning-lab-results/1` to standard output or to the file given with `--out`. The command SHALL run on Node without a browser, DOM, IndexedDB, network access or login, and SHALL NOT modify any input file.

#### Scenario: Evaluate the synthetic sample recording
- **GIVEN** `samples/synthetic-indooro-recording.jsonl` and `samples/layout-synthetic-testraum.json`
- **WHEN** `npm run cli -- evaluate --recording samples/synthetic-indooro-recording.jsonl --layout samples/layout-synthetic-testraum.json --algorithm weighted-centroid` is run
- **THEN** standard output is one JSON document with `format` `indooro-positioning-lab-results/1`, one entry in `results` whose `metrics.epochsWithTruth` is greater than 0, and the process exits with code 0

#### Scenario: Same numbers as the pipeline
- **GIVEN** an import outcome and campaign built by the CLI for a recording
- **WHEN** `runPositioning` is called directly with the same run, campaign, configuration and options
- **THEN** `metrics`, `dynamic` and `configHash` of the CLI result are equal to the direct result

#### Scenario: Browser-only code is not loaded
- **GIVEN** the source files under `src/cli/`
- **WHEN** their relative imports are followed transitively
- **THEN** the closure contains no React, no `src/ui/` module other than the pure data module `src/ui/components/metricDefinitions.ts`, no `src/map/` `ReportPreview` or `data/store` module

### Requirement: Headless results keep origin, unit, warnings and the engine label
Every headless result SHALL contain, unchanged, the `origin`, `metrics.unit`, `warnings` and `configHash` that the pipeline produced, a `limitations` list built with the report model's `buildLimitations`, and an object `cli` with `engine` equal to `"lab-approximation"`, an `engineNote` stating that Lab algorithms are approximations that are not used for decisions, the resolved algorithm, origin and its source (`flag`, `file`, `filename` or `default`), kind and its source, scale confirmation, path-loss source, and for every input file its base name and SHA-256. The command SHALL NOT report distances in metres unless the scale was confirmed with a non-empty note (`--confirm-scale`), and SHALL NOT infer an origin other than the values of `DataOrigin`.

#### Scenario: Unconfirmed scale stays in layout units
- **GIVEN** a layout without a confirmed scale and no `--confirm-scale` flag
- **WHEN** the command evaluates a recording with reference points
- **THEN** `results[0].metrics.unit` is `"LE"`, `cli.resolved.scaleConfirmed` is `false` and `results[0].warnings` contains the existing unconfirmed-scale warning

#### Scenario: Confirmation needs a note
- **WHEN** the command is started with `--confirm-scale ""`
- **THEN** it exits with code 1 and writes a usage error to standard error

#### Scenario: Synthetic data is labelled
- **GIVEN** an input file whose name starts with `synthetic`
- **WHEN** the command evaluates it without `--origin`
- **THEN** `cli.resolved.origin` is `"synthetic"`, `cli.resolved.originSource` is `"filename"` or `"file"`, `hasSyntheticData` is `true` and `limitations` contains the synthetic-data statement

#### Scenario: Undeclared origin is unknown
- **GIVEN** an input file that declares no origin and whose name does not start with `synthetic` or `synthetisch`
- **WHEN** the command evaluates it without `--origin`
- **THEN** `cli.resolved.origin` is `"unknown"`, `cli.resolved.originSource` is `"default"` and `cli.resolved.simulated` is `false`; the origin is never defaulted to `"real"` (extend-recording-format-provenance, origin rule for undeclared data)

#### Scenario: Every DataOrigin is accepted and simulated is derived
- **WHEN** the command is started with `--origin` set to `real`, `synthetic`, `simulated`, `external` or `unknown`
- **THEN** it accepts the value, `cli.resolved.origin` and `results[0].origin` carry it, and `cli.resolved.simulated` is `true` for `synthetic` and `simulated` and `false` otherwise

#### Scenario: Engine label is always present
- **WHEN** the command succeeds for any input
- **THEN** `cli.engine` equals `"lab-approximation"`

### Requirement: Headless evaluation is deterministic when the clock is fixed
With `--now <ISO timestamp>` the command SHALL derive all identifiers from input content, SHALL set `generatedAt`, `computedAt`, the run's `createdAt` and the import's `importedAt` to that timestamp, and SHALL produce byte-identical output for identical inputs and arguments. Without `--now` the real clock is used and only timestamp fields differ between runs.

#### Scenario: Two runs with a fixed clock
- **GIVEN** the same inputs and `--now 2026-01-01T00:00:00.000Z`
- **WHEN** the command is run twice
- **THEN** the two outputs are byte-identical

#### Scenario: Golden file
- **GIVEN** `samples/cli/expected-weighted-centroid.json` generated by `npm run cli:golden`
- **WHEN** the golden test runs the command on the committed sample with the same arguments
- **THEN** all non-numeric values are equal and all numeric values agree within a relative tolerance of 1e-9, and the test never writes the golden file

### Requirement: Exit codes and streams are fixed
The command SHALL exit with 0 when the evaluation completed and all requested gates passed, 1 for usage errors, 2 for data errors (unreadable file, blocking import issue, invalid layout, an algorithm that needs calibration runs without any), 3 for a `LeakageError`, and 4 when at least one gate failed. Results SHALL be written only to standard output or `--out`; diagnostics SHALL be written only to standard error. When a gate fails the result SHALL still be written.

#### Scenario: Blocking import issue
- **GIVEN** a CSV whose time column mixes epoch seconds and ISO strings
- **WHEN** the command evaluates it
- **THEN** it exits with code 2, standard output is empty, and standard error names the issue code `mixed-time-formats`

#### Scenario: Unknown flag
- **WHEN** the command is started with `--no-such-flag`
- **THEN** it exits with code 1 and prints the usage text to standard error only

#### Scenario: Calibration overlaps evaluation
- **GIVEN** `--calibration` pointing to the same file as `--recording` with algorithm `knn-fingerprint`
- **WHEN** the command runs
- **THEN** it exits with code 3 and standard error contains the leakage message of the pipeline

#### Scenario: Fingerprint algorithm without calibration
- **WHEN** `--algorithm knn-fingerprint` is given without `--calibration`
- **THEN** the command exits with code 2 and writes no result

### Requirement: Quality gates fail on bad or missing values
The command SHALL support the gates `--max-median`, `--max-p90`, `--max-failure-rate`, `--min-within3` and `--min-epochs`. Each gate SHALL compare the limit with the corresponding field of `metrics` in the unit reported in `metrics.unit`, SHALL record metric, operator, limit, unit, observed value and outcome in `cli.gates.evaluated`, and SHALL fail when the observed value is `null`, not a number, or absent. All gates SHALL be evaluated and reported even when an earlier one failed. Gates SHALL NOT remove, filter or alter any epoch, estimate or warning.

#### Scenario: Gate passes
- **GIVEN** a result with `metrics.median` 2.9 LE
- **WHEN** `--max-median 3.5` is given
- **THEN** `cli.gates.passed` is `true`, the entry has `value` 2.9 and `unit` `"LE"`, and the exit code is 0

#### Scenario: Gate fails
- **GIVEN** a result with `metrics.median` 4.2 LE
- **WHEN** `--max-median 3.5` is given
- **THEN** `cli.gates.passed` is `false`, the exit code is 4, and the result is still written

#### Scenario: No reference points
- **GIVEN** a recording without any truth point
- **WHEN** `--max-median 3.5` is given
- **THEN** the gate entry has `value` `null` and `passed` `false`, and the exit code is 4

#### Scenario: Several failing gates
- **WHEN** `--max-median 0.1` and `--max-p90 0.1` are both violated
- **THEN** `cli.gates.evaluated` contains both entries with `passed` `false`

### Requirement: Configuration overrides are strict
The command SHALL accept `--config <file>` containing a JSON object that overrides fields of `PositioningConfig` (including `params`, `rssiFilter`, `temporal`, `stepSec`, `windowSec`, `staleSec`), SHALL reject keys that are not present in `DEFAULT_POSITIONING_CONFIG` and values of the wrong type with exit code 1, and SHALL record the merged configuration in `results[].config`. Path-loss values given with `--rssi-at-1m` and `--exponent` SHALL be used only when both are present and SHALL set the model source to `manual`.

#### Scenario: Unknown key
- **GIVEN** a config file `{"params": {"weightExponnt": 2}}`
- **WHEN** the command runs with `--config`
- **THEN** it exits with code 1 and standard error names the key `params.weightExponnt`

#### Scenario: Override is applied and visible
- **GIVEN** a config file `{"rssiFilter": {"kind": "ema"}}`
- **WHEN** the command runs with `--config`
- **THEN** `results[0].config.rssiFilter.kind` is `"ema"` and `results[0].configHash` differs from the hash without the file

#### Scenario: Half a path-loss model
- **WHEN** only `--rssi-at-1m -70` is given
- **THEN** the command exits with code 1 and standard error asks for `--exponent` as well

### Requirement: Continuous truth of simulated and external recordings is imported as a truth track
The Lab import SHALL read `truth` lines with `kind` `continuous` of an `indooro-recording/3` recording whose declared origin is `simulated` or `external` into a continuous truth track of the run, sorted by time, and SHALL NOT add them to the reference points or markers of the run. A `truth` line without `kind` SHALL be a marker. For a recording whose resolved origin is `measured`, `unknown`, or that has no session line, the import SHALL drop continuous lines and report the issue `continuous-truth-ignored`. The count of markers and of reference points SHALL be independent of the number of continuous lines.

#### Scenario: Simulated walk with continuous truth only
- **GIVEN** a recording with origin `simulated` and 21 `truth` lines of kind `continuous` and no marker
- **WHEN** the file is imported
- **THEN** the run has 0 references, a continuous truth track of 21 points, and the issue `continuous-truth` is reported as information

#### Scenario: Markers are not inflated by the track
- **GIVEN** a simulated recording with 60 continuous truth lines and 2 marker truth lines
- **WHEN** it is imported
- **THEN** the run has 2 references and a track of 60 points

#### Scenario: Measured recording with continuous lines
- **GIVEN** a recording whose session declares origin `measured` and that contains continuous truth lines
- **WHEN** it is imported
- **THEN** the track is empty, the issue `continuous-truth-ignored` is reported as a warning and no error figure can come from those lines

#### Scenario: Recording without session line
- **GIVEN** a recording without a session line that contains continuous truth lines
- **WHEN** it is imported
- **THEN** the track is empty and `continuous-truth-ignored` is reported

#### Scenario: Truth line without kind
- **GIVEN** a truth line with `t`, `x`, `y` and no `kind`
- **WHEN** the Lab reads the recording for the per-run benchmark view or for import
- **THEN** it is a marker and not a continuous point

### Requirement: Truth at an estimate time follows one shared interpolation rule
The truth at time `t` SHALL be taken from the continuous truth track by linear interpolation between the two neighbouring track points when `t` lies inside the time range of the track (first to last point, both included), SHALL take precedence over markers inside that range regardless of the reference matching mode, SHALL be absent when no marker truth applies outside the range, and SHALL NOT be extrapolated or clamped. Outside the range the marker rules of the reference matching mode SHALL apply unchanged. The Lab SHALL pass every case of `recording/schema/truth-at-time-vectors.json`, and the Swift replay and the Python conformance runner SHALL pass the same file.

#### Scenario: Midpoint of a segment
- **GIVEN** a track with the points (t 0, x 0, y 0) and (t 10, x 10, y 4)
- **WHEN** the truth is read at t 5
- **THEN** it is (5, 2)

#### Scenario: Outside the track
- **GIVEN** the same track and no markers
- **WHEN** the truth is read at t -0.01 and at t 10.01
- **THEN** both are absent

#### Scenario: Track takes precedence inside its range
- **GIVEN** a track from t 0 to t 10 and a marker at t 5 with a different position, reference matching `hold-or-nearest`
- **WHEN** the truth is read at t 5
- **THEN** it is the interpolated track position

#### Scenario: Marker rules outside the range
- **GIVEN** a track from t 0 to t 10 and markers at t 20 and t 30
- **WHEN** the truth is read at t 25 in matching `interpolate`
- **THEN** it is the linear interpolation between the markers

#### Scenario: Shared vectors
- **WHEN** the vector file is run in TypeScript, Python and Swift
- **THEN** each reports the same expected value for every query within 1e-9

### Requirement: Evaluation of a simulated recording computes error metrics and keeps its origin
A Lab evaluation of a run that has a usable continuous truth track SHALL compute the error metrics (mean, median, RMSE, P90, P95, maximum, shares within 2, 3 and 5 units, failure rate) and the dynamic metrics from the truth at each estimate time, in the Lab UI, in the report and in the headless command. The result origin SHALL remain the origin of the run; a track SHALL be used only when the run origin is `simulated` or `external`. A result that used a track SHALL carry a `reference` object with `source`, `trackPoints`, `markerPoints`, `trackStart`, `trackEnd`, `interpolation` `linear` and a fixed note that the truth comes from a simulator or dataset and is not a measurement, and SHALL carry a warning with the same statement. A result without a track SHALL be unchanged in content and keys.

#### Scenario: Headless evaluation of a simulated recording
- **GIVEN** the committed sample `samples/simulated-straight-seed1.jsonl` (origin `simulated`) and its layout
- **WHEN** `npm run cli -- evaluate --recording ... --layout ... --now 2026-12-06T00:00:00.000Z` runs
- **THEN** `results[0].metrics.epochsWithTruth` is greater than 0, `median` is a finite number, `cli.resolved.origin` is `simulated`, `cli.resolved.simulated` is true and `results[0].reference.source` is `continuous-track`

#### Scenario: Gate on a simulated run
- **GIVEN** the same command with `--max-median 100`
- **WHEN** it runs
- **THEN** the gate is evaluated with the computed median and the exit code is 0

#### Scenario: Origin override cannot launder simulator truth
- **GIVEN** the same command with `--origin real`
- **WHEN** it runs
- **THEN** the track is not used, `epochsWithTruth` is 0, a warning names the origin as the reason and the result origin is `real` as requested

#### Scenario: Unchanged output without a track
- **GIVEN** the golden recording `samples/synthetic-indooro-recording.jsonl`
- **WHEN** the golden command runs
- **THEN** the output equals `samples/cli/expected-weighted-centroid.json` and contains no `reference` key

#### Scenario: Figures stay labelled in the browser
- **GIVEN** the simulated sample is imported and evaluated in the Lab
- **WHEN** the result page is shown
- **THEN** the provenance bar and the result show "SIMULIERT" next to the error figures

### Requirement: Lab figures on continuous truth are not benchmark figures
The Lab SHALL state, in the result warning and in `tools/beacon-lab/docs/METRICS.md`, that its epochs are the estimate times of the Lab pipeline without warm-up and freshness rules, that the truth value is the one of the benchmark but the epoch set is not, and that decisions rest on the benchmark. The Lab SHALL NOT merge a Lab result with a benchmark result into one aggregate.

#### Scenario: Warning text present
- **WHEN** a result with a track is produced
- **THEN** its `warnings` contain the text that the figures are Lab approximations on simulator truth and not benchmark figures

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
The Lab's estimator algorithms are independent re-implementations at principle level, not ports of the iOS pipeline, and numeric parity with the app is not a goal. `docs/ALGORITHMS.md` SHALL begin with a paragraph stating that Lab algorithms are principle-level approximations that are not the iOS implementation and are not a basis for decisions, and the Lab's algorithm comparison page title SHALL contain "Lab-Näherung".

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

### Requirement: Campaign bundle round trip keeps every run origin

The campaign bundle (`campaignBundle` / `parseCampaignBundle`) SHALL accept for each run the origin `real`, `synthetic`, `simulated`, `external` and `unknown`, and SHALL return the run with the same origin it was exported with. A run whose `origin` is missing or is not one of these five values SHALL still make the bundle invalid with the error code `bundle-run`. The bundle format and its `schemaVersion` SHALL NOT change.

#### Scenario: Every origin survives export and re-load

- **GIVEN** a campaign with one run per origin `real`, `synthetic`, `simulated`, `external` and `unknown`
- **WHEN** `parseCampaignBundle(JSON.stringify(campaignBundle(campaign, runs)))` is called
- **THEN** a bundle is returned without errors and each run has the origin it had before the export

#### Scenario: Missing or foreign origin is still rejected

- **GIVEN** a bundle whose run has no `origin`, or `"origin": "measured"`
- **WHEN** it is parsed
- **THEN** no bundle is returned and the issue `bundle-run` says the origin is missing or invalid

### Requirement: CSV and JSON import restore every exported run origin and never turn it into a measurement

For CSV and JSON rows (column or field `origin`, as written by `samplesToCsv`) and for the JSON root field `origin` the import SHALL map the values `real` (also `echt`, `echtdaten`, `measured`, `gemessen`), `synthetic` (`synthetisch`), `simulated` (`simuliert`), `external` (`extern`) and `unknown` (`unbekannt`), compared without case and surrounding blanks, to a suggested origin of the same name. A non-empty value outside this set SHALL count as `unknown` and add the warning `origin-column-unrecognised`. A file with several distinct resulting values (rows, or JSON root and rows) SHALL take the least-measured of them in the order `unknown`, `synthetic`, `simulated`, `external`, `real` and SHALL add the warning `mixed-origin-column`; a JSON root origin SHALL never make rows with a less-measured origin look more measured. Whenever the resulting suggestion is not `real` the import SHALL add a warning (`synthetic-origin-column` for `synthetic`, `origin-column-not-measured` for `simulated`, `external` and `unknown`). Empty cells SHALL be ignored.

#### Scenario: Exported samples CSV of each origin re-imports with the same origin

- **GIVEN** `samplesToCsv(run)` for a run of each of the five origins
- **WHEN** it is imported with `runImport`
- **THEN** `suggested.origin` equals the run's origin, and for `simulated`, `external` and `unknown` the warning `origin-column-not-measured` is present

#### Scenario: Long-format CSV with reference columns keeps its origin

- **GIVEN** a long-format CSV with the columns `refX` and `refY` whose `origin` cells all say `simulated`
- **WHEN** it is imported
- **THEN** `suggested.origin` is `simulated`, never `real`

#### Scenario: Mixed file takes the least-measured origin

- **GIVEN** a CSV whose `origin` cells hold `real` and `simulated`
- **WHEN** it is imported
- **THEN** `suggested.origin` is `simulated` and the warning `mixed-origin-column` is present

#### Scenario: Unrecognised value is not guessed

- **GIVEN** a CSV whose `origin` cells hold `banana`
- **WHEN** it is imported
- **THEN** `suggested.origin` is `unknown` and the warning `origin-column-unrecognised` is present

#### Scenario: JSON root origin

- **GIVEN** a JSON file with `"origin": "external"`
- **WHEN** it is imported
- **THEN** `suggested.origin` is `external` and the warning `origin-column-not-measured` is present

#### Scenario: JSON root and row origins disagree

- **GIVEN** a JSON file with root `"origin": "real"` whose rows say `simulated`
- **WHEN** it is imported
- **THEN** `suggested.origin` is `simulated` and the warning `mixed-origin-column` is present

### Requirement: Import wizard never presets measured data without a statement

The import wizard SHALL preselect the origin the file states (all five values, including from a recording's session line). When the file states no origin, the wizard SHALL preselect `unknown` ("HERKUNFT UNBEKANNT, keine Messung"), or `synthetic` when the file name starts with `synthetic` or `synthetisch`, and SHALL NOT preselect `real`. A choice made by the user SHALL NOT be overridden by a later suggestion from the file. A run is stored as `real` only when the file says `real` or the user selects it.

#### Scenario: Re-imported simulated CSV is not labelled measured

- **GIVEN** the CSV produced by `samplesToCsv` for a `simulated` run
- **WHEN** it is dropped into the wizard and checked
- **THEN** the origin select shows `simulated` and the stored run has origin `simulated`

#### Scenario: File without origin declaration

- **GIVEN** a CSV without an `origin` column and a file name `feld-lauf.csv`
- **WHEN** it is dropped into the wizard
- **THEN** the origin select shows `unknown`; after the user selects `real` and accepts, the stored run has origin `real`

#### Scenario: User choice wins

- **GIVEN** a CSV whose column says `simulated` and a user who changed the select to `real` before checking
- **WHEN** the check runs
- **THEN** the select still shows `real`

### Requirement: Results CSV labels the aisle figure

The results CSV (`resultsToCsv`, also the headless CLI `--format csv`) SHALL contain a column `aisle_label` directly after the aisle figure columns whenever at least one result has an aisle figure. For a result with an aisle figure the cell SHALL contain the origin label of the run and the words "Lab-Näherung". For a result without one the cell SHALL be empty. When no result has an aisle figure, the header and the rows SHALL be identical to the format without aisle columns.

#### Scenario: Simulated run is labelled in the CSV

- **GIVEN** a result with origin `simulated` and an aisle figure
- **WHEN** the results CSV is produced, with or without `runs`
- **THEN** the header ends with `aisle_label` and the row cell for it is `SIMULIERT · Lab-Näherung`
- **AND** the number of cells in the row equals the number of header columns

#### Scenario: Mixed list leaves the label empty without a figure

- **GIVEN** one result with an aisle figure and one without
- **WHEN** the results CSV is produced
- **THEN** the row without the figure has an empty `aisle_label` cell and the same cell count as the header

#### Scenario: Header without aisle is unchanged

- **GIVEN** results none of which has an aisle figure
- **WHEN** the results CSV is produced
- **THEN** the header contains no column starting with `aisle` and ends with `config_hash` (or `origin_label` when `runs` is given)

#### Scenario: Unknown origin is quoted

- **GIVEN** a result with origin `unknown` and an aisle figure
- **WHEN** the results CSV is produced
- **THEN** the `aisle_label` cell is a quoted CSV cell that contains "Lab-Näherung" and parses back to one cell

### Requirement: Aisle label lookup is total

`aisleLabelAt(model, x, y)` SHALL return an integer for every input. It SHALL return `0` when `x` or `y` is not a finite number (`NaN`, `Infinity`, `-Infinity`) and when the cell of the point lies outside the grid. Callers SHALL NOT need their own guard for non-finite coordinates.

#### Scenario: NaN coordinate is in no aisle

- **GIVEN** a derived aisle model of a layout with one aisle and a point inside that aisle
- **WHEN** `aisleLabelAt` is called with `x` NaN and a valid `y`, and again with a valid `x` and `y` NaN
- **THEN** both calls return `0` (not `undefined`) and `aisleAt` returns `null`

#### Scenario: Infinite coordinate is in no aisle

- **GIVEN** the same model
- **WHEN** `aisleLabelAt` is called with `Infinity` or `-Infinity` in either coordinate
- **THEN** each call returns `0`

#### Scenario: Finite input is unchanged

- **GIVEN** the same model and a point inside the aisle
- **WHEN** `aisleLabelAt` is called with its coordinates
- **THEN** it returns the same non-zero label as before the change

