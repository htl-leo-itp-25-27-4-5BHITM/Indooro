## 0. Preconditions

- [ ] 0.1 Confirm `add-simulation-lab-core` (EP-08) is merged: `ls tools/sim-lab/pyproject.toml tools/sim-lab/indooro_sim/{rng,params,scenario,recording,cli}.py tools/sim-lab/scenarios/schema/indooro-sim-scenario-1.schema.json`. If missing, stop and report BLOCKER (status stays `ready-after-deps`).
- [ ] 0.2 Confirm `extend-recording-format-provenance` (EP-03) is merged and accepts `step` and `heading` lines with the `/2` fields: `ls recording/schema/indooro-recording-3.schema.json`, then `grep -n -i -E '"(step|heading)"' recording/schema/indooro-recording-3.schema.json`. Check that the `heading` schema accepts `accuracy` -1 (design D4 invalid zone; `MotionTracker.recordHeading` rejects it, which is the point) and that `session.source` needs no new field for this change (provenance goes to `world.json` and the hash, design D6). Otherwise stop and report.
- [ ] 0.3 Map names: read `rng.py` (`STREAM_ID`, `stream`), `params.py` (`ParamSpec`, `PARAMS`), `scenario.py`, `recording.py` (sort key, parameter hash, `world.json`), `cli.py`, `walker.py` (`Walk.pose`, `Walk.speed`) and write the real names into the PR note; adjust the task names below if EP-08 deviated from its design. Pick the next free `STREAM_ID` for `motion` (design D2).
- [ ] 0.4 Record the starting state: `git log -1 --format=%H`, `python3 --version` (>= 3.11), `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]"`, `pytest tools/sim-lab/tests -q` (must be green before any edit).
- [ ] 0.5 Create branch `eng/add-motion-simulation-for-pdr` from `eng/integration`; run `npx -y @fission-ai/openspec@1.3.1 validate add-motion-simulation-for-pdr --strict`.

## 1. Parameters and randomness (tests first)

- [ ] 1.1 Extend `tools/sim-lab/tests/test_rng.py`: stream `motion` with keys `person`, `step`, `heading` is deterministic, independent of the other streams, and unaffected by adding a beacon key to the BLE streams. Expect failure first.
- [ ] 1.2 Add `STREAM_ID["motion"]` to `tools/sim-lab/indooro_sim/rng.py` (design D2). Run `pytest tools/sim-lab/tests/test_rng.py -q`.
- [ ] 1.3 Add `tools/sim-lab/tests/test_motion_params.py`: every parameter of design D5 is registered with unit, nominal, range and class `assumption`; the three profile files exist and every value lies inside its range; out-of-range override raises the error that the CLI maps to exit code 2 and names the parameter.
- [ ] 1.4 Register the motion parameters in `indooro_sim/params.py` (group `motion`) and create `tools/sim-lab/scenarios/motion/{nominal,pessimistic,optimistic}.json` (middle, unfavourable, favourable ends; pessimistic also `heading_dropout_prob` 0.05 and `false_step_rate_hz` 0.02). Run the test of 1.3.

## 2. Step stream (tests first)

- [ ] 2.1 Write `tools/sim-lab/tests/test_motion_steps.py` with the scenarios of the spec: only a `steps: 0` line when standing; mean final count within tolerance of `L/step_length*(1-p_miss)` over 200 seeds; `cart_p_miss`; monotone `steps` and `distance`; latency and batching with `step_latency_sd` 0; counter reset; line keys equal to the app record keys. Measure the standard errors once and write the 4-sigma tolerance next to each assertion. Expect failure.
- [ ] 2.2 Implement the step part of `tools/sim-lab/indooro_sim/motion.py` (design D3): cumulative path length grid, thresholds, detection, false steps, latency, batching, distance, counter reset. Pure functions taking a `Walk`, the resolved parameters and the streams; no wall clock, no global state.
- [ ] 2.3 Run `pytest tools/sim-lab/tests/test_motion_steps.py -q` until green.

## 3. Heading stream (tests first)

- [ ] 3.1 Write `tools/sim-lab/tests/test_motion_heading.py`: bearing convention (+x gives 90, up gives 0, with `north_offset_deg` 0), north offset 30, turn response of the lag filter, bounded OU drift (standard deviation and maximum), noise standard deviation, disturbance zone bias and accuracy, `invalid` zone gives `accuracy` -1, dropout rate (binomial interval), `facingBearingDeg` for a walk that never moves, degrees in [0, 360). Expect failure.
- [ ] 3.2 Implement the heading part of `motion.py` (design D4): bearing from `Walk.pose` direction `atan2(dx, -dy)`, circular first-order lag, person bias, OU drift, noise, zones, offset, dropouts, rounding to 2 decimals.
- [ ] 3.3 Run `pytest tools/sim-lab/tests/test_motion_heading.py -q` until green.

## 4. Scenario, recording, CLI integration

- [ ] 4.1 Write `tools/sim-lab/tests/test_motion_integration.py`: no motion key gives output byte-identical to the EP-08 golden digest (`straight`, seed 1, testroom); with `--motion nominal` the lines after removing `step`, `heading` and the session line are byte-identical to the BLE-only run; the hash differs; `world.json` has the effective motion parameters; CLI `--motion off` overrides the file; unknown `motion` key and out-of-range value give exit code 2; BLE plan change leaves motion lines unchanged; rerun is byte-identical; sort order truth, heading, step, measurement on equal `t`.
- [ ] 4.2 Extend `scenarios/schema/indooro-sim-scenario-1.schema.json` with the optional `motion` object (`profile`, parameter overrides, `cart`, `facingBearingDeg`, `disturbanceZones[]`) and the event kind `step_counter_reset` (`atS`); keep `additionalProperties: false`. Extend `indooro_sim/scenario.py` to resolve profile and overrides.
- [ ] 4.3 In `indooro_sim/recording.py` call `motion.py` when resolved motion is on, merge lines with the sort key of design D7, add the `motion` section to `world.json`, include motion parameters in the parameter hash only when motion is on. In `indooro_sim/cli.py` add `--motion PROFILE|off` to `generate`. Run the tests of 4.1.
- [ ] 4.4 Write the five catalogue files `tools/sim-lab/scenarios/motion-{straight,pause-tour,undercount-cart,compass-disturbed,north-offset}.json` (design D8) and extend `tests/test_catalogue.py`: generate each on `builtin:demo-supermarket` and `builtin:testroom` with seed 1, validate against `recording/schema/indooro-recording-3.schema.json`, check walkability and that heading and step lines exist.
- [ ] 4.5 Add a golden digest test for `motion-straight`, seed 1, testroom (separate from the EP-08 digest) and a performance check (600 s walk with motion adds less than 2 s over the BLE-only run; provisional, print the measured time).

## 5. Documentation

- [ ] 5.1 Extend the `docs/MODEL.md` generator (`simlab describe params --markdown`) with the motion group and add a hand-written section "Motion simulation" (conventions of design D4, error model, profiles, limits of design D9). Regenerate and make the drift check green.
- [ ] 5.2 Add `simlab describe limits` text for motion; update `tools/sim-lab/README.md` with `simlab generate motion-straight --seed 1 --out /tmp/x` and the sentence that all motion data is `simulated` and every parameter is an assumption.

## 6. Verification and hand-over

- [ ] 6.1 Run `pytest tools/sim-lab/tests -q`; run `simlab generate motion-straight --seed 1 --out $(mktemp -d)` twice and diff the outputs; run `npx -y @fission-ai/openspec@1.3.1 validate add-motion-simulation-for-pdr --strict` and `validate --all --strict`.
- [ ] 6.2 Tick finished tasks; write the PR note (names mapped in 0.3, tolerances chosen, measured generation times, open questions); set `status: review` in `docs/engineering/backlog.yaml`.
- [ ] 6.3 (Lokal: macOS/Xcode) Replay one generated file (`motion-straight`, seed 1) with the Swift replay once with `motionAided` off and once on, to confirm the app decodes the lines; do not report accuracy as a result, the data is `simulated` and the flag stays off.
- [ ] 6.4 (Mensch: team) Decide open question 1 (which real recordings calibrate latency, batching and compass accuracy) and check the parameter table in `docs/MODEL.md`.
