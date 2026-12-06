# BLE channel model (generator side)

One written definition of how the Indooro **generators** turn a distance into an RSSI value, with common parameter
names, named parameter profiles and executable conformance vectors (decision AD-4, change `unify-ble-channel-model`,
capability `ble-channel-model`). Pattern as in `spatial/`.

Everything produced from a profile here is **simulated**. No profile and no value in this directory is a team
measurement, and none may be described as one.

## Scope and the separation rule

- The model is used by **generators** only: `tools/sim-lab` (signal simulator), `tools/beacon-lab` (synthetic runs,
  placement simulation) and `scripts/field` (synthetic recordings). Estimators never read a profile and never import
  the channel module (AD-6, anti-circularity): `DEFAULT_PATH_LOSS` of the lab, `StabilizedNavigationConfig`,
  `PositioningPipeline` and `tools/sim-lab/indooro_sim/estimators.py` keep their own constants. Tests enforce this.
- The capability does not unify random number generators, does not change any default number and adds no runtime
  dependency of the lab on Python.
- One definition, not one implementation: the deterministic mean model is about 30 lines per language, and the
  vectors in `vectors/mean-model.json` make drift visible. Random terms are checked by moments
  (`vectors/statistics.json`), never by comparing draws between languages.

## Terms, units and common names

Distances in metres, levels in dBm, losses in dB. Parameter names are the `SignalParams` names of
`tools/sim-lab/indooro_sim/params.py` (snake case).

```
rssi = p1m - 10 n log10(max(d, d0)) - L_obstacle - L_body + S(x) + F + offsets      (received if rssi >= sensitivity)
```

| Term (registry name) | Parameters | Meaning |
|---|---|---|
| `log_distance` | `p1m_dbm`, `path_loss_n`, `d0_m` | Mean RSSI `p1m - 10 n log10(max(d, d0))`. At 1 m the value equals `p1m_dbm` for any `n` (while `d0_m <= 1`). `d0_m` is the floor distance. |
| `obstacle_per_metre` | `obstacle_model` = `per_metre`, `shelf_loss_db_per_m` | Loss = dB per metre times the length inside shelving, never below 0. |
| `obstacle_count` | `obstacle_model` = `count`, `shelf_loss_db` | Loss = dB per crossed element times the number of crossings. |
| `obstacle_cap` | `max_shelf_loss_db` | Upper limit of the obstacle loss of either model. |
| `body_loss` | `body_loss_db` | 0 up to 90 degrees between heading and beacon bearing, then `body_loss_db * 0.5 * (1 - cos(2 (delta - 90 deg)))`, full value at 180 degrees. |
| `offsets` | `device_offset_db`, beacon offsets | Constant offsets are added. |
| `received` | `sensitivity_dbm` | A packet is received if `rssi >= sensitivity_dbm`. Equality at the limit is received. |
| `quantize` | none | Integer RSSI, **round half to even** (rule below). |
| `shadow_field` | `sigma_shadow_db`, `d_corr_m` | Spatially correlated Gaussian shadowing, exponential autocorrelation `exp(-r / d_corr_m)`. Reserved name `sigma_shadow_db`. |
| `fast_fading` | `sigma_fast_db` | Zero-mean Gaussian term, independent per packet (or per epoch). **Not** `sigma_shadow_db`. |
| `beacon_offset` | `beacon_offset_sigma_db` | Constant zero-mean offset per beacon unit. |
| `packet_loss` | `loss_base` | Probability that a packet is lost. |
| `crowd_shadow` | `crowd_loss_db`, `crowd_loss_cap_db`, `crowd_body_radius_m`, `crowd_edge_m`, `crowd_exclude_radius_m` (opt-in, `crowd_density_per_100m2` 0 = off) | Bystander shadowing (EP-59, **simulated only**). Per packet and agent: `s` = distance from the agent to the segment receiver-beacon (not to the line); weight `w` = 1 for `s <= r`, `0.5 (1 + cos(pi (s - r) / e))` for `r < s < r + e`, 0 beyond (`r` = `crowd_body_radius_m`, `e` = `crowd_edge_m`); loss `crowd_loss_db * w`; agents closer than `crowd_exclude_radius_m` to the receiver are ignored; the sum is capped at `crowd_loss_cap_db`. Subtracted after `body_loss`. |
| `carry` | `carry_mode` (`hand` default, `pocket`), `pocket_loss_db` | Constant loss for every packet of every beacon: 0 dB for `hand`, `pocket_loss_db` for `pocket` (EP-59, **simulated only**). |

### Name mapping of legacy parameters

The numbers stay; only the documentation uses the common name. Config field names in code do not change because the
lab hashes its config into run ids.

| Legacy name | Where | Common name | Note |
|---|---|---|---|
| `trueRssiAt1m`, `rssiAt1m`, `TX_POWER_AT_1M` | lab synthetic, lab placement, field scripts | `p1m_dbm` | |
| `truePathLossExponent`, `pathLossExponent`, `PATH_LOSS_EXPONENT` | same | `path_loss_n` | |
| `shadowingStdDb` (synthetic and placement), `rssi_sigma_db`, `RSSI_SIGMA_DB` | lab, field scripts | `sigma_fast_db` | independent per packet or per epoch; **not** `sigma_shadow_db`. The one naming correction. |
| `beaconBiasStdDb`, per-beacon `bias` | lab synthetic | `beacon_offset_sigma_db` | constant per beacon |
| `packetLossProb` | lab synthetic | `loss_base` | |
| `sensitivityDbm` | lab | `sensitivity_dbm` | |
| `obstaclePenaltyDb` | lab placement | `shelf_loss_db` with `obstacle_model` `count` | the lab has no cap |
| floor 0.1 m in lab, `max(0.3, d)` in field scripts | | `d0_m` | |

### Rounding rule

Integer RSSI is rounded **half to even** (Python `round`, sim-lab aggregation). JavaScript `Math.round` rounds half up;
the lab therefore calls `quantizeRssi` of `tools/beacon-lab/src/channel/model.ts`. The generators draw continuous
noise, so exact ties do not occur in generated data; the golden tests prove that no committed output changed.

## Profiles

`profiles/indooro-channel-profiles.json` (schema `indooro-channel-profiles/1`, JSON Schema next to it). A profile lists
only the terms its generator models (`modelledTerms`); an absent term means "off". Every profile has origin
`simulated`; the source class is one of `literature`, `external_data`, `assumption`. A scenario override of a
generator (for example `shadowingStdDb` 5 or 8, `trueRssiAt1m` -62 in the miscalibrated scenario) is a modification of
a profile and stays in the generator's scenario table.

<!-- profiles:begin -->
| Profile | Used by | Source class | Modelled terms |
|---|---|---|---|
| `lab-synthetic` | `tools/beacon-lab/src/data/synthetic.ts` | assumption | `log_distance`, `fast_fading`, `beacon_offset`, `packet_loss`, `received`, `quantize` |
| `lab-placement` | `tools/beacon-lab/src/planning/simulate.ts` | assumption | `log_distance`, `obstacle_count`, `fast_fading`, `received` |
| `field-testroom` | `scripts/field/make_synthetic_walk.py`, `scripts/field/make_synthetic_recordings.py` | assumption | `log_distance`, `fast_fading`, `quantize` |
| `sim-default` | `tools/sim-lab/indooro_sim/signal.py` | per parameter, see `tools/sim-lab/docs/MODEL.md` | all terms (crowd off) |
| `sim-crowd-busy` | `tools/sim-lab/scenarios/crowd-busy.json` | assumption | all terms (crowd on, density of the `busy` profile) |
<!-- profiles:end -->

`sim-default` and `sim-crowd-busy` are generated from the sim-lab parameter registry by `reference/export_sim_default.py` and checked for
drift by `tools/sim-lab/tests/test_channel_profile_drift.py`. The legacy profiles keep the numbers the generators had
before this capability, and the reason is "kept so that committed samples, run ids and fixtures do not change".

## Generators: what each models and what it does not

A generator documents what it does not model.

| Generator | Profile | Modelled terms | Not modelled |
|---|---|---|---|
| `tools/sim-lab/indooro_sim/signal.py` | `sim-default` | all terms, including the opt-in `crowd_shadow` and `carry` (off by default); plus an optional temporal AR(1) term (`sigma_people_db`) that is outside this registry | |
| `tools/beacon-lab/src/data/synthetic.ts` | `lab-synthetic` | `log_distance`, `fast_fading`, `beacon_offset`, `packet_loss`, `received`, `quantize` (clipped to [-105, -30]) | shelf and body loss, spatial shadowing, cap; scenario extras (spikes, multipath field, beacon toggling, dropouts) are generator specific and not part of the common model |
| `tools/beacon-lab/src/planning/simulate.ts` | `lab-placement` | `log_distance`, `obstacle_count`, `fast_fading` (one draw per cell, epoch and beacon, hashed for common random numbers), `received` | cap, body loss, spatial shadowing, quantisation, packet loss |
| `scripts/field/make_synthetic_walk.py` | `field-testroom` | `log_distance`, `fast_fading`, `quantize` | shelf loss, body loss, spatial shadowing, packet loss, sensitivity. The hear range and silent beacons are scenario settings, not channel terms. |
| `scripts/field/make_synthetic_recordings.py` | `field-testroom` | as above | as above |

`crowd_shadow` and `carry` are **not modelled** by `tools/beacon-lab/src/data/synthetic.ts`, `tools/beacon-lab/src/planning/simulate.ts`, `scripts/field/make_synthetic_walk.py` and `scripts/field/make_synthetic_recordings.py`; those generators skip the cases of `vectors/crowd-shadow.json`. The two terms exist in simulation only.

## Conformance

- `vectors/mean-model.json` (schema `indooro-channel-vectors/1`): hand-derived cases of the deterministic terms with
  complete parameters, the terms each case exercises and one tolerance in dB. An implementation passes every case that
  uses only terms it models and **reports the skipped case ids**.
- `vectors/statistics.json` (schema `indooro-channel-statistics/1`): per random term the quantity, the number of draws
  and the tolerance as a multiple of the standard error. Standard errors: `mean_normal` = sigma / sqrt(n),
  `std_normal` = sigma / sqrt(2 (n - 1)), `binomial_rate` = sqrt(p (1 - p) / n), `correlation` =
  (1 - rho^2) / sqrt(n). Each language draws with its own seeded generator; no test compares a draw of one language
  with another.
- `vectors/crowd-shadow.json` (same schema, input kind `crowdLoss`, term `crowd_shadow`): eleven hand-derived geometry cases of the bystander loss. `reference/run_vectors.py` (standard library) and `tools/sim-lab/tests/test_crowd_vectors.py` both evaluate it. `vectors/statistics.json` has one entry `crowd_shadow`: the snapshot blocking probability at t = 0 on an open grid, `1 - (1 - q)^N`.
- `reference/channel_model.py` is the standard-library reference of the deterministic terms.

### Declared divergences

The generators agree with the vectors for the terms they model, except:

- `tools/sim-lab` (`quantize-minus-71-5`, `quantize-minus-69-5`): the ranging aggregation rounds half **up**
  (`round_half_up` in `indooro_sim/observation.py`, documented in `tools/sim-lab/docs/MODEL.md`), the normative rule is
  half to even. Only exact ties between an odd lower and an even upper neighbour differ. The sim-lab averages
  continuous values, so exact ties practically do not occur in generated recordings. Not changed in this capability
  (it would change the sim-lab golden digest); `tools/sim-lab/tests/test_channel_vectors.py` asserts that the two cases
  really differ, so the declaration cannot go stale. Open question 4 of the change design.


The lab's shared functions contain no offsets (its generator adds the per-beacon bias itself); those cases are skipped by id, not failed. `tools/beacon-lab/src/channel/model.test.ts` prints the skipped ids.

## Commands

```bash
python3 -I -m unittest discover -s channel/reference -p 'test_*.py' -v    # reference, schemas, README checks
python3 -I channel/reference/run_vectors.py --check                       # schemas, profiles, all cases
python channel/reference/export_sim_default.py --check                     # sim-default equals the sim-lab registry (needs the sim-lab venv)
cd tools/sim-lab && python -m pytest -q tests/test_channel_*.py           # sim-lab conformance
cd tools/beacon-lab && npx vitest run src/channel                         # lab conformance and golden tests
python3 -I -m unittest discover -s scripts/field -p 'test_*.py'           # field scripts, golden bytes
```

## Rule of change

A change of a rule changes the vectors, the reference and every adopting implementation together, in one pull
request. A change of a profile number changes the generators' output and needs a recorded decision, because the
golden tests (`tools/beacon-lab/src/channel/golden.test.ts`, `scripts/field/test_make_synthetic_*.py`) pin it.
