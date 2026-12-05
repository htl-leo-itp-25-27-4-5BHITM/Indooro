## 0. Preconditions

- [ ] 0.1 Check the starting state: `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` passes.
- [ ] 0.2 Lane: `docs/engineering/backlog.yaml` defines `field` once (added by EP-64 or by this change's backlog entry; do not define it twice). No other `field`-lane change is in progress (EP-64 `harden-field-scripts`: if it is, wait or rebase on `eng/integration` after it merges; `git log --oneline origin/eng/integration -- scripts/field | head`). Create branch `eng/add-recording-anonymisation-tool` from `eng/integration`.
- [ ] 0.3 Verify that no consumer needs wall-clock `t`: `grep -rn "timeIntervalSince1970\|datetime\|fromtimestamp\|time.time" scripts/field/*.py tools/beacon-lab/src/data swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation | grep -v test`; every hit that reads recording `t` must use only differences or the minimum. If one does not, stop and report instead of enabling the step.
- [ ] 0.4 Check EP-03 state: `ls recording/schema/indooro-recording-3.schema.json` and `grep -n 'indooro-recording/3' scripts/field/check_recording_anonymized.py`. Groups 1 to 3 need only `/2`; group 4 needs both to exist (otherwise leave group 4 open and say so in the hand-over).

## 1. Tests first (`/2`, Python standard library only)

- [ ] 1.1 Create `scripts/field/test_anonymise_steps.py` with failing tests for the pure functions of design D2 to D7: `drop_denied_keys` (top level and `plan[]`, counts per key, values never in the result), `shift_time_to_zero` (minimum becomes 0.0, spacing within 1e-6, bool and non-number untouched, no numeric `t` gives count 0), `pseudonymise_scan_ids` (distinct, no identity mapping, same input same output, range 0..65535, seed reproducible, two different seeds differ), `drop_scan_lines`, `coarsen_session` (`iPhone15,3` to `iPhone`, `iOS 18.1.1` to `iOS 18`, `arm64` unchanged, simulated/external untouched), `provenance_guard` (each rule of design D5 has one failing case: session count, a non-coarsenable session key, origin, marker sequence, line count, time spacing).
- [ ] 1.2 Create `scripts/field/test_anonymize_options.py` with failing CLI tests (use `main(argv)` with `tempfile`, pattern of `test_anonymize_recording.py`): every scenario of `specs/recording-anonymisation/spec.md` (default byte-identical golden over `scripts/field/fixtures/synthetic`, import unchanged, time relative, scan pseudonymise/drop, seed without pseudonymise exit 2, coarsen, denied key exit 1 without and 0 with the option, manifest content and the "no removed value in manifest text" assertion, existing manifest exit 2, manifest write failure removes output, remaining violation writes nothing, idempotence of `--time relative` run twice).
- [ ] 1.3 Verify red: `python3 -I -m unittest discover -s scripts/field -p 'test_anonymi*.py'` fails only because the new module and options do not exist (existing `test_anonymize_recording.py` stays green and unchanged).

## 2. Pure steps module

- [ ] 2.1 Create `scripts/field/anonymise_steps.py` (module docstring in German like the neighbours, standard library only, no file access): `AnonymiseOptions`, `AnonymiseResult`, the step functions of group 1.1 and `provenance_guard`, import `DENIED_KEYS` from `check_recording_anonymized`.
- [ ] 2.2 Make 1.1 green: `python3 -I -m unittest discover -s scripts/field -p 'test_anonymise_steps.py'`.

## 3. CLI, manifest, documentation

- [ ] 3.1 Edit `scripts/field/anonymize_recording.py`: parse the new options with `argparse` (positional `IN OUT` kept), keep `anonymize_line` and `anonymize_lines(lines)` with unchanged signature and result, add `anonymise(lines, options)` that applies the steps in the order of design D2, runs `provenance_guard`, then `check_lines`; add manifest building and writing (design D8: pre-check both targets, write output with mode `"x"`, then manifest, remove output on manifest failure); exit codes per D9.
- [ ] 3.2 Make 1.2 green: `python3 -I -m unittest discover -s scripts/field -p 'test_anonymize_options.py'`.
- [ ] 3.3 Run the whole directory: `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` (all existing tests unchanged and green, `import_recordings` tests included).
- [ ] 3.4 End-to-end on Linux with the stub: `python3 -I scripts/field/anonymize_recording.py scripts/field/fixtures/synthetic/<one file> "$TMPDIR/rel.jsonl" --time relative --scan-ids pseudonymise --seed 1 --coarsen-session`, then `analyze_walk.py` (stub variant used in `test_analyze_walk.py`) on the original and on `rel.jsonl`; metrics equal. Add this as a test in `test_anonymize_options.py` if `test_analyze_walk.py` has a reusable helper, else document the manual command in the README.
- [ ] 3.5 Edit `scripts/field/README.md`: new section "Anonymisierung" in German: what is removed by default, what stays and why (layout beacon ids, truth positions, scenario, role, provenance), each option with one example, the manifest fields, the seed warning, "nicht fuer Kalibrierung mit Geraetemodell" for `--coarsen-session`, exit codes. Do not edit other sections (EP-64 may).

## 4. `/3` recordings (after EP-03 is merged)

- [ ] 4.1 Add tests to `test_anonymize_options.py` for `/3` samples (use the files under `recording/schema/samples/valid/` of EP-03: one `measured`, one `simulated`, one `external`): provenance guard passes with all options, `source` block identical, `receiver` equal to `deviceModel` after coarsening for `measured`, checker passes, manifest origin matches.
- [ ] 4.2 Fix what these tests show in `anonymise_steps.py` only; do not edit `check_recording_anonymized.py` (EP-03 owns it).

## 5. Final verification

- [ ] 5.1 `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` green.
- [ ] 5.2 `git diff --stat origin/eng/integration -- scripts/field` shows only `anonymize_recording.py`, `anonymise_steps.py`, the two new test files and `README.md`; `git diff origin/eng/integration -- scripts/field/check_recording_anonymized.py scripts/field/import_recordings.py` is empty.
- [ ] 5.3 `npx -y @fission-ai/openspec@1.3.1 validate add-recording-anonymisation-tool --strict` passes.
- [ ] 5.4 (Lokal: macOS/Xcode) Replay one shifted and one original synthetic recording with `swift test --filter FieldExportTests/testFieldReplayOfSingleRecording` and compare the metrics (design risk 1).
- [ ] 5.5 (Mensch: team) Answer open questions Q1 to Q3 of `design.md`; no code waits for them.
