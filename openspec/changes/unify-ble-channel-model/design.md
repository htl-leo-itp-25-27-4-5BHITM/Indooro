## Context

Verified state of the four generators (see proposal table). Details that matter for the design:

- `signal.py` clamps the distance with `d0_m` 0.3 (`path_loss_rssi`), cuts at `sensitivity_dbm` with `rssi >= sensitivity` (a packet exactly at the limit is received), aggregates a 1 s window with `round_half_up(np.mean(...))` (`observation.py`, `floor(x + 0.5)`, documented in MODEL.md; found at implementation time: the first draft of this design wrongly said Python `round`, half to even).
- `synthetic.ts` computes `trueRssiAt1m - 10 * n * Math.log10(Math.max(d, 0.1)) + pb.bias + shadow + spike`, cuts with `if (value < sens) continue` (same boundary as Python), then `Math.round` and clamps to [-105, -30] (rounds half up). Its config object is serialised with `stableStringify` and hashed into the run id and `provenance.sha256`, so renaming a config field changes ids.
- `simulate.ts` computes `model.rssiAt1m - 10 * n * Math.log10(dm) - pen` with `dm = max(distance, 0.1)` and `pen = crossed * obstaclePenaltyDb`, then adds `shadowingStdDb * noise(seed, cellKey, k, beaconHash)`. The hashed per-(cell, epoch, beacon) noise gives common random numbers across plan variants; that property is used by `variants.ts` and must stay.
- The field scripts compute `TX_POWER_AT_1M - 10 * PATH_LOSS_EXPONENT * math.log10(max(0.3, d)) + gauss(0, sigma)` and `int(round(...))`. Their output is committed: `swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl` and the files made by `make_synthetic_recordings.py`; Swift replay tests read them.
- Estimator-side constants that look like channel constants but are not generators: `core/defaults.ts` `DEFAULT_PATH_LOSS` (-72, 2.8), `StabilizedNavigationConfig.swift`, `PositioningPipeline.swift`, `tools/sim-lab/indooro_sim/estimators.py` (`p1m` arguments), `Beacons/test_distance.js`. AD-6 anti-circularity: simulator and estimator never share parameter objects.
- The `spatial/` directory (EP-02) is the precedent: normative README, JSON vectors with a schema, a standard-library Python reference with `run_vectors.py --check`, one CI workflow with a path filter, adoption per consumer.

## Goals / Non-Goals

Goals: one written definition of the channel terms and their names; one place for parameter profiles; executable conformance for the deterministic part in Python and TypeScript; statistical conformance for the random terms; the existing generators produce exactly the same output as before, from the shared definition.

Non-goals: new physics; changing any default number; unifying random number generators; touching estimators; replacing the committed fixtures; a runtime dependency of the lab on the Python package; claiming any profile is measured.

## Decisions

### D1 One definition, not one implementation

Alternatives: (a) make the TypeScript lab call the Python simulator (needs a Python process in a browser tool: no); (b) port `signal.py` to TypeScript in full (two big implementations, still two); (c) one data definition (profiles) plus conformance vectors for the deterministic part, and each language keeps a small implementation of the mean model. Chosen: (c). The mean model is about 30 lines per language; vectors make drift visible. This is the AD-4 pattern.

### D2 Common parameter names

Profiles use the `SignalParams` names of EP-08 in snake case, because that registry is the most complete: `p1m_dbm`, `path_loss_n`, `d0_m`, `sigma_shadow_db`, `d_corr_m`, `sigma_fast_db`, `obstacle_model` (`none` | `per_metre` | `count`), `shelf_loss_db`, `max_shelf_loss_db`, `shelf_loss_db_per_m`, `body_loss_db`, `device_offset_db`, `beacon_offset_sigma_db`, `loss_base`, `sensitivity_dbm`. Mapping of legacy names (documented in `channel/README.md` and tested):

| Legacy | Common name | Note |
|---|---|---|
| lab `trueRssiAt1m`, `rssiAt1m`; field `TX_POWER_AT_1M` | `p1m_dbm` | |
| lab `truePathLossExponent`, `pathLossExponent`; field `PATH_LOSS_EXPONENT` | `path_loss_n` | |
| lab `shadowingStdDb` (synthetic and placement), field `rssi_sigma_db` | `sigma_fast_db` | i.i.d. per packet (or per epoch); NOT `sigma_shadow_db`. This is the one naming correction; the numbers stay. |
| lab `beaconBiasStdDb` / `pb.bias` | `beacon_offset_sigma_db` | constant per beacon |
| lab `packetLossProb` | `loss_base` | |
| lab `sensitivityDbm` | `sensitivity_dbm` | |
| lab `obstaclePenaltyDb` | `shelf_loss_db` with `obstacle_model: count` | |
| lab floor 0.1 m, field floor 0.3 m | `d0_m` | |

A profile lists only the terms its generator models; every absent term means "off", and the profile carries `modelledTerms` (array) so that a reader sees what is not represented (for example the field profile has no shelf, body or spatial shadowing).

### D3 Profile file

`channel/profiles/indooro-channel-profiles.json`, schema `indooro-channel-profiles/1` (JSON Schema next to it):

```
{ "schema": "indooro-channel-profiles/1",
  "profiles": [
    { "id": "lab-synthetic", "origin": "simulated",
      "usedBy": ["tools/beacon-lab/src/data/synthetic.ts"],
      "sourceClass": "assumption", "reason": "kept from the lab generator so that committed samples and run ids do not change",
      "modelledTerms": ["log_distance", "fast_fading", "beacon_offset", "packet_loss", "sensitivity"],
      "params": { "p1m_dbm": -70, "path_loss_n": 2.6, "d0_m": 0.1, "sigma_fast_db": 3, "beacon_offset_sigma_db": 1.5, "loss_base": 0.05, "sensitivity_dbm": -100 } },
    ... ] }
```

Profiles `lab-placement` (-72, 2.8, 0.1 m, `sigma_fast_db` 3, `obstacle_model` `count` with `shelf_loss_db` 0, sensitivity -100) and `field-testroom` (-59, 2.2, 0.3 m, `sigma_fast_db` 2.5) follow the legacy values read from the code at implementation time (task 0.4 re-reads them; if a number differs from this design, the code wins and the design is corrected). `sim-default` is generated by `channel/reference/export_sim_default.py` from `indooro_sim.params.PARAMS` (EP-08) and checked for drift by a test. Per-scenario overrides of the lab (for example `shadowingStdDb` 5 or 8, `trueRssiAt1m` -62 in the miscalibrated scenario) stay in `defaultScenarioConfig`; a scenario override is a modification of a profile and the test only asserts that the scenario's base values equal the profile.

The `sourceClass` field follows EP-08 (`literature` | `external_data` | `assumption`); legacy profiles are `assumption`. No profile is `measured` (hard limit: nothing is measured by the team).

### D4 Mean-model vectors

`channel/vectors/mean-model.json`, schema `indooro-channel-vectors/1`. Each case: `id`, `description`, `terms` (which model terms it exercises, so a generator that does not model a term skips the case and says so), `provenance` (`hand-derived`), `params` (complete, local to the case: vectors do not depend on the profile file), `input`, `expected`, and the file-level `toleranceDb` 1e-4 (the vectors are decimals derived on paper to 6 places; floating-point values are allowed here, unlike `spatial/vectors`, because RSSI is continuous). Input kinds:

- `meanRssi`: `distanceM`, optional `shelfLengthM` (obstacle model `per_metre`), `crossings` (model `count`), `bodyDeltaDeg` (angle between the user's heading and the bearing to the beacon), `offsetsDb` (sum of constant offsets). `expected.rssiDbm`. Random extras (per-element stock variation) are excluded: vectors fix them to 0.
- `received`: `rssiDbm`, `sensitivityDbm`; `expected.received` boolean (equality at the limit is received).
- `quantize`: `value`, `expected.int` with the normative rule round half to even.

Hand-derived cases (numbers derived from the formulas, written before the reference runs): at 1 m the RSSI equals `p1m` for any `n`; with `p1m` -60, `n` 2.0, `d0` 0.3: 10 m gives -80, 100 m gives -100, 0.1 m is clamped to 0.3 m and gives -49.542425; with `p1m` -65, `n` 2.3: 4 m gives -78.847380; `per_metre` 2.0 dB/m over 1.5 m gives 3.0 dB loss, over 15 m the cap `max_shelf_loss_db` 24 applies; `count` 6 dB with 2 crossings gives 12 dB, with 5 crossings the cap 24; body loss with `body_loss_db` 10: delta 0, 90 give 0, 100 gives 0.301537, 135 gives 5, 180 gives 10; offsets add; `received` at -95.0 with limit -95 is true, at -95.1 false; `quantize` -70.5 gives -70, -71.5 gives -72, -70.4 gives -70, -70.6 gives -71.

### D5 Rounding rule

Two languages round differently today (half up in JavaScript, half to even in Python). Chosen: normative half to even (the field scripts use Python `round`; the spec scenario fixes the rule). Correction found in task 3.1: the sim-lab aggregation is half UP like the lab, so it is the sim-lab that diverges on ties (`quantize-minus-71-5`, `quantize-minus-69-5`), declared in `channel/README.md` and asserted by a test; `observation.py` is not changed here. The TypeScript module exports `quantizeRssi` (half to even) and the lab uses it. A tie `x.5` needs an exactly representable value; the generators draw continuous noise, so exact ties are practically absent, and the golden test (D8) proves that no existing output changes. If the golden test finds a difference, the task stops and the finding goes to the open questions (the alternative is to keep half up for `lab-*` profiles and document it as a declared divergence).

### D6 Stochastic terms: moments, not bits

`channel/vectors/statistics.json` states, per random term, what any implementation must reproduce and with which tolerance: fast fading mean 0 and standard deviation `sigma_fast_db` (n draws, tolerance 4 standard errors, stated number of draws and fixed seeds per language); shadow field standard deviation and correlation at `d_corr_m` (normalised autocorrelation `exp(-1)` at one decorrelation distance within a stated band; only for generators that model spatial shadowing: sim-lab); packet loss rate within the binomial 99.9 % interval; beacon offset standard deviation. Each language's test uses its own seeded generator. Tolerances are computed from the sample size in the test (standard error), and the vectors file holds the factors and sizes, not magic numbers. No test compares a random draw of one language with another.

### D7 Generator declaration and separation

- `channel/README.md` has a table "generator, profile, modelled terms, not modelled" and states the rule: a generator documents what it does not model.
- AD-6 separation: a test in the lab (`src/channel/model.test.ts`) asserts that `core/defaults.ts` does not import from `src/channel/` and that `DEFAULT_PATH_LOSS` is not read from the profile file; a Python test asserts that `indooro_sim/estimators.py` does not import `params`/profiles. The placement simulator's default (-72, 2.8) equals the estimator default; this is the existing behaviour (intended: "the placement estimate uses the lab's default model") and stays, but is named in the open questions because it is a shared-model case.
- Profiles carry `origin: simulated`; nothing derived from them may be labelled measured or external.

### D8 Behaviour-preserving adoption (golden first)

For each adopting generator, before changing any code a golden test records its current output: lab generator (all eight `SCENARIOS` on the demo campaign's floor plan, plus the six runs of `createDemoCampaign`, `stableStringify` of runs hashed with the existing `fnv1aHex`/sha helper in `core/hash.ts`, the committed samples in `tools/beacon-lab/samples` where they exist), placement simulation on the demo plan (the result summary for fixed seed), field scripts (byte comparison with the committed jsonl). The refactor then replaces only the formula. If a golden hash changes, the change is wrong, not the golden (exception only with a recorded decision in the PR).

TypeScript: `src/channel/model.ts` exports `meanPathLossRssi(distanceM, p)`, `obstacleLossDb(...)`, `bodyLossDb(deltaRad, p)`, `isReceived(rssi, p)`, `quantizeRssi(x)`, and `loadProfile(id)`; `synthetic.ts` and `simulate.ts` use `meanPathLossRssi` and keep the order of additions (`mean + bias + shadow + spike`), so floating-point results are identical. Python field scripts read `p1m_dbm`, `path_loss_n`, `d0_m`, `sigma_fast_db` from the profile file by path relative to `__file__` (standard library `json`), keep their own `random.Random` streams and their own `HEAR_RANGE_M`, `SPEED_MPS` and tick constants (not channel terms).

### D9 CI

Workflow `.github/workflows/channel-model.yaml` (path filter `channel/**`, the workflow itself): schema and unit tests of the standard-library reference (`python3 -I -m unittest discover -s channel/reference -p 'test_*.py'`), `python3 -I channel/reference/run_vectors.py --check`. The sim-lab and lab suites that consume the vectors run in their existing workflows (`sim-lab.yaml` from EP-08, `beacon-lab.yaml`, `field-tools.yaml`); their path filters get `channel/**` added so that a vector change triggers them. For PRs against `eng/integration` the implementer runs the commands by hand (guide section 1b).

## Data shapes

See D3 and D4. Error cases of the reference runner: unknown schema string, a case without `provenance`, a `terms` entry that is not in the registry of terms, `params` missing a field the case needs, NaN in expected: each exits non-zero with the case id.

## Risks

- Golden tests catch accidental change but not an intended change that nobody notices: mitigated by the rule that a changed golden needs a recorded decision.
- EP-03 changes `scripts/field/make_synthetic_recordings.py` to emit `indooro-recording/3`; the golden byte test then must be rebased onto the new output, not removed. Order: this change's field task group runs after EP-03 is merged, or rebases on it.
- The renaming `shadowingStdDb` to `sigma_fast_db` is documentation and mapping only; config field names in code stay (run ids are hashed from them).
- Profile drift: a person edits `defaultScenarioConfig` and not the profile. The profile-equality test fails then; it is the intended signal.

## Migration

Additive. No schema, API, database or recording format changes. Rollback: revert; generators keep their inline formula until the revert.

## Open questions for the team

1. Should the lab profiles eventually converge numerically to `sim-default` (better physics, but changes all lab samples, run ids and the Lab tests' expectations), or stay as separate documented profiles? This change keeps them separate and does not decide it.
2. Should the field fixture generators be replaced by `simlab generate` scenarios once EP-08 can write recordings (then the committed Swift fixtures change and need a macOS check), or stay? Not decided here.
3. The placement simulator's default model equals the estimator's default model by intent. Is that the wanted behaviour for plan evaluation, given AD-6 and EP-17 (which uses sim-lab for evaluation)?
4. Rounding rule half to even versus half up for the lab profiles if the golden test shows a tie case (D5).
