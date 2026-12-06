# Simulation model (`indooro-sim-lab`)

**Everything described here is simulated.** The package writes recordings with `origin: simulated`; no number in this
document or in a generated file was measured by the Indooro team, and no output is an accuracy claim. Public datasets
are class `external_data`. The registry has no `measured` class: no parameter is a measurement by the Indooro team; only
recordings made by the team with real devices could become one in a later change.

See also: [`SENSITIVITY.md`](SENSITIVITY.md) for sweeps of beacon density, transmit power, advertising interval and noise over these parameters.

Contents: model equations, observation chain, parameters with source class, scenario catalogue, declared versus world,
what the simulator cannot represent, changelog. Entry points: `simlab describe params|scenarios|limits`.

## 1. Model equations

For every packet from beacon *b* at time *t*, receiver position *p* and heading:

```
rssi = p1m - 10 n log10(max(d, d0)) - L_shelf - L_body + S_b(p) + T_b(t) + F + offset_device + offset_unit(b) + extra_b
```

| Term | Meaning | Implementation |
|---|---|---|
| `p1m`, `n`, `d0` | log-distance path loss, RSSI at 1 m, exponent, near-field clamp | `signal.path_loss_rssi` |
| `L_shelf` | shelving on the direct line, from the derived blocked cells (`spatial.py`): `per_metre` (default: `shelf_loss_db_per_m` times the metres of the line inside blocking elements, plus a constant random extra per (beacon, element) with std `shelf_loss_var_db`), `count` (`shelf_loss_db` per crossed element) or `none`; capped at `max_shelf_loss_db`. The line is sampled every 0.1 m (0.2 m for `count`). | `layout.StoreGrid.blocked_length`, `signal.SignalSimulator.obstacle_loss` |
| `L_body` | raised-cosine loss up to `body_loss_db` when the beacon is behind the walking direction | `signal.body_loss` |
| `S_b(p)` | Gudmundson shadowing: Gaussian field per beacon, std `sigma_shadow_db`, exponential correlation with `d_corr_m` (sum of 64 sinusoids) | `signal.ShadowField` |
| `T_b(t)` | optional AR(1) temporal term per beacon, std `sigma_people_db`, time constant `tau_people_s`; **off by default** | `signal.SignalSimulator._temporal` |
| `F` | fast fading, independent Gaussian per packet, std `sigma_fast_db` | `signal.SignalSimulator.packets_vec` |
| offsets | `device_offset_db` (one per run), `offset_unit(b)` ~ N(0, `beacon_offset_sigma_db`) once per beacon, `extra_b` a scenario offset | |

Packets are sent every `adv_interval_s` plus a uniform delay of 0 to 10 ms. A packet is dropped when a Bernoulli draw with
probability `loss_base` succeeds, when the beacon is dead (or flaky) at that time, or when the value is below
`sensitivity_dbm`.

Randomness: `rng.stream(seed, name, *key)` (stream names `walker, shadow, unit, packets, failures, people, layout, element`;
key = beacon id, run, element id). Adding or removing a beacon never changes the draws of the other beacons; changing the
walker does not change the shadow fields. No wall clock, no global numpy state. Determinism holds for the same package
version and the same pinned numpy; `tests/test_golden_and_performance.py` pins a digest.

The cross-tool definition of these terms (names, units, profiles `sim-default`, `lab-synthetic`, `lab-placement`,
`field-testroom`, conformance vectors) is [`channel/README.md`](../../../channel/README.md). `sim-default` is generated
from the registry below and checked by `tests/test_channel_profile_drift.py`; `tests/test_channel_vectors.py` runs the
shared vectors through `signal.py`. Two tie cases of integer rounding differ (`round_half_up` here, half to even
there) and are declared in that README. Estimators in `indooro_sim/estimators.py` never read a channel profile.

## 2. Observation chain (iOS receiver, emulated)

1. `ranging` mode: per beacon and 1 s window the mean RSSI of the window's packets, rounded half up to an integer dBm;
   no line for an empty window.
2. `accuracy` (m) from the aggregated RSSI `r` and the beacon's **declared** measured power `m`: `ratio = r / m`;
   `ratio^acc_near_exp` for `ratio < 1`, else `acc_a * ratio^acc_b + acc_c`, at least `acc_floor`.
   This is the widely used community approximation, **not** Apple's algorithm (class assumption).
3. `proximity`: `immediate` below `prox_immediate_m`, `near` below `prox_near_m`, else `far`.
4. `rssi_packets` mode: one `source: rssi` line per received packet, no accuracy.

The declared measured power defaults to `round(p1m)` of the world; the scenario `wrong-measured-power` shifts only the
declared value.

## 3. Parameters

Source classes: `literature` (publication or datasheet number), `external_data` (computed by us from a public dataset),
`assumption` (no evidence; replace with own measurements). References: `lit:[n]` = numbered reference of
`docs/engineering/research/ble-signal-literature.md`, `ds:<id>` = dataset of `ble-datasets.md`. The parameter source table
is `docs/engineering/research/beacon-signal/PARAMETERS.md`; the last two columns record, checked against
`experiments/sprint_beacon_signal.py` and `experiments/uji_library.py` (and `RESULTS.md`), whether that experiment
sweeps the parameter (`swept`), keeps the default (`fixed`), or fits it from the public dataset (`fitted`; the UJI
experiment does not run the simulator). Named worlds `nominal`, `pessimistic`, `optimistic` (`scenarios/worlds/*.json`)
hold the middle, the harder end and the easier end of the ranges for the parameters that have a direction; `nominal`
equals the registry defaults.

The table is generated: `simlab describe params --markdown`. `tests/test_model_doc.py` and the CI workflow fail when
it differs.

<!-- params:begin -->
| Parameter | Default | Unit | Range | Class | Refs | Sprint experiment | UJI experiment | Note |
|---|---|---|---|---|---|---|---|---|
| `p1m_dbm` | -66.0 | dBm | -72.0 .. -60.0 | literature | lit:[1] | fixed | fitted | iBKS105 datasheet: TX -12 dBm gives -66 to -68 dBm at 1 m, 0 dBm gives -56 to -59 dBm; installed TX power unknown. Default moved from -65 to the edge of the cited -12 dBm range. |
| `path_loss_n` | 2.3 | 1 | 2.0 .. 2.6 | literature | lit:[1], lit:[2], lit:[3] | swept | fitted | Open aisles 2.0 to 2.4, corridor 2.2 to 2.6. |
| `d0_m` | 0.3 | m | 0.1 .. 0.5 | assumption | none found | fixed | not used | Near-field clamp, avoids the singularity at d = 0. |
| `sigma_shadow_db` | 5.0 | dB | 3.0 .. 7.0 | external_data | ds:uji-ble-db, lit:[3] | swept | fitted | Slow part of the UJI library total residual 6.1 to 6.5 dB: sqrt(5.0^2 + 3.5^2) = 6.1. The split slow/fast is an assumption. |
| `d_corr_m` | 3.0 | m | 1.0 .. 5.0 | assumption | none found | fixed | not used | Gudmundson decorrelation distance; typical indoor values 1 to 5 m, no BLE supermarket value found. |
| `sigma_fast_db` | 3.5 | dB | 2.0 .. 5.0 | literature | lit:[6], ds:uji-ble-db | fixed | not used | Composite channel std 3 to 6 dB (lit:[6]); UJI static std median 3.8 dB. |
| `obstacle_model` | per_metre | enum | none .. count | assumption | none found | fixed | not used | per_metre (loss per metre inside shelving), count (loss per crossed element), none. |
| `shelf_loss_db_per_m` | 2.0 | dB/m | 0.0 .. 4.0 | assumption | none found | swept | fitted | No measurement for filled supermarket shelves found; UJI library stacks give about 1 dB per shelf (CI 0.9 to 1.4). |
| `shelf_loss_db` | 6.0 | dB | 3.0 .. 9.0 | assumption | none found | fixed | not used | Obstacle model `count`: loss per crossed element. |
| `max_shelf_loss_db` | 24.0 | dB | 12.0 .. 36.0 | assumption | none found | fixed | not used | Cap: diffraction over and around shelves limits the loss. |
| `shelf_loss_var_db` | 1.5 | dB | 0.0 .. 3.0 | assumption | none found | fixed | not used | Std of a constant extra loss per crossed element (stock differs). |
| `body_loss_db` | 10.0 | dB | 5.0 .. 15.0 | literature | lit:[9], lit:[3] | fixed | not used | Body in the path 10 to 20 dB; low end used (only a back-loss function, no carrying position). |
| `device_offset_db` | 0.0 | dB | -6.5 .. 6.5 | assumption | none found | swept | fitted | Android spread 13 dB (lit:[4]); no iPhone value found. |
| `beacon_offset_sigma_db` | 1.5 | dB | 0.0 .. 3.0 | assumption | none found | fixed | not used | Same-model units differ by up to 5 dB median (lit:[3]); the std is an assumption. |
| `adv_interval_s` | 0.5 | s | 0.1 .. 0.9 | assumption | none found | swept | not used | Project start value 500 ms, dry-run not confirmed; installed hardware unknown. |
| `loss_base` | 0.1 | 1 | 0.0 .. 0.2 | assumption | none found | swept | not used | Literature values (lit:[12]) come from other hardware and reach 0.6 (scan range 0 to 0.6 as a stress parameter). |
| `sensitivity_dbm` | -95.0 | dBm | -99.0 .. -91.0 | assumption | none found | fixed | not used | Datasheet shows reception to -99 dBm; phone sensitivity unknown. |
| `ranging_period_s` | 1.0 | s | 1.0 .. 1.0 | literature | lit:[17] | fixed | not used | Apple sample code comment (AirLocate), not guaranteed. |
| `sigma_people_db` | 0.0 | dB | 0.0 .. 6.0 | assumption | none found | fixed | not used | AR(1) temporal term std; off by default (scenario crowd-body). |
| `tau_people_s` | 10.0 | s | 5.0 .. 30.0 | assumption | none found | fixed | not used | AR(1) time constant, 5 to 30 s is an assumption. |
| `acc_a` | 0.89976 | 1 | 0.72 .. 1.08 | assumption | none found | fixed | not used | Community approximation of CoreLocation accuracy (ratio >= 1): a * ratio^b + c. Not Apple's documented algorithm. |
| `acc_b` | 7.7095 | 1 | 6.2 .. 9.3 | assumption | none found | fixed | not used | Exponent of the community accuracy formula. |
| `acc_c` | 0.111 | m | 0.09 .. 0.13 | assumption | none found | fixed | not used | Offset of the community accuracy formula. |
| `acc_near_exp` | 10.0 | 1 | 8.0 .. 12.0 | assumption | none found | fixed | not used | Exponent for ratio < 1: accuracy = ratio^acc_near_exp. |
| `acc_floor` | 0.01 | m | 0.001 .. 0.1 | assumption | none found | fixed | not used | Smallest accuracy written, so that the pipeline accepts the line (accuracy > 0). |
| `prox_immediate_m` | 0.5 | m | 0.3 .. 0.7 | assumption | none found | fixed | not used | proximity immediate if accuracy < this. |
| `prox_near_m` | 3.0 | m | 2.0 .. 4.0 | assumption | none found | fixed | not used | proximity near if accuracy < this, else far. |
| `step_length_m` | 0.72 | m | 0.55 .. 0.85 | assumption | none found | not used | not used | Mean true step length of a person. Differs from the app's stepLengthMeters 0.7 on purpose (no shared constants). |
| `step_length_person_sd` | 0.06 | relative | 0.0 .. 0.15 | assumption | none found | not used | not used | Std of the per-run step length factor (people differ). |
| `step_length_within_sd` | 0.05 | relative | 0.0 .. 0.15 | assumption | none found | not used | not used | Std of the per-step length factor within a run. |
| `p_miss` | 0.03 | prob | 0.0 .. 0.15 | assumption | none found | not used | not used | Probability that the pedometer does not count a true step. |
| `cart_p_miss` | 0.2 | prob | 0.05 .. 0.5 | assumption | none found | not used | not used | p_miss when the scenario flag motion.cart is true (arm rests on a shopping cart). |
| `false_step_rate_hz` | 0.0 | 1/s | 0.0 .. 0.1 | assumption | none found | not used | not used | Poisson rate of counted steps while standing (hand movement); off by default. |
| `step_latency_s` | 0.8 | s | 0.2 .. 2.0 | assumption | none found | not used | not used | Delay between a true step and the pedometer update that shows it; not documented by Apple. |
| `step_latency_sd` | 0.2 | s | 0.0 .. 0.5 | assumption | none found | not used | not used | Jitter of the step latency. |
| `step_report_period_s` | 1.0 | s | 0.5 .. 3.0 | assumption | none found | not used | not used | Pedometer updates are batched on this period (per-run phase). |
| `distance_bias` | 0.0 | relative | -0.2 .. 0.2 | assumption | none found | not used | not used | Relative error of the pedometer distance; positive = too long. |
| `heading_rate_hz` | 5.0 | Hz | 1.0 .. 10.0 | assumption | none found | not used | not used | Compass update rate. |
| `heading_lag_s` | 0.5 | s | 0.1 .. 2.0 | assumption | none found | not used | not used | Time constant of the circular first-order lag of the device heading. |
| `heading_bias_sd_deg` | 8.0 | deg | 0.0 .. 25.0 | assumption | none found | not used | not used | Std of the per-run compass bias (calibration, carrying). |
| `heading_drift_sd_deg` | 4.0 | deg | 0.0 .. 10.0 | assumption | none found | not used | not used | Std of the bounded Ornstein-Uhlenbeck heading drift. |
| `heading_drift_tau_s` | 30.0 | s | 5.0 .. 120.0 | assumption | none found | not used | not used | Time constant of the heading drift; longer means a more persistent error. |
| `heading_noise_sd_deg` | 3.0 | deg | 0.5 .. 8.0 | assumption | none found | not used | not used | Std of white heading noise per sample. |
| `heading_accuracy_base_deg` | 10.0 | deg | 5.0 .. 25.0 | assumption | none found | not used | not used | Reported accuracy outside disturbance zones; does not depend on the actual error (as for a real compass). |
| `heading_dropout_prob` | 0.0 | prob | 0.0 .. 0.2 | assumption | none found | not used | not used | Probability that a heading sample is not delivered. |
| `north_offset_deg` | 0.0 | deg | 0.0 .. 360.0 | assumption | none found | not used | not used | True bearing of the layout's up direction; 0 equals the app's implicit assumption (no north offset). |
| `crowd_density_per_100m2` | 0.0 | 1/100 m2 | 0.0 .. 6.0 | assumption | none found | not used | not used | Bystanders per 100 m2 of walkable area; 0 = off. No density value found in the research notes; profiles light 0.5, normal 1.5, busy 3.0 are placeholders, not claims about real stores. |
| `crowd_loss_db` | 10.0 | dB | 10.0 .. 20.0 | literature | lit:[9], lit:[3], lit:[10] | not used | not used | Loss of one body on the link. Source: ble-signal-literature.md sections 1.3 and 3a (row Koerper/Tasche: [9], [3], secondary snippets). Only the lower bound (more than 10 dB, hand versus trouser pocket, [9]) is a read value; the upper end 20 dB rests on secondary snippets and is not a default. [10] confirms qualitatively that body shadowing hits all three advertising channels, no dB figure. Low end used, as for body_loss_db. |
| `crowd_loss_cap_db` | 20.0 | dB | 10.0 .. 30.0 | assumption | none found | not used | not used | Cap of the sum over bodies; upper end of the single-body range used as a cap (assumption). |
| `crowd_body_radius_m` | 0.25 | m | 0.15 .. 0.35 | assumption | none found | not used | not used | Half of a shoulder width of about 0.5 m; not in the research notes. |
| `crowd_edge_m` | 0.25 | m | 0.1 .. 0.5 | assumption | none found | not used | not used | Width of the soft edge, order of the first Fresnel zone radius at 2.4 GHz (about 0.2 to 0.4 m for 2 to 10 m links); physics, not a fit. |
| `crowd_exclude_radius_m` | 0.4 | m | 0.2 .. 0.8 | assumption | none found | not used | not used | Agents closer to the receiver are ignored (the user's own body, L_body, covers that space); personal space, assumption. |
| `crowd_speed_mean_mps` | 0.9 | m/s | 0.5 .. 1.4 | assumption | none found | not used | not used | Mean walking speed of a bystander; shoppers are assumed slower than free-walking pedestrians. No source read. |
| `crowd_speed_sd_mps` | 0.2 | m/s | 0.05 .. 0.4 | assumption | none found | not used | not used | Std of the per-agent speed. |
| `crowd_speed_min_mps` | 0.4 | m/s | 0.2 .. 0.8 | assumption | none found | not used | not used | Lower clip of the drawn speed. |
| `crowd_speed_max_mps` | 1.5 | m/s | 1.0 .. 2.0 | assumption | none found | not used | not used | Upper clip of the drawn speed; no agent moves faster. |
| `crowd_pause_min_s` | 3.0 | s | 0.0 .. 60.0 | assumption | none found | not used | not used | Shortest pause at a stop (shelf); no data. |
| `crowd_pause_max_s` | 20.0 | s | 0.0 .. 60.0 | assumption | none found | not used | not used | Longest pause at a stop; no data. |
| `carry_mode` | hand | enum | hand .. pocket | assumption | none found | not used | not used | Phone carrying: hand (0 dB, default) or pocket (constant extra loss pocket_loss_db). A usage mode, not a device property. |
| `pocket_loss_db` | 10.0 | dB | 10.0 .. 20.0 | literature | lit:[9], lit:[3], lit:[10] | not used | not used | Extra loss with the phone in a trouser pocket, all beacons alike. Source: ble-signal-literature.md sections 1.3 and 3a (row Koerper/Tasche: [9], [3], secondary snippets). Only the lower bound (more than 10 dB, hand versus trouser pocket, [9]) is a read value; the upper end 20 dB rests on secondary snippets and is not a default. [10] confirms qualitatively that body shadowing hits all three advertising channels, no dB figure. Only an offset: no antenna pattern change. |
<!-- params:end -->

## 4. Declared versus world (anti-circularity)

A scenario has two separate blocks. `declared` is what the estimator is told: beacon positions in the replay layout and
the measured power in `session.beacons`. `world` is what the radio does. They diverge in the mismatch scenarios
(`misplaced-beacon`, `wrong-measured-power`, `device-offset`). The simulator knows no estimator, and `<id>-seed<N>.world.json`
(actual positions, resolved parameters) is for debugging and the benchmark manifest, never an estimator input. A
benchmark that tunes an estimator on the same world parameters it is evaluated on measures nothing: use a named world
that differs from the one the estimator assumes.

## 5. Scenario catalogue

Generated with `simlab generate <id> --seed N --out DIR [--layout builtin:testroom|FILE] [--plan CSV] [--world NAME]`.
All 21 run on `builtin:demo-supermarket` (default) and `builtin:testroom`; beacon ids are `SIM01`, `SIM02`, ... The first 13 are
BLE scenarios; the next 5 add motion lines (section 7); the last 3 add the opt-in crowd (section 8).

| id | walker | deviation (observable effect) |
|---|---|---|
| `standing` | stand in an aisle, 120 s | none; baseline jitter |
| `straight` | aisle_traverse | none |
| `aisle-change` | aisle_change | none; aisle switch through a cross aisle |
| `u-turn` | u_turn | heading reverses, body loss flips |
| `pass-beacon` | pass_beacon | passes within 1 m of the beacon a walker can get closest to |
| `pause` | pause_tour 6 stops x 8 s | standing windows inside a walk, truth markers `M1`... |
| `sparse-area` | sparse_area_walk | 14 m grid plan; endpoints hear at most 2 beacons within 10 m |
| `beacons-dead` | aisle_traverse for 180 s | `SIM01` dead from 0 s, `SIM02` to `SIM04` dead 90 s to 150 s |
| `misplaced-beacon` | straight | `SIM03` declared 3 m in x away from where it radiates |
| `wrong-measured-power` | straight | declared measured power +6 dB for all |
| `device-offset` | straight | `device.offsetDb` -8 dB |
| `crowd-body` | pause_tour | `sigma_people_db` 4, `tau_people_s` 10, `body_loss_db` 15 |
| `slow-interval` | straight | `adv_interval_s` 1.0 |
| `motion-straight` | aisle_traverse, 24 s | nominal motion profile; standing tail lets delayed pedometer reports arrive |
| `motion-pause-tour` | pause_tour 6 stops x 8 s | nominal motion; no steps while standing, heading holds |
| `motion-undercount-cart` | pause_tour | `motion.cart`: `cart_p_miss` 0.20 instead of `p_miss` 0.03 |
| `motion-compass-disturbed` | pause_tour | zone with +25 deg bias and +30 deg accuracy, zone with invalid heading (accuracy -1) |
| `motion-north-offset` | aisle_traverse, 24 s | `north_offset_deg` 30: layout up is 30 degrees from north |
| `crowd-light` | pause_tour | bystander crowd profile `light` (0.5 per 100 m2) |
| `crowd-busy` | pause_tour | bystander crowd profile `busy` (3.0 per 100 m2): shadowing correlated across beacons |
| `crowd-pocket` | aisle_traverse | profile `normal` (1.5 per 100 m2) and `device.carry` `pocket` (constant `pocket_loss_db`) |

Automatic selections are deterministic: "auto" aisle = the aisle with most cells in the largest walkable component (ties:
order of the spatial model); `pause_tour` stops are evenly spaced over the shelf-adjacent cells in row-major order.

## 6. Recording output

`<id>-seed<N>.jsonl` is `indooro-recording/3`, `origin: simulated`, `source` = generator `indooro-sim-lab`, version, seed,
scenario id, SHA-256 of the canonical JSON of the resolved parameters, declared block, walker, events, device, beacon plan
and package version. `truth` lines (`kind: continuous`) once per second, marker truth at the start of each pause. Measurement
lines carry no coordinates. `<id>-seed<N>.layout.json` is the replay layout with beacon elements at the declared positions.

## 7. Motion simulation

Opt-in `step` and `heading` lines for the pedestrian-dead-reckoning consumer (EP-27 `add-motion-simulation-for-pdr`). All
motion output is **simulated** and **every motion parameter is an `assumption`**: no number comes from a publication or a
measurement (the research notes state that pedometer update latency, granularity and supermarket magnetic disturbance are
undocumented). The parameters are in the table of section 3 (generated, `group` motion in `simlab describe params`).

**Switching.** A scenario key `motion` (`profile`, parameter overrides, `cart`, `facingBearingDeg`, `disturbanceZones[]`) or
`simlab generate ... --motion nominal|pessimistic|optimistic|off`. The command line wins. Without both, the output is
byte-identical to the BLE-only output (golden digest of EP-08 unchanged). With motion, `measurement` and `truth` lines are
byte-identical to the BLE-only run, because motion uses its own random stream (`motion`, sub-keys `person`, `step`,
`heading`); only the session line (parameter hash) differs. Scenario event `step_counter_reset` (`atS`) restarts the
cumulative count (exercises the consumer's "count went down" branch; whether devices do this is unknown).

**Bearing convention.** `degrees` is the bearing clockwise from layout up (negative y) plus `north_offset_deg`: a walk along +x
has 90, along -y 0. This is the convention the consumer's `MotionTracker.mapHeading` assumes (no north offset). The
walk's moving direction is `atan2(dx, -dy)`; while standing the last direction holds, a walk that never moves uses
`motion.facingBearingDeg`.

**Step error model** (in this order): per-run step length (`step_length_m`, `step_length_person_sd`) and per-step variation
(`step_length_within_sd`), missed steps (`p_miss`, `cart_p_miss` with `motion.cart`), false steps while standing
(`false_step_rate_hz`), delay (`step_latency_s`, `step_latency_sd`), batching on `step_report_period_s` with a per-run phase.
`distance` is the sum of the true lengths of counted steps times `1 + distance_bias`. A line is written only when the
count changes; the first line is `steps: 0` at the recording start (as the app recorder does). `t` is the delivery time.

**Heading error model:** first-order circular lag of the true bearing (`heading_lag_s`), per-run bias
(`heading_bias_sd_deg`), bounded Ornstein-Uhlenbeck drift (`heading_drift_sd_deg`, `heading_drift_tau_s`; bounded on purpose,
a magnetometer-fused heading has no unbounded gyro drift), white noise (`heading_noise_sd_deg`), rectangular disturbance zones
(bias, extra noise, `accuracyAddDeg`, `invalid` gives `accuracy` -1), dropouts (`heading_dropout_prob`). The reported
`accuracy` is `heading_accuracy_base_deg` plus the zone term and does not depend on the actual error.

**Profiles** `scenarios/motion/{nominal,pessimistic,optimistic}.json`: `nominal` holds the registry nominal values, the other
two the unfavourable and favourable end of each directional range (pessimistic also `heading_dropout_prob` 0.05 and
`false_step_rate_hz` 0.02; `step_length_m` 0.85 resp. 0.70, the app assumes 0.7; `north_offset_deg` stays 0, a north offset is
a scenario of its own). An override outside the registry range fails with exit code 2 and names the parameter and range.
`step_length_m` 0.72 differs from the app's constant on purpose (no shared constants, anti-circularity).

**Provenance.** No new recording field. The effective motion parameters (profile, overrides, every parameter with unit and
class) are in `<id>-seed<N>.world.json` under `motion`, and the parameter hash in the session `source` includes them when
motion is on. Limits: see the section below ("raw IMU", "real CMPedometer", "magnetic field").

## 8. Crowd and carry shadowing

Opt-in bystander shadowing (EP-59 `add-crowd-and-body-shadowing-simulation`, code `indooro_sim/crowd.py`). All output is
**simulated**. Every crowd parameter except the single-body loss is an `assumption`; the table of section 3 (group `crowd`)
holds value, unit, range, class and reference of each. The crowd is **not** a forecast for a real store and no density
value comes from a measurement.

**Switching.** Scenario key `crowd` (`profile` `light|normal|busy` plus parameter overrides) or `simlab generate ... --crowd
light|normal|busy|off`; `device.carry` or `--carry hand|pocket` selects the carry mode. The command line wins (`--crowd off`
disables the object). Without any of these the output is byte-identical to the output without this feature (EP-08 golden
digest unchanged; the parameter hash and `world.json` get a `crowd` entry only when the crowd is on). With the crowd on, all
other random draws are unchanged (own stream `crowd`, id 10, keyed by agent index), so a packet received in both runs differs
by exactly the crowd loss plus the carry loss before quantisation and no packet appears only with crowd.
`--dump-crowd` also writes `crowd-agents.jsonl` (agent positions at 1 Hz, debug, not hashed).

**Agents (design D1).** Each bystander is a seeded random tour on the largest connected walkable component: start cell
uniform, speed `N(crowd_speed_mean_mps, crowd_speed_sd_mps)` clipped to `[crowd_speed_min_mps, crowd_speed_max_mps]` once per
agent, legs along `StoreGrid.shortest_path` (never through shelves) to uniformly drawn cells, pauses `U(crowd_pause_min_s,
crowd_pause_max_s)`; the first pause is `U(0, crowd_pause_max_s)` so that agents do not start together. Count `N = round(density
x walkable area / 100)` (1 cell = 1 m2). Agent `k` depends on (seed, `k`) only: raising the density keeps the earlier agents.
Agents ignore each other and the shopper.

**Link loss (D2).** For a packet at time `t`, `s_k` is the distance from agent `k` to the segment receiver-beacon (not to the
line); weight `w_k` is 1 for `s_k <= r`, `0.5 (1 + cos(pi (s_k - r) / e))` for `r < s_k < r + e`, 0 beyond, with
`r = crowd_body_radius_m`, `e = crowd_edge_m`; `L_crowd = min(crowd_loss_cap_db, sum_k crowd_loss_db w_k)`; agents closer than
`crowd_exclude_radius_m` to the receiver are ignored. `rssi = ... - L_shelf - L_body - L_crowd - L_carry + ...`. The loss is
evaluated per packet, so a person crossing a link causes a dip of about `(2 r + 2 e) / v` s, shorter than the 1 s ranging
window, which averages it partly. Conformance: `channel/vectors/crowd-shadow.json` (11 hand-derived cases).

**Carry (D4).** `hand` 0 dB (default), `pocket` constant `pocket_loss_db` for all beacons. Only an offset; no antenna pattern.

**Provenance of the parameters.**
- `crowd_loss_db` 10 dB and `pocket_loss_db` 10 dB, class `literature`: `ble-signal-literature.md` section 3a row "Koerper/Tasche"
  gives 10 to 20 dB ([9] Hatke et al., [3] Flueratoru et al., secondary snippets); section 1.3 has only "more than 10 dB" hand versus
  trouser pocket as a read value from [9]. The 10 dB lower bound is the only read value; the upper end 20 dB rests on secondary
  snippets, is the end of the registry range and is never a default. [10] Naghdi and O'Keefe confirms qualitatively that body
  shadowing hits all three advertising channels, without a dB figure. The unverified 19.2 dB snippet is not used.
- All other crowd parameters are `assumption`: density profiles (0.5, 1.5, 3.0 per 100 m2, about 200, 67, 33 m2 per person,
  names are not claims about stores); cap 20 dB (upper end of the single-body range, used as a cap); body radius 0.25 m (half of
  a shoulder width, not in the research notes); edge 0.25 m (order of the first Fresnel zone radius at 2.4 GHz, physics not a
  fit); exclusion 0.4 m (personal space); speeds 0.9 +- 0.2 m/s clipped to 0.4 to 1.5 (shoppers assumed slower than free-walking
  pedestrians; no source read); pauses 3 to 20 s (no data).

**Comparison with the AR(1) stand-in** (`experiments/crowd_vs_ar1.py`, output below, SIMULATED, not a statement about which
model is right): standing receiver, demo supermarket, links of the beacons within 12 m, 600 s, 20 seeds. The AR(1) term is
zero-mean and independent per beacon; the crowd only lowers the RSSI, is zero most of the time and shows a positive correlation
between links (a body can hit several links at once, but with these densities rarely does).

| stand-in | agents | mean std over time per link (dB) | share of time with loss > 0 | mean correlation between links |
|---|---|---|---|---|
| crowd `light` | 8 | 1.03 | 0.026 | 0.11 |
| crowd `normal` | 23 | 1.74 | 0.068 | 0.10 |
| crowd `busy` | 45 | 2.43 | 0.127 | 0.10 |
| AR(1) `crowd-body` (sigma 4 dB, tau 10 s) | n/a | 3.92 | n/a (zero-mean, both signs) | -0.00 |

## What the simulator cannot represent

- **ray tracing and per-material propagation**: Shelf loss is a line-integral assumption; there is no ray tracing and no per-material propagation.
- **measured supermarket shelf attenuation**: No measured supermarket shelf attenuation exists in the model; the default is an assumption (UJI library stacks give about 1 dB per shelf).
- **per-channel (37/38/39) effects**: Only composite fast fading; the literature reports channel offsets of at least 5 dB.
- **Apple's real accuracy and aggregation algorithm**: CoreLocation `accuracy`, `proximity` and the 1 s aggregation are emulated with a community formula, not Apple's algorithm.
- **iPhone-model offsets**: No iPhone-model offsets are known; one device offset per run.
- **phone orientation and carrying position**: A back-loss function of the walking direction and, opt-in, a constant pocket offset (`carry_mode`); no antenna pattern, no change of the body-loss shape with the carrying position.
- **crowd dynamics beyond an AR(1) term**: Without the opt-in crowd, people are one optional AR(1) term per beacon. With the opt-in crowd (EP-59) the bystanders are independent random tours: no avoidance of each other or of the shopper, no queues, flows or clusters at promotions.
- **crowd geometry (planar model)**: The crowd model is planar (2D): no beacon height (mount height; a ceiling beacon is blocked less often than a shelf beacon, so the crowd result is an upper bound for ceiling mounts), no reflection or diffraction around bodies, one geometric blocking test per link. Every crowd parameter except the single-body loss is an assumption; the crowd density profiles are placeholders, not claims about real stores.
- **interference**: No Wi-Fi or other 2.4 GHz interference.
- **moving metal**: No carts or other moving metal; bystanders do not carry phones that interfere.
- **battery and temperature drift**: Beacon power is constant over a run.
- **real shopper behaviour**: Stops and speeds are scripted, not observed.
- **multi-floor**: One floor only.
- **clock error**: Perfect timestamps; no clock drift between phone and reference.
- **raw IMU and gait physics (motion streams)**: Motion output is only `step` and `heading` lines: no accelerometer or gyroscope signal, no gait model, no turning-in-place steps, no step counting on stairs.
- **real CMPedometer algorithm**: Step counts are a thinned (`p_miss`), delayed and batched version of true steps; update latency and batching of real devices are not documented and all motion parameters are assumptions.
- **magnetic field and phone orientation (motion streams)**: No magnetic field map (disturbance zones are hand-placed rectangles), no carrying modes except the cart flag, and the heading error does not correlate with BLE noise.
- **iOS scan throttling**: iOS scan throttling and background behaviour are not modelled.

Therefore simulated results rank estimators under stated assumptions and are never an accuracy claim.

## Changelog

- Unreleased (EP-59 `add-crowd-and-body-shadowing-simulation`), additive, package version unchanged:
  - New opt-in bystander crowd and pocket carry (section 8): 14 parameters (group `crowd`; `crowd_loss_db` and `pocket_loss_db`
    `literature` with partial support stated, the rest `assumption`), scenario key `crowd`, `device.carry`, `simlab generate
    --crowd/--carry/--dump-crowd`, scenarios `crowd-light`, `crowd-busy`, `crowd-pocket`, random stream `crowd` (id 10).
  - No existing output changes while the crowd is off: EP-08, EP-25 and EP-27 goldens and the benchmark baseline are untouched.
    The limits text of `simlab describe limits` gained the planar crowd model; the entries on carrying position and crowd
    dynamics were reworded.

- Unreleased (EP-27 `add-motion-simulation-for-pdr`), additive, package version unchanged:
  - New opt-in `step` and `heading` streams (section 7), 19 motion parameters (all `assumption`), scenario key `motion`,
    event `step_counter_reset`, `simlab generate --motion`, five `motion-*` catalogue scenarios, random stream `motion` (id 9).
  - No existing output changes while `motion` is absent: the EP-08 golden digest, all committed results and the BLE
    parameters are untouched; recordings with motion differ from the BLE-only run only by the added lines and the session
    parameter hash. `simlab describe params --format json` entries gained a `group` field (`signal` or `motion`).
  - The registry exposes `PARAMS` (BLE, scenario `world` keys) and `MOTION_PARAMS`; `all_params()` joins them.

- 0.1.0 (EP-08 `add-simulation-lab-core`):
  - Random streams keyed by (seed, name, beacon id): the draws for a given seed differ from the sprint prototype (same
    distributions); research results under `docs/engineering/research/beacon-signal/` are not rewritten.
  - Default `p1m_dbm` moved from -65 to -66 dBm (edge of the cited -66 to -68 dBm range for TX -12 dBm; -65 lay between the
    two cited ranges). All other defaults were re-checked against `ble-signal-literature.md` sections 1 and 3: `path_loss_n`
    2.3, `sigma_fast_db` 3.5, `body_loss_db` 10 and `ranging_period_s` 1.0 lie inside cited ranges; `sigma_shadow_db` 5.0 is
    `external_data` (UJI), the rest are `assumption`.
  - Spatial model: the grid derivation now follows `spatial-store-model` (rotated elements, every type except
    `beacon, entrance, anchor, poi` blocks, so coolers and freezers block; shelf loss uses the blocking element of each
    cell). Re-running `experiments/sprint_beacon_signal.py --quick` on the demo supermarket before and after only this
    change gave identical numbers in E1 to E4 (the demo layout has shelves, checkouts and an entrance only). The UJI experiment
    needs `research-data/`, which is not in the repository; it was not re-run.
  - After the whole refactor (keyed random streams, p1m -66) the same quick run gives different numbers for the same seed:
    mean absolute change of the median error over the 28 E4 cells 0.47 m, maximum 1.7 m (quick mode has few runs per cell;
    the ranking of the estimators in the Standard world at 8 m spacing is unchanged: the Bayes filters 1.6 to 1.7 m, the
    trilateration variants 5.1 to 6.2 m). Committed research results are not rewritten.
  - New: AR(1) temporal term (off), observation chain with `accuracy` and `proximity`, scenario files, CLI.
  - Shelf loss is computed at the exact receiver position (cached per position), not per 0.25 m bucket as the design
    proposed; the run time budget is met without bucketing.
