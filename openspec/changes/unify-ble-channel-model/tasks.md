## 0. Preconditions

- [x] 0.1 Confirm EP-08 is merged: `ls tools/sim-lab/pyproject.toml tools/sim-lab/indooro_sim/params.py tools/sim-lab/indooro_sim/rng.py tools/sim-lab/tests .github/workflows/sim-lab.yaml`. If one is missing, stop and report BLOCKER (hard dependency).
- [x] 0.2 Lane check: `git branch -r | grep -E 'eng/(extend-recording-format-provenance|extend-positioning-lab-for-benchmarks)'` and the `status` of EP-03 and EP-11 in `docs/engineering/backlog.yaml`. Groups 4 (`tools/beacon-lab`) and 5 (`scripts/field`) start only while no change of that lane is `in-progress`; otherwise do groups 1 to 3 and 6, leave 4 and 5 unticked and say so in the PR.
- [x] 0.3 Create branch `eng/unify-ble-channel-model` from `eng/integration`; run `npx -y @fission-ai/openspec@1.3.1 validate unify-ble-channel-model --strict`.
- [x] 0.4 Re-read the legacy constants and correct `design.md` D2/D3 if a number differs: `grep -n "trueRssiAt1m\|truePathLossExponent\|shadowingStdDb\|packetLossProb\|sensitivityDbm\|beaconBiasStdDb" tools/beacon-lab/src/data/synthetic.ts`, `sed -n 40,62p tools/beacon-lab/src/planning/simulate.ts`, `grep -n "TX_POWER_AT_1M\|PATH_LOSS_EXPONENT\|RSSI_SIGMA_DB\|rssi_sigma_db\|max(0.3" scripts/field/make_synthetic_*.py`, `sed -n 1,60p tools/sim-lab/indooro_sim/params.py`.
- [x] 0.5 Run the baselines and note results in the PR: `cd tools/beacon-lab && npm ci --no-audit --no-fund && npm run typecheck && npm test`; `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'`; `cd tools/sim-lab && python -m pytest -q`.

## 1. Golden outputs first (no production change)

- [x] 1.1 Add `tools/beacon-lab/src/channel/golden.test.ts`: for each id in `SCENARIOS` call `defaultScenarioConfig(id)` and `generateSyntheticRun` on `createDemoCampaign().campaign` (roles as in `createDemoCampaign`), compute `fnv1aHex(stableStringify(run.samples))` and compare with a literal hash table. Write the table by running the test once on the unchanged code and pasting the values; commit the test and the table before any other change.
- [x] 1.2 In the same file add the placement golden: `simulate(defaultSimInput(plan, beacons))` on the demo plan with `settings.seed` 1 and `stride` 4, hash the per-cell results the same way; add one case with `obstaclePenaltyDb` 4 so the count path is covered.
- [x] 1.3 Add to `scripts/field/test_make_synthetic_recordings.py` a test that writes `write_all` to a temporary directory and compares each file's sha256 with a literal table, and to a new `scripts/field/test_make_synthetic_walk.py` a test that runs `make_synthetic_walk.py` into a temporary directory and asserts byte equality with the committed files in `swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/`. Record the hash tables from the unchanged code.
- [x] 1.4 Run all three suites; they must pass on unchanged code. Commit `test(channel): pin generator output before unification`.

## 2. Channel directory, profiles, vectors, reference (tests first)

- [x] 2.1 Create `channel/README.md`: purpose, the terms and units of the model, the name mapping table of design D2, the generator table (generator, profile, modelled terms, not modelled), the rounding rule (half to even), the separation rule (generators only), the label rule, the commands of group 7, and the rule "a change of a rule changes vectors, reference and every adopting implementation together".
- [x] 2.2 Write `channel/profiles/indooro-channel-profiles.schema.json` (JSON Schema draft 2020-12; required fields as in design D3, `origin` const `simulated`, `sourceClass` enum) and `channel/vectors/indooro-channel-vectors.schema.json` (design D4: `schema`, `toleranceDb`, `cases[]` with `id` unique pattern `^[a-z0-9-]+$`, `terms`, `provenance` enum `hand-derived`, `params`, `input` with `kind` enum `meanRssi|received|quantize`, `expected`).
- [x] 2.3 Write `channel/vectors/mean-model.json` with at least 20 hand-derived cases: the numbers listed in design D4 (reference distance for three exponents, the 10 m, 100 m, 0.1 m clamp, 4 m with n 2.3, `per_metre` 1.5 m and capped 15 m, `count` 2 and 5 crossings, body 0/90/100/135/180 degrees, offsets sum, received at -95.0 and -95.1, quantise four ties and non-ties). Write the expected values on paper first, then run the reference (2.6); if they disagree decide by the formulas in `README.md` and note each such case in the PR.
- [x] 2.4 Write `channel/vectors/statistics.json` (schema `indooro-channel-statistics/1`): per term (`fast_fading`, `shadow_field`, `packet_loss`, `beacon_offset`) the quantity, `draws`, `toleranceStdErrors` (4), and the parameter values; no seeds (each language chooses its own).
- [x] 2.5 Write `channel/profiles/indooro-channel-profiles.json` with `lab-synthetic`, `lab-placement`, `field-testroom` (values from task 0.4) and a placeholder `sim-default` that task 3.2 generates.
- [x] 2.6 Add `channel/reference/channel_model.py` (standard library only, pure functions `mean_rssi`, `obstacle_loss`, `body_loss`, `is_received`, `quantize`), `channel/reference/run_vectors.py` (`--check`, `--case <id>`, built-in validator for the two schemas, exit 1 on any failure, prints skipped ids) and `channel/reference/test_channel_model.py` (`unittest`: one test per spec scenario, schema validity of both files, malformed vector must fail, profile `origin` and `sourceClass` checks, README table has no "measured" row).
- [x] 2.7 Run `python3 -I -m unittest discover -s channel/reference -p 'test_*.py' -v` and `python3 -I channel/reference/run_vectors.py --check`; both exit 0.

## 3. sim-lab conformance (no change to `signal.py` behaviour)

- [x] 3.1 Add `tools/sim-lab/tests/test_channel_vectors.py`: for each `meanRssi` case that uses only modelled terms, build `SignalParams` from the case `params`, compute with `indooro_sim.signal.path_loss_rssi`, `body_loss` (user at origin, heading 0, beacon at the angle), the obstacle models (grid stub returning the case's length or crossings) and offsets; compare within `toleranceDb`. `received` cases use the comparison of `SignalSimulator.packets` (`rssi >= sensitivity_dbm`) through a one-beacon stub; `quantize` cases use the same expression as `ios_ranging`. Expected: pass on the unchanged `signal.py`; a failing case is a finding, record it in the PR and in `channel/README.md` as a declared divergence (do not change `signal.py` in this change).
- [x] 3.2 Add `channel/reference/export_sim_default.py` (imports `indooro_sim.params.PARAMS`, writes the `sim-default` profile into the profile file with sorted keys, `--check` compares without writing) and `tools/sim-lab/tests/test_channel_profile_drift.py` that runs the check. Run it once to fill `sim-default`; commit the generated block.
- [x] 3.3 Add `tools/sim-lab/tests/test_channel_statistics.py` for the moments of `statistics.json` (fast fading, shadow field with the correlation at `d_corr_m`, packet loss, beacon offset) with fixed seeds; tolerance from the file. If EP-08 already has such tests (`tests/test_signal_statistics.py`), reuse their helpers and only add the check that the thresholds equal the vectors file.
- [x] 3.4 Add `tools/sim-lab/tests/test_channel_separation.py`: `indooro_sim/estimators.py` does not import `params` or read the profile file (parse with `ast`).
- [x] 3.5 Run `cd tools/sim-lab && python -m pytest -q`; add `'channel/**'` to the path filters of `.github/workflows/sim-lab.yaml`.

## 4. Lab adoption (`tools/beacon-lab`; lane check of 0.2)

- [x] 4.1 Write `tools/beacon-lab/src/channel/model.test.ts` first: loads `../../../../channel/vectors/mean-model.json` with `readFileSync(new URL(..., import.meta.url))` as the existing tests do, runs every case whose terms the lab models (`log_distance`, `obstacle_count`, `received`, `quantize`) within `toleranceDb`, lists skipped ids; the statistics test for fast fading and packet loss with `mulberry32`/`gaussian` from `src/core/random.ts`; the profile-equality tests (default `base` values of `defaultScenarioConfig` equal `lab-synthetic`; `DEFAULT_SIM_MODEL` equals `lab-placement`); the separation test (`src/core/defaults.ts` text has no `channel` import).
- [x] 4.2 Implement `tools/beacon-lab/src/channel/model.ts` (design D8: `meanPathLossRssi`, `obstacleLossDb`, `isReceived`, `quantizeRssi` half to even) and `src/channel/profiles.ts` (imports the profile JSON with `resolveJsonModule`, typed, `getProfile(id)`); make `model.test.ts` pass.
- [x] 4.3 In `src/data/synthetic.ts` replace only the term `cfg.trueRssiAt1m - 10 * cfg.truePathLossExponent * Math.log10(Math.max(d, 0.1))` by a call that returns the identical floating-point value (same operations, same order), and the final rounding by `quantizeRssi`; keep config field names. In `src/planning/simulate.ts` do the same for the `mean[j]` line. Do not touch noise, bias, spike, timeline code.
- [x] 4.4 Run `golden.test.ts` (task 1.1/1.2) unchanged: it must pass. If a hash differs, stop: record the sample that differs and decide by design D5 (open question 4); never edit the golden table to get green.
- [x] 4.5 Update `tools/beacon-lab/docs/SYNTHETIC_DATA.md` and `tools/beacon-lab/docs/PLACEMENT_SIMULATION.md`: name the profile, the common parameter names, and link `channel/README.md`; state the terms the lab generator does not model.
- [x] 4.6 Run `cd tools/beacon-lab && npm run typecheck && npm test && npm run build`; add `'channel/**'` to the path filters of `.github/workflows/beacon-lab.yaml`.

## 5. Field-script adoption (`scripts/field`; lane check of 0.2)

- [ ] 5.1 Add a test in `scripts/field/test_make_synthetic_recordings.py` that the module constants `TX_POWER_AT_1M`, `PATH_LOSS_EXPONENT` and the default sigma equal the `field-testroom` profile, and the same in `test_make_synthetic_walk.py`.
- [ ] 5.2 In both generator scripts replace the three literals by values read from `channel/profiles/indooro-channel-profiles.json` (path from `Path(__file__).resolve().parents[2] / "channel" / "profiles"`; standard library `json` only; fail with a clear error if the file or the profile is missing). Keep `HEAR_RANGE_M`, `SPEED_MPS`, tick and seed constants and the random streams as they are.
- [ ] 5.3 Run `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'`; the golden tests of task 1.3 must pass unchanged. Add `'channel/**'` to the path filters of `.github/workflows/field-tools.yaml`.

## 6. Workflow and docs

- [x] 6.1 Add `.github/workflows/channel-model.yaml` modelled on `.github/workflows/spatial-model.yaml` (path filter `channel/**` and the workflow file; steps: reference unit tests, `run_vectors.py --check`).
- [ ] 6.2 Add one paragraph to `tools/sim-lab/docs/MODEL.md` (EP-08) pointing to `channel/README.md` as the cross-tool definition; add the generator table to `channel/README.md` if not yet complete.
- [ ] 6.3 `docs/engineering/backlog.yaml`: set `status: review` for this change in the final commit (as the guide says).

## 7. Final verification

- [ ] 7.1 `npx -y @fission-ai/openspec@1.3.1 validate unify-ble-channel-model --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 7.2 `python3 -I -m unittest discover -s channel/reference -p 'test_*.py' -v` and `python3 -I channel/reference/run_vectors.py --check`.
- [ ] 7.3 `cd tools/sim-lab && python -m pytest -q`.
- [ ] 7.4 `cd tools/beacon-lab && npm ci --no-audit --no-fund && npm run typecheck && npm test && npm run build`.
- [ ] 7.5 `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'`.
- [ ] 7.6 `git diff --stat origin/eng/integration -- swift backend admin-ui api` is empty (no product code touched); `git diff origin/eng/integration -- swift/indooro-EinkaeuferFinal/NavigationFixtures` is empty (fixtures byte-identical).
- [ ] 7.7 PR description: golden hashes unchanged (state it), skipped vector cases per implementation, declared divergences found in 3.1, open questions 1 to 4 of `design.md`.
