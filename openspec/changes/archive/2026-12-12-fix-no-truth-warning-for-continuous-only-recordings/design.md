## Context

`check_timeline` already parses every line into `parsed` (number, object, type, t). It reads `session.role` with `next(...)`. The origin can be read the same way. Findings are `Finding(code, severity, line, message)` with severities `error` and `warning`; `TimelineReport.warnings` drives `--strict`, the summary line, `notes_for_report` (import and analysis) and the JSON `warnings` list.

## Goals / Non-Goals

Goals: no false `no-truth` for simulated or external recordings that carry a truth track; say what the track is and where it came from; keep `measured` and `unknown` exactly as today.

Non-goals: judging the track, new thresholds, schema change, any change to what the Lab or the benchmark accept.

## Decisions

D1. Origin resolution reuses `scripts/field/recording_origin.py` (`origin_of_records`, the Python reader that passes `recording/schema/origin-resolution.json`); no second resolver is written. It follows `recording/README.md`: the first `session` line; schema `indooro-recording/2` or a missing `schema`, no session, or an origin outside `measured|external|simulated` gives `unknown` here (`origin_of_records` maps the JSON case `error` to `unknown`; the strict checker reports the bad value as a violation); the file name is never read. Only `simulated` and `external` relax the rule. Alternative: relax for any recording with a track. Rejected: a measured field walk with a continuous track should still warn when it has no marker, and `unknown` must never be treated as safe (it is "never measured evidence").

D2. A new `info` severity, not a changed `warning`. Alternative: keep severity `warning` with a different code. Rejected: it would still fail `--strict` and appear in import notes. Alternative: only drop the warning. Rejected: the queue row asks for the point count, and a silent pass hides that the file has no tapped marker.

D3. Info shape: code `truth-track`, line 0, German message like the other findings: `Wahrheitsspur: N Punkte (kind continuous), Herkunft <origin>; keine getippten Marker`. `<origin>` is the literal value, so a simulated or external number is never read as measured. N counts `truth` lines with `kind == "continuous"` and finite `t`, not capped. The info goes through the same `_Collector.add` (cap and totals apply; one per file).

D4. Zero track points with origin `simulated` or `external` and no tapped truth: `no-truth` stays (there is no truth at all). Role `calibration` stays silent as today and gets no info.

D5. Output: `TimelineReport.infos` property; `--json` adds `infos` (same item shape as `warnings`) and `stats.trackPoints`; sorted keys keep the output deterministic. Text prints label `Info`. Summary line and `--strict` use warnings only. `notes_for_report` stays warnings only, so import and analysis output do not change. `Stats` gains `track_points: int = 0` as last field with a default, so existing positional construction still works.

D6. Test fixtures are built in the test from synthetic lines (session with `origin` set, `schema` `indooro-recording/3`, 40 continuous truth lines). No file from `tools/sim-lab` is needed.

## Risks

- A consumer that reads `--json` and rejects unknown keys. Checked: in the repo only `validate_recording.py` itself builds that document; tests compare codes. Mitigation: task 3.2 greps for `trackPoints` consumers.
- A `/3` file with a wrong `origin: simulated` for a real walk would hide the warning. The anonymisation and format checks own the origin; the info prints the origin so the report shows the claim. Not solved here.

## Migration

None. Old recordings give the same output except simulated or external files with a track.

## Open questions for the team

- Q1. Should `external` datasets with a track also stay quiet? This plan says yes (the queue row says so); a team that wants the warning for external data changes one constant.
- Q2. Should `evaluation` runs with `simulated` origin and no track be an error? Not decided here (EP-64 Q3).
