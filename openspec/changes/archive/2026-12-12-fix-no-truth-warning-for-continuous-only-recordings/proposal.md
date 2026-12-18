## Why

`scripts/field/validate_recording.py` (line 235) reports the warning `no-truth` ("keine Wahrheitsmarke (truth ausser kind continuous); ohne sie gibt es keinen Positionsfehler") for every recording without a tapped `truth` line. That is right for a field walk: no marker means no position error. It is wrong for a simulator file. A `/3` recording with `session.origin` `simulated` carries one `truth` line of kind `continuous` per second, and the Positioning Lab and the benchmark compute the position error from that track (EP-101 `evaluate-continuous-truth-in-positioning-lab`). The warning is noise there, and under `--strict` it makes the command exit 1 for a good file.

Evidence (verified 2026-12-07 on `eng/integration` 9b26df39):
- `validate_recording.py`: the `marker_truths` loop skips `kind == "continuous"`, then `no-truth` is added when the list is empty and `role != "calibration"`. The origin is never read.
- `openspec/changes/evaluate-continuous-truth-in-positioning-lab/proposal.md` (EP-101) names the file as "not touched ... only noted under Open Questions"; design.md open question 2 suggests "no warning when the origin is `simulated` or `external`".
- `openspec/changes/harden-field-scripts` (EP-64) defines the rule on purpose ("continuous truth is a track, not a marker press"). That stays true for measured files.
- `recording/README.md` and `origin-resolution.json` define how to read the origin: `/2` or no session or no `origin` gives `unknown`.

The warning is therefore correct for `measured` and `unknown`, and not for `simulated` and `external` with a track. The queue idea stands.

## What Changes

- New finding severity `info` (code `truth-track`) next to `error` and `warning`. It never counts for `--strict`, for the warning count, for import notes or for exit codes.
- `check_timeline` resolves the origin with the existing `scripts/field/recording_origin.py` like every other reader and counts `truth` lines of kind `continuous` as track points.
- Rule: no tapped truth, role not `calibration`, origin `simulated` or `external`, at least one track point: no `no-truth`, one `truth-track` info with origin and point count (for example "Wahrheitsspur: 120 Punkte (kind continuous), Herkunft simulated; keine getippten Marker"). Every other case keeps `no-truth` exactly as today (`measured`, `unknown`, a track-less simulated file, role `evaluation`).
- `Stats` gets `track_points`; `--json` gets `trackPoints` in `stats` and a list `infos`; text output prints `Info [truth-track] ...`.
- README table and the module docstring name the new info.

## Capabilities

### Modified Capabilities
- `field-recording-validation`: requirement "Recording quality problems are reported as warnings" (capability of EP-64, not yet archived).

## Impact

- Files: `scripts/field/validate_recording.py`, `scripts/field/test_validate_recording.py`, `scripts/field/README.md`. Lane `field`. Nothing else is touched: not `check_recording_anonymized.py` (EP-03), not `anonymize_recording.py` (EP-65), not `tools/sim-lab/**`, backend, app.
- Depends on EP-64 (merged; defines `no-truth`) and EP-03 (origin). Soft EP-101 (the reason). Cloud class 1 (Python `unittest`, Linux).
- Archive order: EP-64 `harden-field-scripts` must be archived before this change (human step; the MODIFIED text copies its requirement in full, as `add-layout-version-retention` does for EP-47).
- Shared file: `README.md` in `scripts/field/` is also edited by EP-65; the lane rule allows one writing change at a time.
- Not in it: a new error or a rule on the track quality (spacing, gaps, range), validating the track against the layout, changing `no-truth` for `measured` or `unknown`, making `no-truth` an error for role `evaluation` (open question Q3 of EP-64).
