## ADDED Requirements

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
