## MODIFIED Requirements

### Requirement: Recording quality problems are reported as warnings
The validator SHALL report, without making the recording invalid, the warnings `time-backwards-small` (earlier by more than 1 s and at most 5 s), `t-implausible` (`t` outside 2020-01-01 to 2100-01-01 UTC, once per file with count), `measurement-gap` (more than 10 s between consecutive `measurement` lines, with start line and length), `no-measurement`, `no-truth` (no `truth` line other than kind `continuous`, except in a recording whose session role is `calibration`), `short-recording` (shorter than 30 s, only when there is no timeline error), `marker-moved` (the same marker label on `truth` lines more than 1 m apart) and `rssi-implausible` (`measurement.rssi` outside -110 to -20). All thresholds SHALL be held in one `Limits` record, SHALL be documented as provisional, and SHALL NOT be presented as measured values. A `truth` line of kind `continuous` SHALL NOT count as a marker for `no-truth` or `marker-moved`. A tapped `truth` line without `marker` (format `/2` and older, e.g. the committed synthetic fixture) counts for `no-truth` and is not compared by `marker-moved`. A recording without tapped truth whose resolved origin is `simulated` or `external` and that has at least one `truth` line of kind `continuous` SHALL NOT get `no-truth`; it SHALL get one finding `truth-track` of severity `info` that names the number of track points and the origin. The origin SHALL be resolved like every reader does (`recording/README.md`; `/2`, no session or an unknown value gives `unknown`; the file name is never used), and `unknown` and `measured` SHALL keep `no-truth`. A finding of severity `info` SHALL NOT count as a warning for `--strict`, the summary line, import notes or the exit code.

#### Scenario: Hole in the measurement stream
- **GIVEN** `measurement` lines at t = 1000, 1001, 1002 and then 1016
- **WHEN** the validator runs
- **THEN** it reports a warning `measurement-gap` of 14 s for the line at t = 1016 and the recording is still valid

#### Scenario: Same marker pressed twice at one place
- **GIVEN** `truth` lines with marker `M3` at (4.0, 5.0) and again at (4.2, 5.1)
- **WHEN** the validator runs
- **THEN** it reports no `marker-moved`

#### Scenario: Marker pressed at two places
- **GIVEN** `truth` lines with marker `M3` at (4.0, 5.0) and (9.0, 5.0)
- **WHEN** the validator runs
- **THEN** it reports a warning `marker-moved` naming `M3` and both lines

#### Scenario: Continuous simulated truth
- **GIVEN** a `/3` recording with `session.origin` `simulated`, one `truth` line of kind `continuous` per second (40 lines) and no tapped truth
- **WHEN** the validator runs
- **THEN** it reports no `no-truth` and no `marker-moved`, and one `info` `truth-track` whose message contains `40 Punkte` and `simulated`

#### Scenario: External track
- **GIVEN** the same lines with `session.origin` `external`
- **WHEN** the validator runs
- **THEN** it reports the `info` `truth-track` naming `external` and no `no-truth`

#### Scenario: Measured recording with only a track
- **GIVEN** the same lines with `session.origin` `measured`
- **WHEN** the validator runs
- **THEN** it still reports the warning `no-truth` and no `truth-track`

#### Scenario: Unknown origin is not trusted
- **GIVEN** the same lines with a `/2` session, or without a session line, or with `origin` `"lab"`
- **WHEN** the validator runs
- **THEN** it reports the warning `no-truth` and no `truth-track`

#### Scenario: Simulated recording without any truth
- **GIVEN** a `simulated` recording with measurements and no `truth` line
- **WHEN** the validator runs
- **THEN** it reports the warning `no-truth`

#### Scenario: Info does not fail strict mode
- **GIVEN** a valid simulated recording with a track, at least 30 s long, and no other finding
- **WHEN** the command line runs with `--strict`
- **THEN** it exits 0, prints `Info [truth-track]`, and the `--json` document lists it under `infos` and not under `warnings`

#### Scenario: Calibration run without markers
- **GIVEN** a recording whose session has `role` `calibration` and no tapped truth
- **WHEN** the validator runs
- **THEN** it does not report `no-truth`

#### Scenario: Warnings are capped
- **GIVEN** a recording with 40 measurement gaps
- **WHEN** the validator runs
- **THEN** at most 5 `measurement-gap` findings are listed and the report states the total of 40

