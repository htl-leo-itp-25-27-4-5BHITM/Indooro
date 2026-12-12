## Context

Verified state (worktree at `eng/integration`, 2026-12-05):

- `scripts/field/check_recording_anonymized.py` (421 lines): `check_lines(lines, allowed_uuids, allow_free_text) -> List[Violation(line, reason)]`, `split_lines(text)`, `LINE_SPECS` per type. It validates each line alone (keys, shapes, anonymity); `t` must be a finite number (`_v_number`). It has no file-level rule. Empty input gives "in Ordnung (0 Zeilen geprueft)".
- `import_recordings.py`: `process_file` reads UTF-8, rejects an empty file, runs `anonymize_lines`, `check_lines`, then writes `<site>-<date>-<n>.jsonl`. `FileResult` has `warnings` (used only for "Original konnte nicht entfernt werden") and `main` returns 1 when any result has warnings.
- `analyze_walk.py`: `anonymize_to(source, target)` anonymises, runs `check_lines`, raises `AnalysisError(msg, code)` (default code 1), writes the copy. `compare_positioning.py` and `evaluate_field_day.py` call it. `analyze_walk.build_report` calls `observations(...)` for the "Beobachtungen" notes; `main` prints "Warnung: keine Messungen" to stderr.
- `walk_report.parse_recording(text)` parses records and raises `ReportInputError`; `RecordingSummary` has `t_first`, `t_last`, `duration_s`.
- Recorder clocks: `NavigationRecorder.swift` writes `Date().timeIntervalSince1970` for layout, event, truth, measurement and scan lines; `step` lines use `data.endDate.timeIntervalSince1970` of CoreMotion. `NavigationReplay` removes `step`/`heading` unless `motionAided`, then sorts the timeline stable by `t`.
- Test conventions: `unittest`, German messages, `sys.path.insert(0, parent)` import style, no third-party code, run by `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` (248 tests pass).

## Goals / Non-Goals

**Goals**
- Reject, on a laptop without Swift, a recording whose time axis is corrupted, before it is imported or analysed.
- Tell the operator about holes and implausible content in plain German, with line numbers and seconds, so a bad walk is noticed on the field day, not afterwards.
- One implementation shared by import, analysis and the command line; deterministic output.

**Non-Goals**
- No format or provenance rules (EP-03), no anonymisation change (EP-65), no change to the Swift replay or the app.
- No claim about what is "normal" for real iPhones: thresholds are provisional and named; real values need the team's recordings.
- No repair of recordings (no re-sorting, no gap filling). The tool reports; the operator decides.

## Decisions

### D1. A separate module that reuses the checker read-only

`validate_recording.py` imports `check_lines`, `split_lines` from `check_recording_anonymized` and adds only the timeline. Alternative: add the rules to `check_recording_anonymized.py`. Rejected: EP-03 rewrites that file for `/3`, the checker is an anonymity gate whose messages other tests pin, and timeline rules need severities (warnings), which `Violation` has not. Cost: two passes over the lines (files are at most some MB).

### D2. Rules, severities and provisional limits

`Limits` (frozen dataclass, one default instance `DEFAULT_LIMITS`, every value labelled provisional in the code and the README):

| Field | Default | Used by |
|---|---|---|
| `backward_tolerance_s` | 1.0 | below this a line earlier than its predecessors is ignored (two writer threads) |
| `backward_error_s` | 5.0 | `time-backwards` error |
| `forward_error_s` | 3600.0 | `time-jump` error |
| `measurement_gap_warn_s` | 10.0 | `measurement-gap` |
| `min_duration_s` | 30.0 | `short-recording` |
| `marker_move_warn_m` | 1.0 | `marker-moved` (layout unit is 1 m) |
| `rssi_min` / `rssi_max` | -110 / -20 | `rssi-implausible` |
| `epoch_min` / `epoch_max` | 1577836800 / 4102444800 | `t-implausible` (2020-01-01 to 2100-01-01 UTC) |
| `max_listed` | 5 | at most this many occurrences are listed per code, the rest is counted |

Ordering stream = all lines except `step` (pedometer interval end is stamped later or earlier than the write time) and `session` (the header may carry its own `t`). Let `maxPrev` be the largest `t` seen so far in that stream.

Errors (a file with at least one is not usable):
- `empty`: no non-empty line. Line 0.
- `time-backwards`: `maxPrev - t > backward_error_s`. Reported once per excursion: the first line of a run of lines that stay below `maxPrev - backward_error_s`; the report names `t` and `maxPrev` in seconds.
- `time-jump`: `t - previousT > forward_error_s` for consecutive lines of the stream in file order.

Warnings:
- `time-backwards-small`: `backward_tolerance_s < maxPrev - t <= backward_error_s`.
- `t-implausible`: any line with `t` outside `[epoch_min, epoch_max]`. Reported once per file with the count and first line (the committed synthetic fixtures use 1_792_000_000, inside the range; unit tests in the existing suites use small values, which is why this is a warning and not an error).
- `measurement-gap`: consecutive `measurement` lines in file order whose `t` differs by more than `measurement_gap_warn_s` (later minus earlier, positive differences only); each listed with the line number of the later line and the length in seconds.
- `no-measurement`: zero `measurement` lines.
- `no-truth`: zero `truth` lines of a kind other than `continuous` (with or without `marker`: format `/2` and older tapped truth has none), in a recording whose `session.role` is not `calibration`, or any recording without session. (`session.role` values `calibration`, `evaluation` are in `SESSION_ROLES` of the checker; a calibration run may legitimately have no markers.) Continuous truth lines (EP-03 `kind: "continuous"`) do not count as markers and do not silence this warning; they also do not trigger `marker-moved`, which compares only truth lines that carry a `marker` label.
- `short-recording`: last minus first `t` of the ordering stream below `min_duration_s` (only when there is at least one line and no `time-backwards`/`time-jump` error, otherwise the duration is meaningless).
- `marker-moved`: the same `marker` label on `truth` lines more than `marker_move_warn_m` apart (Euclidean distance of `x`, `y`). Pressing the same marker twice at the same place is normal (`walk_report.truth_visits` uses it) and not reported.
- `rssi-implausible`: `measurement.rssi` outside `[rssi_min, rssi_max]` (the app can deliver 0 for "unknown"); count and first line.

Alternative considered: also reject on `measurement-gap`. Rejected: a gap can be a real property of a walk (Bluetooth off for one corridor). It must be visible, not blocking.

### D3. Data shapes

```python
@dataclass(frozen=True)
class Finding:
    code: str        # e.g. "time-backwards"
    severity: str    # "error" | "warning"
    line: int        # 1-based, 0 for file-level findings
    message: str     # German, one line

@dataclass(frozen=True)
class Stats:
    lines: int; duration_s: float; measurements: int; marker_truths: int
    max_measurement_gap_s: float

@dataclass(frozen=True)
class TimelineReport:
    findings: Tuple[Finding, ...]; stats: Stats
    errors -> list; warnings -> list
```

`check_timeline(lines: Sequence[str], limits: Limits = DEFAULT_LIMITS) -> TimelineReport` assumes nothing about validity: lines that are not JSON objects with a finite numeric `t` and a string `type` are skipped (the checker reports them); it never raises on bad content. `validate_text(text, allowed_uuids=..., allow_free_text=False)` returns `(violations, TimelineReport)`. `notes_for_report(report) -> List[str]` returns the German bullet lines used by the reports. JSON output of the command line (`--json`): `{"file": str, "ok": bool, "violations": [{"line","reason"}], "errors": [...], "warnings": [...], "stats": {...}}`, keys sorted, one document per file per line.

Message format on the command line: `datei.jsonl:57: Fehler [time-backwards] t=1000.0 liegt 62.0 s vor dem bisherigen Maximum 1062.0 (Uhr zurueckgestellt?)` and `...: Warnung [measurement-gap] 14.2 s ohne Messung (Zeile 120 bis 121)`. The summary line is `datei.jsonl: in Ordnung (N Zeilen, D s, M Messungen)` or `... in Ordnung, W Warnung(en)`.

### D4. Where it runs

- `import_recordings.process_file`: after `check_lines` returns no violation, call `check_timeline` on the anonymized lines. Errors append `Zeile N: [code] message` to `result.reasons` and the file is rejected (never written). Warnings go to a new `FileResult.notes` list printed as `Hinweis: ...` under the accepted file; they never change the exit code (the existing `warnings` field keeps meaning "something is wrong with the move").
- `analyze_walk.anonymize_to`: after `check_lines`, call `check_timeline`; an error raises `AnalysisError` with code 1 and the same layout as the existing anonymity message, nothing is written and no Swift step starts. The warnings are not printed there. `analyze_walk.analyze` (the function that runs the chain, lines ~330-380) calls `check_timeline` once more on the written copy (cheap) and passes `notes_for_report` to `build_report`, which adds a section "Aufnahmequalitaet" before "Beobachtungen" (omitted when there is no finding). Alternative: change the return type of `anonymize_to` to carry the report. Rejected: three callers and their tests depend on the integer.
- `compare_positioning` and `evaluate_field_day` reach the same function through `anonymize_to`. `evaluate_field_day` collects `AnalysisError` per recording already (`failures`), so a timeline error stops the whole field-day evaluation with the list of failing files, like an anonymity violation today. Per-recording warnings are added to the run's report block via the same `notes_for_report`.
- `evaluate_field_day.main`: if `args.directory` is not an existing directory, print `Fehler: Ordner nicht gefunden: <path>` and return 2 before `swift_available()`. This is the only behaviour change besides timeline checks.
- Not wired: `field_stats.py`, `walk_report.py` (they run after `anonymize_to` and consume ticks), `positioning_verdict.py`.

### D5. Bad-input table test

`test_bad_inputs.py` pins, for `check_recording_anonymized`, `import_recordings`, `analyze_walk`, `compare_positioning`, `field_stats`, `positioning_verdict`, `validate_recording` and `evaluate_field_day`, the observed behaviour of the probe in the proposal (missing file, directory, binary file, empty file, NaN `t`): exit code from a documented set, a single German line on stderr for tool errors, and no `Traceback` in captured output. It calls each `main(argv)` in process with `contextlib.redirect_stdout/stderr`. It is a regression guard, not new behaviour, except for the two changes in this design (empty file, folder order).

### D6. Time and ordering are not "fixed" anywhere

The validator never re-sorts. A recording with `time-backwards-small` warnings still replays exactly as before, because `NavigationReplay` sorts. The warning exists so the operator can see that the phone clock moved.

## Risks / Trade-offs

- Thresholds are guesses. A real recording may legitimately gap longer than 10 s. Mitigation: warnings do not block; the README says the numbers are provisional; `Limits` can be overridden in tests and later by flags (not added now).
- Rejecting on `time-jump` or `time-backwards` could reject a recording that the team wants to keep. Mitigation: the operator can still run the replay tools directly on the original file (they do not call the validator), and the message names the lines. A `--force` flag is deliberately not added (open question Q2).
- Existing tests use short recordings with `t` near 1_000_000. They have no backward or forward jump, so errors do not trigger; they would raise `t-implausible` and `short-recording` warnings, which are only notes. Task 3.1 checks this before wiring.
- EP-03 changes `check_lines` (schema `/3`) while this change calls it. Dependency EP-03 is therefore hard; the validator treats the checker as a black box.

## Migration

None. No stored data changes; committed recordings are only read by the conformance test.

## Open questions for the team

- Q1. Are 10 s without a measurement and 3600 s for a time jump the right alarm levels? Needs the first real recordings; until then the numbers are placeholders.
- Q2. Should an operator be able to import a recording with a timeline error on purpose (a `--force` or `--allow-time-errors` flag), or must the file be recorded again?
- Q3. Should `no-truth` be an error for role `evaluation` (an evaluation run without markers measures nothing)?
