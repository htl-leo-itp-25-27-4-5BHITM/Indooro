## ADDED Requirements

### Requirement: Commissioning accepts only labelled recordings with known truth
`simlab commission` SHALL accept recordings in `indooro-recording/3` that carry `session.origin`, SHALL refuse every recording whose origin resolves to `unknown` (format `/2`, no session line, or no `origin`; the file name never influences the origin) and SHALL NOT offer an option that treats such a recording as measured, SHALL refuse a run that mixes origins, and SHALL match each truth line to a marker of the site file by marker name, else by coordinate within 0.5 m, else keep it as a free truth point. Windows of free truth points SHALL NOT enter the parameter fit.

#### Scenario: Missing origin
- **GIVEN** a recording of format `/2` (origin `unknown`)
- **WHEN** the tool starts
- **THEN** it exits with an error that names the missing origin and writes no report

#### Scenario: Mixed origins
- **GIVEN** one recording with `origin: measured` and one with `origin: simulated`
- **WHEN** the tool starts
- **THEN** it refuses with an error naming both origins

#### Scenario: Truth by coordinate
- **GIVEN** a truth line without `marker` at 0.3 m from marker `M3`
- **WHEN** the windows are built
- **THEN** the window belongs to `M3`

### Requirement: The fit uses standing windows only
The tool SHALL build observation windows from standing periods at truth markers, SHALL drop the first 5 seconds of each window as settling time, SHALL count a beacon as heard in a window when it has at least 3 samples, and SHALL NOT use windows from the walking loop for the parameter fit. The walking loop SHALL be used for diagnostics and replay only.

#### Scenario: Settling time
- **GIVEN** a standing window of 65 seconds
- **WHEN** the window is built
- **THEN** samples from the first 5 seconds are not used for the mean

#### Scenario: Loop is not fitted
- **GIVEN** a recording with 4 standing windows and one walking loop
- **WHEN** the fit runs
- **THEN** the number of windows used by the fit equals the number of standing windows

### Requirement: Store parameters are fitted robustly with documented bounds
The tool SHALL fit the store-wide reference RSSI, the path loss exponent, the shelf loss per element and one offset per beacon (median offset fixed at 0) by iteratively reweighted least squares with a Huber loss, starting from the defaults of `StoreRadioProfile`. The path loss exponent SHALL stay within [1.2, 4.0], the shelf loss within [0, 8] dB per element (total capped at 24 dB) and each beacon offset within ±15 dB; a value on a bound SHALL be reported with `atBound: true`. WHEN the spread of `log10(distance)` over the used pairs is below `minLogDistanceSpread`, the tool SHALL keep the default exponent and report `identifiable: false` for it. All numeric bounds and constants are provisional and SHALL be named in one configuration object.

#### Scenario: Recovery on simulated data
- **GIVEN** a simulated recording with known truth parameters and no faults
- **WHEN** the fit runs for several seeds
- **THEN** the 90 % interval of each store parameter covers the truth in a share of seeds not below the coverage tolerance of the test

#### Scenario: Narrow distance range
- **GIVEN** all marker windows lie within a distance range whose `log10(d)` spread is below the minimum
- **WHEN** the fit runs
- **THEN** the exponent equals the default and the report marks it `identifiable: false`

#### Scenario: Outlier window
- **GIVEN** one window with a 20 dB error injected into one beacon
- **WHEN** the fit runs
- **THEN** the store parameters change by less than they do for a least-squares fit of the same data, and the window is reported as an outlier

### Requirement: Silence is modelled as censored data
The tool SHALL fit an effective detection threshold and width with a probit model of the heard fraction against the predicted mean RSSI, using only beacons that are heard at least once, SHALL report both with intervals, and SHALL fall back to −95 dBm and 6 dB (provisional) with a warning WHEN the fit does not converge.

#### Scenario: Dead beacon does not bias the threshold
- **GIVEN** a simulated run in which one beacon is dead
- **WHEN** the detection fit runs
- **THEN** the fitted threshold with the dead beacon equals the fit without it within the bootstrap interval

#### Scenario: No convergence
- **GIVEN** a run in which every beacon is heard in every window
- **WHEN** the detection fit runs
- **THEN** the report contains the fallback values and a warning

### Requirement: Uncertainty is reported with a block bootstrap
The tool SHALL report intervals for every store parameter and every beacon offset by a percentile bootstrap that resamples markers (all windows of one marker as one block), with the number of resamples, the level and the seed in the report, and SHALL mark intervals `unreliable: true` WHEN fewer than 6 markers are used. The same input and seed SHALL give byte-identical report JSON.

#### Scenario: Determinism
- **GIVEN** the same recordings, layout, site file and seed
- **WHEN** the tool runs twice
- **THEN** the two JSON reports are byte-identical

#### Scenario: Few markers
- **GIVEN** a run with 4 markers
- **WHEN** the report is written
- **THEN** all intervals carry `unreliable: true`

### Requirement: Each beacon gets one diagnostic verdict
The tool SHALL assign every beacon of the layout exactly one verdict in this order: `insufficient data`, `dead`, `swapped with <other>`, `misplaced`, `wrong power`, `ok`, SHALL list heard beacons that are not in the layout as `unknown beacon`, and SHALL give suggestions (position, `measuredPowerDbm`) as text only, without changing the layout or the registry. The thresholds of the verdicts SHALL be named, provisional and tuned only on simulated scenarios with detection rate and false-alarm rate reported together.

#### Scenario: Dead beacon
- **GIVEN** a simulated run with one dead beacon and at least 3 windows where the prediction is well above the threshold
- **WHEN** the tool runs
- **THEN** that beacon has the verdict `dead` and the others are not `dead`

#### Scenario: Swapped beacons
- **GIVEN** a simulated run in which two beacon identities are exchanged in the layout
- **WHEN** the tool runs
- **THEN** both get the verdict `swapped with` naming each other

#### Scenario: Wrong power
- **GIVEN** a simulated run with one beacon 10 dB louder than registered and its position correct
- **WHEN** the tool runs
- **THEN** that beacon has the verdict `wrong power` with a suggested correction, and no layout change is made

#### Scenario: Clean run
- **GIVEN** simulated runs without injected faults
- **WHEN** the tool runs for many seeds
- **THEN** the report of the test lists the share of runs with at least one non-`ok` verdict as the false-alarm rate

### Requirement: Data shortage is refused, not guessed
The tool SHALL set the report status to `insufficient-data` and SHALL NOT output store parameters or a profile payload WHEN fewer than 4 markers have a standing window of at least 60 seconds or fewer than 3 beacons have any heard window, SHALL list the missing items, and SHALL set `partial` WHEN only some beacons are `insufficient data`.

#### Scenario: Three markers
- **GIVEN** a recording with standing windows at three markers
- **WHEN** the tool runs
- **THEN** the status is `insufficient-data`, `parameters` and the profile payload are absent, and the missing marker count is listed

#### Scenario: One beacon without windows
- **GIVEN** a run in which one beacon has fewer than 3 windows within useful distance
- **WHEN** the tool runs
- **THEN** the status is `partial` and that beacon has the verdict `insufficient data`

### Requirement: A coverage map shows where positioning is thin
The tool SHALL predict, with the fitted model and without dead beacons, the number of audible beacons per walkable cell, SHALL mark cells with fewer than 3 audible beacons as `thin`, SHALL output the cells and an SVG, and SHALL label cells that contain a marker as „gemessen“ and all other cells as „Modellprognose mit Feldkalibrierung“ for origin `measured`.

#### Scenario: Dead beacon thins coverage
- **GIVEN** a layout where a dead beacon is the third audible beacon of a region
- **WHEN** the coverage map is computed
- **THEN** the cells of that region are `thin`

#### Scenario: Labels
- **GIVEN** a measured report
- **WHEN** the SVG is written
- **THEN** marker cells carry the label „gemessen“ and no other cell does

### Requirement: Replay accuracy compares default and fitted profile out of sample
When replay is available, the tool SHALL replay every registered strategy with the default and fitted profiles on a second held-out walk or time-separated held-out segments using the same receiver model. The report SHALL identify disjoint fit and validation sessions or time ranges, name the metric source, and include held-out P50 and P90 metre error, correct-aisle and wrong-aisle shares and failure rate. A leave-one-marker-out result from the fit walk SHALL NOT qualify as held-out validation.

#### Scenario: Separate validation walk
- **GIVEN** one fit walk and a separate walk with the same receiver model
- **WHEN** commissioning compares the fitted and default profiles
- **THEN** the reported validation metrics use only the second walk with the fit held fixed

#### Scenario: Missing replay binary
- **GIVEN** the replay binary is not available
- **WHEN** the tool runs with `--no-replay`
- **THEN** the report has the replay section `skipped` with the reason and all other sections are present

### Requirement: The commissioning report has a fixed schema and origin label
The tool SHALL write `commission-report.json` conforming to the JSON Schema `indooro-commissioning-report/1`, a Markdown report with the same facts, and a fixed label per origin („Feldmessung“, „Fremddaten, keine Messung im Markt“, „Modellprognose, keine Messung“) on the first lines of both files. The report SHALL contain the recording, layout and site file hashes, the generator identity and the status. No file SHALL state a field result unless the origin is `measured`.

#### Scenario: Schema check
- **GIVEN** any report produced by the tests
- **WHEN** it is validated against the schema
- **THEN** validation passes

#### Scenario: Simulated label
- **GIVEN** a run on simulated recordings
- **WHEN** the Markdown report is read
- **THEN** its first lines contain „Modellprognose, keine Messung“

### Requirement: A positioning profile is stored per store and activated by a human
The backend SHALL store positioning profiles per store and receiver model with version, status (`DRAFT`, `ACTIVE`, `RETIRED`), origin, source report hash and the radio parameters; SHALL validate ranges on write; SHALL create profiles as `DRAFT` through `PUT /api/stores/{storeId}/positioning-profile` for the roles admin, region-manager and store-manager; SHALL activate a version only through an explicit call that retires the previous active version for that store and receiver model and writes an audit entry; SHALL refuse activation of a profile whose origin is not `measured` with HTTP 409 and the code `PROFILE_ORIGIN_NOT_MEASURED`; and SHALL require an override reason to activate a profile whose source report status is not `ok` or whose parameters are at a bound.

#### Scenario: Simulated profile
- **GIVEN** a `DRAFT` profile with origin `simulated`
- **WHEN** activation is requested
- **THEN** the response is 409 with code `PROFILE_ORIGIN_NOT_MEASURED` and the active profile is unchanged

#### Scenario: Replace the active profile
- **GIVEN** an active profile version 1 and a measured draft version 2 with report status `ok`
- **WHEN** an authorised user activates version 2
- **THEN** version 2 is `ACTIVE`, version 1 is `RETIRED` and an audit entry exists

#### Scenario: Out of range value
- **GIVEN** a payload with path loss exponent 9.0
- **WHEN** it is written
- **THEN** the response is 400 and nothing is stored

#### Scenario: Wrong role
- **GIVEN** a user without one of the three roles
- **WHEN** the user writes or activates a profile
- **THEN** the response is 403

### Requirement: The app reads the active profile and falls back to defaults
`GET /api/mobile/stores/{storeId}/positioning-profile` SHALL be public like the other mobile store reads, SHALL require a receiver model, SHALL return only the radio parameters of that model’s `ACTIVE` profile, and SHALL return 404 when it has none. The iOS client SHALL map the response to `StoreRadioProfile` for the `gridBayes` strategy and SHALL use the defaults of that strategy on 404, on a network error or on a decoding error, and the `trilateration` strategy SHALL ignore the profile.

#### Scenario: No profile
- **GIVEN** a store without an active profile
- **WHEN** the app loads the layout
- **THEN** `gridBayes` uses the defaults and no error is shown to the customer

#### Scenario: Active profile
- **GIVEN** an active profile with a reference RSSI of −62 dBm
- **WHEN** the app builds the `gridBayes` strategy
- **THEN** the strategy uses −62 dBm for the store reference

#### Scenario: Exposed fields
- **GIVEN** an active profile with a source report hash
- **WHEN** the mobile endpoint is called
- **THEN** the response contains no report hash and no recording information

### Requirement: Evidence for field verification is produced only from measured, complete reports
The report SHALL contain an evidence envelope with report hash, origin, generation time, receiver model, tested beacon configuration and positioning-profile revision, held-out recording provenance and truth, and explicit accuracy metrics. It SHALL state pass/fail against the criterion from `add-staged-store-readiness` or pending when thresholds are unset. Report status `ok` alone SHALL NOT qualify as evidence. Attachment SHALL follow the readiness policy for measured recordings and SHALL wait until `add-staged-store-readiness` is merged. The tool SHALL NOT write readiness stages itself.

#### Scenario: Simulated report
- **GIVEN** a report with origin `simulated`
- **WHEN** the evidence envelope is read
- **THEN** the report is ineligible for attachment and gives the origin as the reason

#### Scenario: Measured report passes
- **GIVEN** a measured report with a receiver model and held-out metrics that pass the readiness criterion
- **WHEN** the evidence envelope is read
- **THEN** the report can be attached under the readiness policy after its endpoint is available

### Requirement: The in-store walk is documented and never reported as done without data
The repository SHALL contain a walk plan (`docs/pilot-readiness/hardware/COMMISSIONING_WALK.md`) that reuses the marker protocol, lists devices, roles and a checklist, names which steps are tagged for devices and humans, and states that results appear only in a report generated from a recording. No document or report in this change SHALL contain measured values from a store before such a recording exists.

#### Scenario: Walk plan content
- **WHEN** the walk plan is read
- **THEN** it lists the marker rule (a marker within 3 m of every beacon), the minimum standing time of 60 seconds, the roles of operator and assistant, and the steps to run `simlab commission`

#### Scenario: No premature claim
- **GIVEN** no measured recording of a store exists
- **WHEN** documents of this change are searched for store measurement results
- **THEN** none are found
