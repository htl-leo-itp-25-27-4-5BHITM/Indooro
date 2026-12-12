## Why

Recordings of walks (JSON Lines, `indooro-recording/2`, soon `/3`) are shared with the team, committed as fixtures and fed to the Positioning Lab. A tool for this exists: `scripts/field/anonymize_recording.py` (task 4.5 of `establish-pilot-field-measurement`) with the allow-list checker `scripts/field/check_recording_anonymized.py` and the batch import `scripts/field/import_recordings.py`. The queue idea "remove or hash device identifiers and names" is therefore mostly covered: the checker already rejects device and person keys (`DENIED_KEYS`), UUID-shaped values and free text, and the anonymiser removes `layout.shopName` and renames `event.plan[].title` to `stop-<id>`. What is verified to be missing (read in the code):

- **Visit time stays in every line.** The recorder writes `t = Date().timeIntervalSince1970` (`indooroApp/Utilities/NavigationRecorder.swift`, lines 111, 188, 199, 209), so a file tells the day and minute of the store visit. Neither the anonymiser nor the checker touches `t`. All consumers use only differences or the minimum of `t` (`scripts/field/walk_report.py` `render_visit_table(reports, t0)`, `analyze_walk.py` `t0 = summary.t_first`, `stub_swift.py` `t0 = min(times)`).
- **Foreign beacon identities stay.** `scan` lines carry `major`/`minor` of iBeacons that match no layout beacon (`LINE_SPECS["scan"]`), that is identifiers of other people's or other shops' devices. The checker only requires integers.
- **Session details can be coarser.** `deviceModel` (for example `iPhone15,3`) and `os` (`iOS 18.1.1`) are kept exactly. They are not an identity, but a sharing person may want the family only. Per-device calibration (EP-35) needs the model, so this must stay a choice.
- **A recording with a denied key is rejected, not repaired.** A future recorder field such as `deviceName` makes the whole import fail (`check_recording_anonymized.py` message "verbotener Schluessel"); the person has no tool to strip it and re-check.
- **Nothing documents what was done.** The output carries no record of which steps ran, and the provenance of the result (origin, simulator source, dataset citation) is not verified to be unchanged. `extend-recording-format-provenance` (EP-03, AD-5) makes provenance fields part of the `session` line; `design.md` D8 there states that `anonymize_recording.py` copies `/3` session lines unchanged, which is right for the current steps but unguarded for new ones.

## What Changes

- New module `scripts/field/anonymise_steps.py` (pure functions, standard library): `drop_denied_keys`, `shift_time_to_zero`, `pseudonymise_scan_ids` / `drop_scan_lines`, `coarsen_session`, and `provenance_guard` (before/after comparison). No file or network access in this module.
- `scripts/field/anonymize_recording.py` gets opt-in switches: `--time relative`, `--scan-ids pseudonymise|drop`, `--coarsen-session`, `--drop-denied-keys`, `--seed N` (tests only), `--manifest PATH`. Without any switch the output is byte-identical to today's output (existing tests stay unchanged and green).
- A sidecar `<OUT>.anonymisation.json` (manifest) is written next to every output: tool id and format version, SHA-256 of input and output, line counts per type, resolved origin, list of applied steps with counts. No input file name, no mapping, no seed, no salt, no removed value. Provenance fields of the `session` line are not changed by any step except the coarsening of `deviceModel`, `os`, `receiver`; the guard fails the run (exit 1, nothing written) if any other session field, the origin, the marker sequence or the line count per type (apart from dropped `scan` lines) differs.
- `scripts/field/README.md`: section "Anonymisierung" (what is removed, what stays and why, the options, the manifest).

## Capabilities

### New Capabilities

- `recording-anonymisation`: what the anonymisation of a recording removes, what it must keep (provenance), the opt-in steps, the manifest and the failure rules.

### Modified Capabilities

None. The requirement "Field recordings are anonymized replay fixtures" in `mobile-positioning-navigation` (change `establish-pilot-field-measurement`) stays as it is; this change adds behaviour and does not weaken it.

## Impact

- New: `scripts/field/anonymise_steps.py`, `scripts/field/test_anonymise_steps.py`, `scripts/field/test_anonymize_options.py`.
- Changed: `scripts/field/anonymize_recording.py` (CLI and orchestration, `anonymize_lines` keeps its signature and default result), `scripts/field/README.md` (one section). Lane `field` is added to `docs/engineering/backlog.yaml` by this change (it did not exist; EP-64 may add it first, then this change only reuses it).
- Not changed: `check_recording_anonymized.py` (owned by EP-03 for `/3`, no new rule here), `import_recordings.py` (keeps calling `anonymize_lines(lines)` with defaults; passing options through is a later idea), CI workflow `field-tools.yaml` (already runs `unittest discover` on `scripts/field`).
- Dependencies: EP-03 `extend-recording-format-provenance` (hard). The `/2` behaviour can be built first; the `/3` session cases (origin `measured`, `simulated`, `external`) need its schema and checker. No new third-party dependency.
- Overlap and boundaries:
  - EP-64 `harden-field-scripts` (planned in parallel, same lane): it owns the recording validator (schema, gaps, clock jumps), error messages and tests of the other field scripts. This change owns the behaviour of `anonymize_recording.py` and the new module. Shared files that can conflict: `scripts/field/anonymize_recording.py` (if EP-64 touches its messages or tests), `scripts/field/README.md`. Rule: one writing session at a time in lane `field`; the second change rebases on `eng/integration`. This change keeps its tests in new files so that EP-64 test edits do not collide. The validator is not used here; the anonymiser keeps calling `check_lines`.
  - EP-47 `add-privacy-and-retention-controls`: names this change as owner of further recording anonymisation and excludes it from itself. It writes only `docs/privacy/DATA_INVENTORY.md` and backend files; no shared file. The inventory row for recordings may link to the README section added here.
  - EP-03: owns the `/3` schema and checker. Open point for it: whether the `session` line should carry an `anonymised` marker. This change does not add one (sidecar manifest instead, D5).
  - EP-25 touches `scripts/field/make_synthetic_*.py` only; no shared file.
- Cloud class 1 (Python standard library, runs on Linux in `field-tools.yaml`).
- NOT in this change: legal wording or the decision when sharing is allowed (team task, TD-15 of EP-47); anonymising audio, photos or screenshots; removing information from `truth` positions or layout geometry; changing the recorder on the iPhone; encrypting files; any network service; Android.
