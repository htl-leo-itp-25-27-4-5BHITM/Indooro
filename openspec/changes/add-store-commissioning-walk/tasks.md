## 0. Preconditions

- [ ] 0.1 Check that `add-grid-bayes-position-estimator` (EP-06) is merged and read the final `StoreRadioProfile` field names. Map the profile payload (design D11) to them. If not merged, do groups 1 to 5 and 9 only.
- [ ] 0.2 Check that `add-simulation-lab-core` (EP-08) is merged: signal model, scenario catalogue with dead, mis-placed, wrong-power beacons and device offset, recording writer for `indooro-recording/3`. Add a `swapped` scenario to the catalogue in a small change if it is missing (record this in the PR).
- [ ] 0.3 Check that `extend-recording-format-provenance` (EP-03) is merged (`session.origin`, `truth.kind`). The backlog does not list it as a dependency; it arrives through EP-08.
- [ ] 0.4 Check that `import-external-ble-datasets` (EP-10) is merged and the UJI adapter works. If not, skip task 5.4 and keep the report from simulated data only.
- [ ] 0.5 Check whether `add-positioning-benchmark-harness` (EP-09) is merged. If yes, import its metric code (design D9). If no, implement the minimal metrics and set `metricsSource: "minimal"`.
- [ ] 0.6 Read the current `scripts/field/*.py` (marker table reader, `walk_report.py`) and reuse them instead of copying. Read `MEASUREMENT_PROTOCOL.md` and keep its conventions unchanged.
- [ ] 0.7 Look up the next free Flyway version in `backend/indooro_server/src/main/resources/db/migration` on current `main` and check open pull requests (EP-14) for a competing migration. Record the chosen version in the PR.

## 1. Input reading and windows

- [ ] 1.1 Create the package `tools/sim-lab/indooro_sim/commission/` with a configuration object that holds every provisional constant of the design (names as in the design) and a unit test that asserts the defaults.
- [ ] 1.2 Implement the recording reader with the origin and format rules (requirement „Commissioning accepts only labelled recordings with known truth“). Reuse the shared reader of EP-03/EP-08.
- [ ] 1.3 Implement the site file marker table reader (reuse `scripts/field` logic) and the truth matching by name, by coordinate within 0.5 m, and free points.
- [ ] 1.4 Implement standing window building with 5 s settling, heard rule (3 samples) and per-window statistics. Test with fixtures: 65 s window, loop excluded.
- [ ] 1.5 Test the refusal cases: missing origin, mixed origins, truth by coordinate.

## 2. Model fit

- [ ] 2.1 Implement the line-of-sight shelf crossing count with the same sampling and cap as `add-grid-bayes-position-estimator` D4. Test against the conformance vectors of EP-02 if available, else against a hand-computed fixture.
- [ ] 2.2 Implement the observation model and the Huber IRLS fit with bounds, the median-zero offset constraint and the identifiability check (design D4). Use numpy/scipy only (already pinned in the sim-lab package).
- [ ] 2.3 Test parameter recovery on noise-free and noisy simulated data for several seeds; report interval coverage as a test output (scenario „Recovery on simulated data“).
- [ ] 2.4 Test the outlier window and the narrow distance range scenarios.
- [ ] 2.5 Implement the probit detection fit (design D5) with the fallback and its warning. Test the dead-beacon and no-convergence scenarios.
- [ ] 2.6 Implement the block bootstrap by marker with seed handling and `unreliable` flags. Test determinism (byte-identical JSON) and the few-marker case.

## 3. Diagnostics, coverage and refusal

- [ ] 3.1 Implement the verdicts in the specified order (design D7): insufficient data, dead, swapped, misplaced, wrong power, ok, plus unknown beacons.
- [ ] 3.2 Test each verdict on simulated scenarios of EP-08 with injected faults. Write detection and false-alarm rates per scenario and seed to a test artefact; do not assert target rates (open question 2).
- [ ] 3.3 Implement the refusal rule and `partial` status. Test with three markers and with one beacon without windows.
- [ ] 3.4 Implement the coverage map (cells, SVG, labels) and test the dead-beacon and label scenarios.

## 4. Replay accuracy

- [ ] 4.1 Implement the replay step through the benchmark runner or the minimal wrapper of the `indooro-replay` binary, for each registered strategy, with default and fitted profile (design D9). Pass the fitted profile as `StoreRadioProfile` JSON.
- [ ] 4.2 Implement validation on a second walk or time-separated held-out segments from the same receiver model, with recorded fit and validation boundaries. Test that validation samples cannot change the fit.
- [ ] 4.3 Implement `--no-replay` and the `skipped` section. Test both scenarios of the requirement „Replay accuracy compares default and fitted profile out of sample“.

## 5. Report and validation

- [ ] 5.1 Write the JSON Schema `tools/sim-lab/commission/schema/indooro-commissioning-report-1.schema.json` and the report writer (canonical JSON: sorted keys, 6 digits) and the Markdown writer with the origin label on the first lines.
- [ ] 5.2 Write the evidence envelope with receiver model, tested configuration, held-out metrics and criterion status (pass, fail or pending). Report generation can finish independently of EP-16.
- [ ] 5.3 Add the CLI `simlab commission` to `indooro_sim/cli.py` (merge carefully with the subcommands of EP-09 and EP-17), with `--seed`, `--no-replay`, `--assume-measured` and held-out recording or time-range selection.
- [ ] 5.4 Add the UJI test (static points as marker windows) that compares held-out log-likelihood of the fitted and default parameters. Mark it slow and skipped without `/research-data/`.
- [ ] 5.5 Add the robustness test with a different shadowing model (design D14, circularity guard) and assert wider intervals and no confident wrong verdict.
- [ ] 5.6 Add an end-to-end CI test: `simlab generate` for a nominal and a faulty scenario, then `simlab commission`, then schema validation. Add it to the existing sim-lab workflow.
- [ ] 5.7 Write `tools/sim-lab/docs/COMMISSIONING.md` (inputs, model, thresholds as provisional, how to read the report, limits).

## 6. Backend resource

- [ ] 6.1 Add the Flyway migration with the version of task 0.7 for `store_positioning_profile` (design D11) and the JPA entity. Key profile versions and active profile selection by store and receiver model.
- [ ] 6.2 Implement `PUT /api/stores/{storeId}/positioning-profile` with range validation and the three roles. Test 400 and 403 scenarios.
- [ ] 6.3 Implement the activation endpoint with retirement of the previous version, audit entry, origin rule (409 `PROFILE_ORIGIN_NOT_MEASURED`) and the override reason rule. Test the simulated-profile and replace scenarios.
- [ ] 6.4 Implement `GET /api/mobile/stores/{storeId}/positioning-profile` (`@PermitAll`, 404 without active profile, radio parameters only). Test the exposed-fields scenario. Require the receiver model and return 404 if that model has no active profile.
- [ ] 6.5 Update `api/openapi` and the contract tests. Run the backend test suite.

## 7. App glue

- [ ] 7.1 Add `PositioningProfileClient` and the mapping to `StoreRadioProfile` in `IndooroKit` as pure code with decoding tests that run on Linux (404, error, active profile).
- [ ] 7.2 (Lokal: macOS/Xcode) Fetch the profile after the layout fetch in the app, request the receiver model and cache it by model and layout version and pass it to the `gridBayes` strategy. Test the scenarios „No profile“ and „Active profile“.
- [ ] 7.3 (Lokal: macOS/Xcode) Optional DEBUG: write a `truth` line with `kind: anchor` and the anchor coordinate when a QR anchor is scanned, in `NavigationRecorder.swift`. Needs the `truth.kind` field of EP-03. Add a recorder test.

## 8. Walk plan (documentation)

- [ ] 8.1 Write `docs/pilot-readiness/hardware/COMMISSIONING_WALK.md` (design D2): marker rule, standing time, pocket window, roles, devices, checklist, commands for `simlab commission`, what the report may claim. German headings are allowed in this document as in the other pilot-readiness documents.
- [ ] 8.2 Add a pointer to the walk plan in `scripts/field/README.md` and `MEASUREMENT_PROTOCOL.md`; do not change the conventions those files fix.

## 9. In-store execution (not part of the cloud work)

- [ ] 9.1 (Mensch: Marker nach `COMMISSIONING_WALK.md` auslegen, Koordinaten in `sites/<site>.md` eintragen, ein Marker höchstens 3 m von jedem Beacon.)
- [ ] 9.2 (Gerät: iPhone + Beacons) Record standing windows and the fit loop, then a second held-out walk with the same receiver model. Anonymise and import both recordings (`scripts/field/import_recordings.py`).
- [ ] 9.3 (Mensch: Beacon-Beobachtungen vor Ort notieren: Etikett, Montagehöhe, sichtbar beschädigt.)
- [ ] 9.4 (Gerät: iPhone + Beacons) `simlab commission` auf der echten Aufnahme ausführen, Bericht ablegen und die Urteile `dead`, `misplaced`, `swapped` und `wrong power` vor Ort prüfen.
- [ ] 9.5 (Mensch: Profil als Entwurf anlegen, mit den Intervallen und Warnungen prüfen, danach bewusst aktivieren oder verwerfen. Ergebnis und Entscheidung festhalten.)

- [ ] 9.6 (Mensch, needs `add-staged-store-readiness` merged) Attach eligible measured held-out evidence using its FIELD_VERIFICATION policy and verify the resulting readiness state. All other tasks can finish without this integration.

## 10. Verification and hand-over

- [ ] 10.1 Run the sim-lab tests, the field script tests and the backend tests. All green.
- [ ] 10.2 Run `npx -y @fission-ai/openspec@1.3.1 validate add-store-commissioning-walk --strict`.
- [ ] 10.3 Search the repository files of this change for any claim of a store measurement and remove it (requirement „The in-store walk is documented and never reported as done without data“).
- [ ] 10.4 Write the simulated recovery, detection and false-alarm results into `tools/sim-lab/docs/COMMISSIONING.md` with the label „Modellprognose, keine Messung“.
- [ ] 10.5 Record open questions (activation role, target rates, EP-16 field names, first real walk) in the PR. Complete the field walk or move it to a follow-up before archiving. Task 9.6 can move independently to the readiness integration.
