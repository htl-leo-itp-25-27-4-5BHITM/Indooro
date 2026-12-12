# field-recording-validation Specification

## Purpose
Pilot tooling in `scripts/field`: `validate_recording.py` checks recordings for timeline errors and quality warnings, and `import_recordings.py`, `analyze_walk.py` and `evaluate_field_day.py` refuse recordings with timeline errors. CI (`field-tools.yaml`) runs these scripts with a Swift stub (`scripts/field/stub_swift.py`) on synthetic input, so it proves the orchestration, not the Swift estimators; no real field recording has been processed yet.
## Requirements
### Requirement: Field recordings are validated as a timeline
The field tools SHALL provide a validator in `scripts/field/validate_recording.py` that, for a recording in JSON Lines form, reports findings with a stable code, a severity (`error` or `warning`), a 1-based line number (0 for file-level findings) and a German message. The validator SHALL report the errors `empty` (no non-empty line), `time-backwards` (a line is more than 5 s earlier than the largest `t` of the lines before it) and `time-jump` (more than 3600 s between two consecutive lines). `step` lines and `session` lines SHALL be excluded from the ordering rules. The validator SHALL NOT modify, re-sort or repair the recording, and SHALL NOT raise an exception for any text input.

#### Scenario: Clock set back during the walk
- **GIVEN** a recording with `measurement` lines at t = 1000 to 1060 and then a `measurement` line at t = 990
- **WHEN** the validator runs
- **THEN** it reports one error `time-backwards` for that line and the message names `t` and the earlier maximum

#### Scenario: Clock set forward
- **GIVEN** two consecutive lines at t = 1000 and t = 5000
- **WHEN** the validator runs
- **THEN** it reports an error `time-jump` for the second line

#### Scenario: Pedometer steps stamped by interval end
- **GIVEN** a recording in which a `step` line has a `t` 3 s smaller than the preceding `measurement` line and every other line is in order
- **WHEN** the validator runs
- **THEN** it reports no finding for the `step` line

#### Scenario: Empty file
- **GIVEN** a file without any non-empty line
- **WHEN** the validator runs
- **THEN** it reports the error `empty` and `check_recording_anonymized.py` is unchanged

#### Scenario: Garbage input
- **GIVEN** a text with a line `[1]`, a line `{"type":"measurement"}` and a line that is not JSON
- **WHEN** `check_timeline` runs on these lines
- **THEN** it returns without exception and reports no timeline finding for the skipped lines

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

### Requirement: The command line has defined exit codes and output
The validator SHALL be callable as `python3 -I scripts/field/validate_recording.py FILE... [--strict] [--json] [--allow-uuid UUID] [--allow-free-text]`. The two `--allow-*` options SHALL only be passed through to `check_lines` with the meaning they have in `check_recording_anonymized.py` (extra beacon UUID, free text in `layout.shopName` and `event.plan[].title`), and `import_recordings.py` and `analyze_walk.py` SHALL NOT offer them. It SHALL run the existing anonymity check (`check_lines`) and the timeline check for each file. It SHALL exit 0 when no file has a violation or an error, 1 when a file has an anonymity violation or a timeline error (or a warning with `--strict`), and 2 when a file cannot be read, with a single German line per unreadable file on stderr. With `--json` it SHALL print one JSON document per file with sorted keys and the fields `file`, `ok`, `violations`, `errors`, `warnings` and `stats`. The output SHALL be identical for identical input.

#### Scenario: Clean recording
- **GIVEN** the committed recording `NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl`
- **WHEN** the command line runs without options
- **THEN** it exits 0 and prints `in Ordnung`

#### Scenario: Warning only, strict mode
- **GIVEN** a valid recording with one `measurement-gap`
- **WHEN** the command line runs once without and once with `--strict`
- **THEN** the exit code is 0 and 1

#### Scenario: Unreadable file
- **GIVEN** a path that is a directory
- **WHEN** the command line runs
- **THEN** it exits 2 and prints one line starting with `Fehler:` and no traceback

#### Scenario: Deterministic JSON
- **GIVEN** the same file validated twice with `--json`
- **WHEN** both outputs are compared
- **THEN** they are byte-identical

### Requirement: Import and analysis refuse recordings with timeline errors
`import_recordings.py` SHALL reject a file that has a timeline error, SHALL NOT write it, and SHALL list the finding as `Zeile N: [code] message`. Timeline warnings SHALL be printed as notes below the accepted file and SHALL NOT change the exit code. `analyze_walk.anonymize_to` SHALL raise `AnalysisError` with exit code 1 on a timeline error before any Swift step starts, so `analyze_walk`, `compare_positioning` and `evaluate_field_day` stop for such a file without running Swift. The analysis report SHALL contain a section "Aufnahmequalitaet" with the warnings when there is at least one, and no such section otherwise. `evaluate_field_day` SHALL check that the folder argument is an existing directory before it checks that Swift is available, and SHALL exit 2 with a German message if it is not.

> **Status 2026-12-12 — UNVERIFIED:** CI (`.github/workflows/field-tools.yaml`) tests this chain with `scripts/field/stub_swift.py` in place of `indooro-replay`; no run with the real Swift replay or on a real field recording is recorded. Tracked: none (open macOS task of the archived change `harden-field-scripts`).

#### Scenario: Import rejects a clock jump
- **GIVEN** an incoming file with a `time-backwards` error and no anonymity violation
- **WHEN** `import_recordings.py` runs
- **THEN** the file is listed as rejected with the finding, nothing is written to the recordings folder, and the exit code is 1

#### Scenario: Import accepts with a note
- **GIVEN** an incoming file whose only finding is a `measurement-gap` warning
- **WHEN** `import_recordings.py` runs
- **THEN** the file is imported, the gap is printed as a note and the exit code is 0

#### Scenario: Analysis stops before Swift
- **GIVEN** a recording with a `time-jump` error and a runner that records its calls
- **WHEN** `analyze_walk` runs the chain
- **THEN** it exits 1 with the finding in the message and the runner is never called

#### Scenario: Report shows the warnings
- **GIVEN** a valid recording with one `measurement-gap` warning
- **WHEN** `analyze_walk` writes its report
- **THEN** the report contains the section "Aufnahmequalitaet" with the gap

#### Scenario: Field day with a missing folder
- **GIVEN** a folder argument that does not exist on a machine without Swift
- **WHEN** `evaluate_field_day.py` runs
- **THEN** it exits 2 with `Ordner nicht gefunden` and not with the Swift message

### Requirement: Committed and generated recordings pass the validator
Every recording committed under `swift/indooro-EinkaeuferFinal/NavigationFixtures/` and every recording written by `make_synthetic_walk.py` and `make_synthetic_recordings.py` SHALL be free of timeline errors. A test SHALL fail when a generator or fixture produces a timeline error, and SHALL list each warning code found so that a new warning is a visible test change.

#### Scenario: Generators stay valid
- **WHEN** the conformance test generates the five rehearsal recordings and the synthetic walk into a temporary folder
- **THEN** each has no timeline error and the set of warning codes equals the expected set stored in the test

#### Scenario: A fixture with a clock jump is added
- **GIVEN** a future fixture whose lines contain a time jump of two hours
- **WHEN** the conformance test runs
- **THEN** it fails and names the file and the finding

