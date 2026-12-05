## Context

Verified state (the EP-08 and EP-25 files are plans, not code yet; names marked "planned" are re-read by task 0.3):

- `tools/sim-lab/indooro_sim/signal.py` today: `SignalParams` (frozen dataclass, `body_loss_db` 10), `body_loss(heading_rad, user, beacon, p)` (raised cosine, 0 dB when the beacon is within 90 degrees of the heading, full loss behind), `ShadowField`, `SignalSimulator.mean_rssi(b, pos, heading)` (no time argument) and `packets(pose_at, t0, t1, run)` (calls `mean_rssi` per packet with `pose_at(t)`). `walker.py`: `Walk` (arrays `t`, `xy`; `pose(t)`, `speed(t)`), `walk_through(grid, stops, speed_mps, pause_s, ...)`, `random_tour`. `layout.py`: `StoreGrid` with `shortest_path`, `blocked_length`, `crossings`.
- EP-08 (planned, D2, D5, D9, D13): `mean_rssi` gains `t` for the optional AR(1) term `T_b(t)`; `rng.stream(seed, name, *key)` with `STREAM_ID` (`walker=1 ... element=8`, `people=6` for the AR(1) term); registry `PARAMS` of `ParamSpec(value, unit, low, high, source_class, refs, note)` with classes `literature | external_data | assumption`; scenario `crowd-body` (AR(1) 4 dB, 10 s, `body_loss_db` 15); declared limit "no crowd dynamics beyond an AR(1) term".
- EP-25 (planned, D2 to D9): `channel/` with `README.md` (terms and names), `profiles/indooro-channel-profiles.json` (`sim-default` exported from the registry, drift test), `vectors/mean-model.json` (hand-derived, tolerance 1e-4, `terms` per case so that a generator skips cases it does not model), `reference/run_vectors.py --check`, workflow `.github/workflows/channel-model.yaml`. Lab and field generators adopt only the mean model.
- Research values (`docs/engineering/research/ble-signal-literature.md` sections 1.3 and 3a, and `.../beacon-signal/PARAMETERS.md`): body in the path or phone in pocket 10 to 20 dB (section 3a row "Koerper/Tasche": [9], [3], secondary snippets; read values are only [9] "more than 10 dB" hand versus pocket and [3] up to 20 dB with metal ports in the path of the receiver antenna; the 19.2 dB and about 20 dB figures are unverified snippets; `body_loss_db` uses the low end), hand versus trouser pocket more than 10 dB ([9]), body shadowing acts on all three channels at once ([10]), no supermarket-specific value found, no value for crowd density, no value for the temporal behaviour of people-induced fading (the note's own assumption for AR(1) is a time constant of 5 to 30 s).
- AD-6: no ray tracing; every output labelled simulated; simulator and estimator never share parameter objects.

## Goals / Non-Goals

Goals: explicit moving bystanders whose bodies block links, so that the shadowing is correlated across beacons and over time through geometry; a documented carry-mode offset; every parameter in the registry with a source class; opt-in with byte-identical output when off; conformance vectors in `channel/`.

Non-goals: ray tracing, reflections, diffraction models (AD-6); 3D or mount heights; crowd flow, queues, collision avoidance; carts; changing the EP-08 AR(1) term or any default; sweeping studies; adoption in the TypeScript lab or the field scripts; any claim about real stores.

## Decisions

### D1 Agents are independent random tours (alternatives: flow field, social-force model)

An agent is a `Walk` built by `walk_through` over stops drawn from walkable cells, repeated until the scenario duration is covered, so the count is constant. Rejected: a social-force or flow model (needs validation data nobody has, many untestable parameters), and a fixed list of scripted paths (no variety across seeds). Independence is stated as a limit: real people queue at checkouts, cluster at promotions and follow aisle flows.

Per agent `k` (stream `rng.stream(seed, "crowd", k)`): start cell uniform over walkable cells; speed `v ~ N(crowd_speed_mean_mps, crowd_speed_sd_mps)` clipped to [`crowd_speed_min_mps`, `crowd_speed_max_mps`], drawn once per agent; each tour leg goes to a uniformly drawn walkable cell; at each stop the agent pauses `U(crowd_pause_min_s, crowd_pause_max_s)`. Legs use `StoreGrid.shortest_path` (deterministic tie-break), so agents never walk through shelves. At t = 0 every agent stands on its start cell and begins with a pause of length `U(0, crowd_pause_max_s)`, so the agents do not all start walking at the same instant; the position at t = 0 is therefore the uniformly drawn start cell centre.

Agent count `N = round(crowd_density_per_100m2 * walkable_area_m2 / 100)` where `walkable_area_m2` comes from the EP-02 derived walkable cells (1 m cells). `N` is computed once; agent `k` does not depend on `N` (stream keyed by `k` only): raising the density from `N1` to `N2` keeps agents `0..N1-1` identical (common random numbers; test).

### D2 Blocking geometry

For a packet at time `t` from beacon `b` at `B` received at receiver position `R`, with agent positions `A_k(t)` (`Walk.pose`, vectorised with `np.interp` over the agent arrays for all packet times of a beacon at once):

```
s_k  = distance from A_k to the segment R-B        (distance to the segment, not to the line)
w_k  = 1                                            if s_k <= r
     = 0.5 * (1 + cos(pi * (s_k - r) / e))          if r < s_k < r + e
     = 0                                            if s_k >= r + e
L_k  = crowd_loss_db * w_k                          (zero if |A_k - R| < crowd_exclude_radius_m)
L_crowd = min(crowd_loss_cap_db, sum_k L_k)
```
with `r = crowd_body_radius_m`, `e = crowd_edge_m`. `L_crowd` is subtracted from the mean RSSI before fast fading, sensitivity and aggregation, after `L_body`: `rssi = ... - L_shelf - L_body - L_crowd - L_carry + ...`. A person standing right behind a shelf row still counts (the shelf loss already acts on the same segment; both add, which is the model's simplification and a declared limit).

Why a raised-cosine edge: a hard disc makes RSSI jump by 10 dB when a person crosses the link edge; the first Fresnel zone at 2.4 GHz (wavelength about 0.125 m; zone radius `sqrt(lambda d1 d2 / (d1 + d2))`, about 0.2 to 0.4 m for links of 2 to 10 m) says the transition has a width of that order. `crowd_edge_m` 0.25 is an assumption of that size, not a fit. The raised cosine is a smooth shape without a physical claim.

Why the cap: several bodies in a row do not add 10 dB each without limit; the received power then comes through gaps and by diffraction. `crowd_loss_cap_db` 20 is the upper end of the literature range for one body ([9], [3]); using it as a cap for the sum is an assumption.

Why exclusion near the receiver: within the user's personal space the user's own body model (`L_body`) already represents the nearest body, and the segment-disc test degenerates when the agent is at the receiver. 0.4 m is an assumption (agents do not avoid the shopper, so without the radius they could walk through the shopper).

### D3 Time dependence and aggregation

`L_crowd` is evaluated per packet at the packet's own time, so a person walking through a link produces a dip of about `(2 r + 2 e) / v` seconds (about 0.7 s at 1 m/s with the defaults), shorter than the 1 s ranging window; the aggregation (mean of the window's packets, EP-08 D4) then spreads and partly averages it. This interaction is intended and is why the crowd is simulated per packet and not per second.

### D4 Carry mode

`carry_mode` `hand` (default): `carry_loss_db_effective = 0`. `pocket`: constant `pocket_loss_db` (default 10) subtracted for all beacons, because a hand-to-pocket difference of more than 10 dB is reported ([9], two iPhones, contact tracing). Only the offset is modelled, not the change of antenna pattern or the shift of body-loss shape; that is a limit. The scenario file selects it (`device.carry`), the CLI `--carry` overrides. It is separate from `device_offset_db` (a receiver-model constant, EP-35 owns calibration of it): pocket loss is a usage mode and is listed in the world, not in the device profile.

### D5 Parameters (all in the EP-08 registry, group `crowd`)

| parameter | default | range | class | basis |
|---|---|---|---|---|
| `crowd_density_per_100m2` | 0 (off) | 0 to 6 | assumption | no density value found in `ble-signal-literature.md`; profiles below |
| `crowd_loss_db` | 10 | 10 to 20 | literature | summary range 10 to 20 dB in section 3a ("Koerper/Tasche", [9], [3], secondary snippets); only the lower bound 10 dB ("more than 10 dB", [9]) is a read value; low end as for `body_loss_db` (class kept `literature` for consistency with EP-08, partial support stated in the registry note); [10] confirms the effect qualitatively, no dB; 19.2 dB (chest to back) appears only as an unverified search snippet and is not used |
| `crowd_loss_cap_db` | 20 | 10 to 30 | assumption | upper end of the single-body range used as a cap for the sum |
| `crowd_body_radius_m` | 0.25 | 0.15 to 0.35 | assumption | half of a shoulder width of about 0.5 m; not in the research notes |
| `crowd_edge_m` | 0.25 | 0.1 to 0.5 | assumption | order of the first Fresnel zone radius at 2.4 GHz (physics, not a measurement) |
| `crowd_exclude_radius_m` | 0.4 | 0.2 to 0.8 | assumption | personal space around the receiver |
| `crowd_speed_mean_mps` / `crowd_speed_sd_mps` | 0.9 / 0.2 | 0.5 to 1.4 / 0.05 to 0.4 | assumption | shoppers walk slower than free walking pedestrians (published free-walking means are around 1.3 m/s, Weidmann 1993, not in the research notes; the implementer may cite it only after reading it); EP-08 walker speeds are 0.8 to 1.4 m/s |
| `crowd_speed_min_mps` / `crowd_speed_max_mps` | 0.4 / 1.5 | | assumption | clip |
| `crowd_pause_min_s` / `crowd_pause_max_s` | 3 / 20 | 0 to 60 | assumption | stops at shelves; no data |
| `carry_mode` | `hand` | `hand`, `pocket` | assumption | choice of usage mode |
| `pocket_loss_db` | 10 | 10 to 20 | literature | "more than 10 dB" hand versus trouser pocket ([9]); the 20 dB upper end comes from an unverified snippet and is marked as such in the registry note |

Profiles `scenarios/crowd/{light,normal,busy}.json` set only `crowd_density_per_100m2` to 0.5, 1.5 and 3.0 (about 200, 67 and 33 m2 per person). Class assumption for all three; the names are not claims about real stores. Other values stay at their defaults, so a world file (`pessimistic`, EP-08 D8) can raise `crowd_loss_db` independently.

Registry self-check (EP-08): `crowd_loss_db` and `pocket_loss_db` are class literature and their defaults lie inside the cited range; the registry notes say which part of the range is read (10 dB lower bound, [9]) and which part is secondary snippet only.

### D6 Randomness and compatibility

- `STREAM_ID["crowd"]` = next free number at implementation time (EP-08 uses 1 to 8, EP-27 plans 9). Sub-key: agent index `k`.
- Crowd off (no `crowd` key and no `--crowd`, or `crowd_density_per_100m2` 0, and `carry_mode` hand): `crowd.py` is not called, `mean_rssi` skips the term, output is byte-identical to EP-08 output (test against the EP-08 golden digest `straight`, seed 1, testroom).
- Crowd on: every BLE draw (shadow fields, unit offsets, packet times, fast fading, loss draws) is unchanged because the crowd uses its own stream. A packet that is received in both runs differs by exactly `L_crowd + L_carry` before quantisation (test); packets that fall below the sensitivity limit only in the crowd run are the only ones that disappear, and none appears.
- The recording gets no agent positions (the app never sees people; ground truth lines are the shopper only). `world.json` of the output gets a `crowd` section (parameters, agent count, walkable area) and the parameter hash of the session line includes the crowd parameters only when the crowd is on. Optional debug output `crowd-agents.jsonl` (agent id, t, x, y at 1 Hz) behind `simlab generate --dump-crowd`; off by default, not part of the hash, useful for plots (open question 3).

### D7 Height and the third dimension

The model is planar like EP-08. A beacon mounted on a ceiling at 3 m is blocked less often than one at 1.5 m on a shelf; AD-8 adds a mount-height column to the beacon registry but nothing in the simulator reads it. A multiplicative `crowd_visibility_factor` per beacon would be an invented number, so it is not added; the limit is declared, and the open question asks whether mount heights should arrive from AD-8 data later. Until then the crowd result is an upper bound for ceiling mounts and a fair guess for shelf mounts, which is exactly the statement in `docs/MODEL.md`.

### D8 Channel conformance (EP-25)

`channel/README.md` gains the terms `crowd_shadow` and `carry` with the formulas of D2 and D4 and the generator table row "not modelled" for the TypeScript lab generators and the field scripts. `channel/vectors/crowd-shadow.json` (schema `indooro-channel-vectors/1`, tolerance 1e-4, provenance `hand-derived`, terms `["crowd_shadow"]`) with input kind `crowdLoss`: receiver, beacon, list of agent positions, parameters; `expected.lossDb`. Hand-derived cases (the numbers below are derived from the formula, not from running code):

| case | setup (r 0.25, e 0.25, loss 10, cap 20, exclude 0.4) | expected |
|---|---|---|
| on the link | R (0,0), B (10,0), agent (5,0) | 10 |
| beside, inside body | agent (5, 0.25) | 10 |
| edge middle | agent (5, 0.375) | 5 (cos(pi/2) = 0) |
| outside | agent (5, 0.5) | 0 |
| beyond the end of the segment | agent (12, 0) | 0 |
| behind the receiver | agent (-3, 0) | 0 |
| excluded near receiver | agent (0.3, 0) | 0 |
| two on the link | agents (3,0), (7,0) | 20 |
| three on the link | agents (3,0), (5,0), (7,0) | 20 (cap) |
| quarter edge | agent (5, 0.25 + 0.0625) | 10 * 0.5 * (1 + cos(pi/4)) = 8.535534 |
| diagonal link | R (0,0), B (6,8), agent (3,4) | 10 (the midpoint of the segment) |

The Python reference (`channel/reference/`, standard library only) and `tools/sim-lab/tests/test_crowd_vectors.py` both evaluate the file. The sim-lab test compares `crowd.link_loss` with the vectors; the reference implements the formula independently (no import of `indooro_sim`). The statistical conformance file `channel/vectors/statistics.json` gets one entry: snapshot blocking probability (D9 test 3). `sim-default` is regenerated by `channel/reference/export_sim_default.py` and its drift test passes with the new parameters (crowd off); a new profile entry `sim-crowd-busy` (`sourceClass` assumption, `origin` simulated, `usedBy` the scenario `crowd-busy`) shows the term in use.

### D9 Tests (statistical tolerances: 4 standard errors, measured once and written next to the assertion, as in EP-08 D12)

1. Geometry vectors (D8).
2. Agents: every position of every agent at 1 s steps is a walkable cell or a point on the straight line between walkable cell centres of a shortest path; speed never exceeds `crowd_speed_max_mps`; pauses lie in the configured range; count equals `N`.
3. Snapshot blocking probability: on an open synthetic grid without shelves (test fixture, 40 x 30 m, `N` fixed), a fixed link of 6 m at the grid centre, over 4000 seeds at `t = 0`: the fraction of seeds with at least one agent for which `w > 0` (distance to the segment below `r + e`) equals `1 - (1 - p)^N` within 4 standard errors, where `p` is the number of walkable cell centres inside the stadium of radius `r + e` around the segment divided by the number of walkable cells (the test counts them; the link is far enough from the walls that the stadium lies inside the room). Start cells are uniform over walkable cells by D1, which makes this an analytic test, not a fit. It is not valid for later `t`: a random tour is not uniform.
4. Common random numbers over density: agents `0..N1-1` of density `d1` equal those of `d2 > d1`.
5. Equality with EP-08 when off; term-by-term difference when on (D6).
6. Cross-beacon correlation, the reason for the change: with one agent forced onto the link of beacon A at `t`, an aligned beacon B behind A on the same line is also reduced at the same time; with the AR(1) term (independent) the correlation of the two beacons' dips is about 0 (the test compares the sample correlation over 100 packets between the two losses; asserts `> 0.5` for the geometric model in the aligned setup, measured value recorded).
7. Determinism and schema: two runs byte-identical; `crowd` key validates; unknown key rejected; `--crowd off` wins over the file.
8. Golden digest `crowd-busy`, seed 1, testroom (separate from EP-08 digest) and a performance check: 300 s, 40 beacons, `busy` on `builtin:demo-supermarket` generates in under 15 s on the CI runner (provisional, measured and written down; the agent positions are computed once per beacon with `np.interp`, not per packet in Python).

### D10 Catalogue

| id | base | crowd | purpose |
|---|---|---|---|
| `crowd-light` | `pause_tour` | profile `light` | few bystanders |
| `crowd-busy` | `pause_tour` | profile `busy` | shadowing correlated across beacons |
| `crowd-pocket` | `straight` | `normal`, `carry: pocket` | phone in the pocket |

The EP-08 scenario `crowd-body` (AR(1)) is not changed. A documented comparison in `docs/MODEL.md` shows both approaches side by side (std over time of the total crowd loss at a standing receiver, computed by a script `tools/sim-lab/experiments/crowd_vs_ar1.py`; the numbers in the doc are the output of that script and labelled simulated; they say how the two stand-ins differ, not which is right).

## Risks / Trade-offs

- Every crowd parameter except the single-body loss is an assumption; the plausible results are visible in the registry ranges and in `docs/MODEL.md`. Mitigation: profiles vary density only; sensitivity belongs in EP-26; all outputs labelled `simulated`.
- Independent tours place people uniformly at the start and unevenly later (random waypoint concentrates in the centre). The snapshot test is limited to `t = 0` for that reason; a declared limit.
- Performance: agents x packets. Mitigation: vectorised interpolation per beacon, D9 test 8 budget.
- Shared simlab files: merge conflicts with EP-27, EP-58, EP-60. Mitigation: lane rule, small additive edits, tasks re-read names first (task 0.3).
- `signal.py` change touches the hot path: `mean_rssi` gains a `t` argument if EP-08 did not already add it. Mitigation: golden digest when off.

## Migration

Additive. Default off; no recording format change (the schema of EP-03 is untouched; `world.json` is a sidecar). Rollback: revert; scenarios without a `crowd` key behave as before.

## Open questions for the team

1. Should the AR(1) stand-in (EP-08 `sigma_people_db`, `tau_people_s`, scenario `crowd-body`) be retired or recalibrated against the explicit crowd once someone has measured a real store at several densities? This change keeps both and does not decide.
2. Which density values describe the pilot store at its busiest times? The three profiles are placeholders (assumption); the team can supply opening hours and customer counts later; no real number is needed for the code.
3. Is a per-agent debug dump (`--dump-crowd`) wanted for plots in the Positioning Lab, or should the lab learn the format first (needs an EP-11 decision)?
4. Should beacon mount height (AD-8 registry column) reduce the blocking later (for example only people taller than the mount height block, which means: never for ceiling mounts)? It needs a height model and measurements; not in this change.
5. EP-26 follow-up: add `crowd_density_per_100m2` as a seventh swept factor, or keep the six factors of that plan? Decision of whoever implements EP-26.
