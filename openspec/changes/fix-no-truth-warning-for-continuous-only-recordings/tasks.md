## 0. Preconditions

- [x] 0.1 `scripts/field/validate_recording.py` has the `no-truth` rule with `marker_truths` and `role` (EP-64 merged). If not, stop.
- [x] 0.2 Read `recording/README.md` section on origin resolution, `recording/schema/origin-resolution.json` and `scripts/field/recording_origin.py` (`origin_of_records`).
- [ ] 0.3 (Mensch: offen beim Abschluss) Archive order (human step): this change MODIFIES a requirement of EP-64 `harden-field-scripts`, which must be archived first. The MODIFIED text copies EP-64's requirement in full and only appends the origin sentences. Before archiving, diff it against EP-64's current delta and note differences in the PR under "Deviations". EP-64's own files are not edited.

## 1. Tests first (expected to fail until section 2)

- [x] 1.1 In `scripts/field/test_validate_recording.py` add one test per scenario of the modified requirement: simulated track (info, message has `40 Punkte` and `simulated`), external track, measured track keeps `no-truth`, unknown origin (`/2` session, no session, `origin` `"lab"`) keeps `no-truth`, simulated without truth keeps `no-truth`, role `calibration` stays silent, info does not fail `--strict` (use `vr.main` with a temp file, 40 s of measurements so `short-recording` does not fire), `--json` has `infos` and `stats.trackPoints`, output is deterministic. Build lines with the existing helpers (`truth(..., kind="continuous")`, `session(...)`); add an `origin` and `schema` argument to the session helper if it has none.
- [x] 1.2 Keep `test_continuous_truth_does_not_silence_no_truth_or_move` unchanged (no session means `unknown`).
- [x] 1.3 Run `python3 -I -m unittest scripts/field/test_validate_recording.py` from the repo root: the new tests fail, the old ones pass.

## 2. Implementation

- [x] 2.1 In `validate_recording.py` add `INFO = "info"`, `TimelineReport.infos`, and `Stats.track_points: int = 0` (last field).
- [x] 2.2 Import `origin_of_records` from `recording_origin` (same directory, like `anonymise_steps.py`; check that `python3 -I scripts/field/validate_recording.py` still imports it), resolve the origin once from `[obj for _, obj, _, _ in parsed]`, and count continuous truth lines in the existing truth loop. No new resolver.
- [x] 2.3 Replace the single `no-truth` condition per design D3/D4 (`marker_truths` empty, role not `calibration`: info for `simulated`/`external` with track points, otherwise the unchanged warning).
- [x] 2.4 `main()`: label `Info`, no effect on `ok`, `--strict` or the summary; `_document()` adds `infos` and `stats.trackPoints`. Leave `notes_for_report` on warnings only.
- [x] 2.5 Update the module docstring (list of codes) and the `scripts/field/README.md` table: row `truth-track` (Info), and the `no-truth` row ("... ausser bei Herkunft simulated/external mit Wahrheitsspur").

## 3. Verification

- [x] 3.1 `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` passes (conformance test over generators and `recording/schema/samples/valid` unchanged).
- [x] 3.2 `grep -rn "trackPoints\|\"warnings\"" scripts tools --include=*.py --include=*.ts` shows no consumer broken by the new keys.
- [x] 3.3 Run the validator on one generated simulated-style file built in a temp folder and quote the output in the PR. Label it `simulated`, not measured.
- [x] 3.4 `npx -y @fission-ai/openspec@1.3.1 validate fix-no-truth-warning-for-continuous-only-recordings --strict` and `validate --all --strict` pass.
