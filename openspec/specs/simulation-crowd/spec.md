# simulation-crowd Specification

## Purpose
Research tooling in `tools/sim-lab`: opt-in simulation of bystander body shadowing and phone carry loss (pocket) in the simulated BLE channel. All crowd parameters except the single-body loss are assumptions; outputs are simulated and not a forecast for a real store.
## Requirements
### Requirement: Crowd and carry shadowing are opt-in and leave all other output unchanged
The simulation lab SHALL add bystander shadowing and carry loss to the simulated channel only when a scenario carries a `crowd` object with a density above 0, or the command line gives `--crowd PROFILE` (`light`, `normal` or `busy`), or a carry mode other than `hand` is selected by `device.carry` or `--carry pocket`. `--crowd off` SHALL disable a `crowd` object of the scenario and the command line SHALL win over the file. Without these selections the generated recording SHALL be byte-identical to the output of the lab before this change. With the crowd on, every random draw of the other channel terms SHALL be unchanged, and a packet received in both the run without and the run with crowd SHALL differ in its unquantised RSSI by exactly the crowd loss plus the carry loss.

#### Scenario: Crowd absent
- **GIVEN** the scenario `straight`, seed 1, layout `builtin:testroom` and no `crowd` key
- **WHEN** `simlab generate straight --seed 1` runs
- **THEN** the output equals the reference output of the lab core and the parameter hash in the session line is the same as before this change

#### Scenario: Crowd does not change other draws
- **GIVEN** the scenario `pause` with seed 1
- **WHEN** it is generated once without crowd and once with `--crowd busy`
- **THEN** for every packet present in both runs the unquantised RSSI difference equals the crowd loss of that packet and no packet exists only in the crowd run

#### Scenario: Command line overrides the file
- **GIVEN** a scenario file with `"crowd": {"profile": "busy"}`
- **WHEN** it is generated with `--crowd off`
- **THEN** the output equals the output of the same file without the `crowd` key

### Requirement: Agents are seeded walkers on the walkable grid
Each bystander SHALL be a walker generated from the stream `crowd` keyed by its index alone, with a speed drawn once per agent and clipped to the configured bounds, tours along shortest paths between uniformly drawn walkable cells, and pauses within the configured range. The agent count SHALL be the density per 100 m2 times the walkable area, rounded. An agent SHALL never be placed on a blocked cell and SHALL never move faster than the configured maximum speed.

#### Scenario: Agents stay on walkable cells
- **GIVEN** the layout `builtin:demo-supermarket`, profile `busy` and seed 7
- **WHEN** the agent positions are sampled every second for 300 s
- **THEN** every sample lies on a walkable cell centre or on the straight line between consecutive cell centres of a shortest path, and no step between samples exceeds the maximum speed times the sampling interval

#### Scenario: Raising the density keeps the earlier agents
- **GIVEN** seed 7 and the densities 1.5 and 3.0 per 100 m2
- **WHEN** the agent paths of both runs are compared
- **THEN** the paths of the agents of the lower density are identical to the first agents of the higher density

#### Scenario: Agent count follows the density
- **GIVEN** a layout with 1000 walkable 1 m cells and density 3.0
- **WHEN** the agents are built
- **THEN** there are 30 agents

### Requirement: A body on the link adds a bounded, smooth loss
For every packet the crowd loss SHALL be the sum over agents of `crowd_loss_db` times a weight that is 1 when the agent position lies within `crowd_body_radius_m` of the segment from receiver to beacon, falls by a raised cosine to 0 over `crowd_edge_m`, and is 0 beyond; distance SHALL be measured to the segment, not to the line; agents closer than `crowd_exclude_radius_m` to the receiver SHALL be ignored; the sum SHALL be capped at `crowd_loss_cap_db`. The agent positions SHALL be those at the packet time.

#### Scenario: Hand-derived cases
- **GIVEN** `crowd_loss_db` 10, radius 0.25, edge 0.25, cap 20, exclusion 0.4 and the receiver at (0, 0), beacon at (10, 0)
- **WHEN** the loss is computed for an agent at (5, 0), (5, 0.375), (5, 0.5), (12, 0), (-3, 0) and (0.3, 0)
- **THEN** the results are 10, 5, 0, 0, 0 and 0 dB within 1e-4

#### Scenario: Cap
- **GIVEN** the same parameters and agents at (3, 0), (5, 0) and (7, 0)
- **WHEN** the loss is computed for two of them and for all three
- **THEN** the results are 20 dB and 20 dB

#### Scenario: Blocking is correlated across beacons
- **GIVEN** two beacons on the same line from the receiver and one agent standing on that line between the receiver and the nearer beacon
- **WHEN** the crowd loss of both beacons is computed over 100 packets while the agent crosses the line
- **THEN** the sample correlation of the two loss series is above 0.5

#### Scenario: Snapshot blocking probability
- **GIVEN** an open grid of 40 x 30 m, a 6 m link at its centre, `N` agents and 4000 seeds at `t = 0`
- **WHEN** the fraction of seeds with at least one agent whose weight is above 0 is counted
- **THEN** it equals `1 - (1 - p)^N` within 4 standard errors, where `p` is the share of walkable cell centres inside the stadium of radius `crowd_body_radius_m + crowd_edge_m` around the link

### Requirement: Carry mode is a documented constant offset
The lab SHALL support `carry_mode` `hand` (0 dB) and `pocket` (constant `pocket_loss_db` subtracted from every packet of every beacon). The default SHALL be `hand`.

#### Scenario: Pocket offset
- **GIVEN** the scenario `straight` with seed 1 and `pocket_loss_db` 10
- **WHEN** it is generated with `--carry pocket` and with `--carry hand`
- **THEN** every packet present in both runs differs by 10 dB in unquantised RSSI

#### Scenario: Unknown mode
- **GIVEN** `--carry jacket`
- **WHEN** `simlab generate` runs
- **THEN** it exits with code 2 and names the allowed values

### Requirement: Every crowd parameter has a source class, a range and a reference
All crowd and carry parameters SHALL be registered in the lab's parameter registry with value, unit, low, high, a source class from {`literature`, `external_data`, `assumption`} and a note. A parameter without a citation SHALL be class `assumption`. The classes `crowd_loss_db` and `pocket_loss_db` SHALL cite `docs/engineering/research/ble-signal-literature.md` sections 1.3 and 3a (references [9], [3], [10]) and the registry note SHALL state that only the 10 dB lower bound is a read value and that the upper end of the range rests on secondary snippets; the crowd density, radius, edge, exclusion, speed, pause and cap parameters SHALL be `assumption`. Values from unverified search snippets SHALL NOT be used as defaults.

#### Scenario: Parameter table
- **WHEN** `simlab describe params --format json` runs
- **THEN** every `crowd_*`, `carry_mode` and `pocket_loss_db` entry has non-empty `value`, `unit`, `low`, `high`, `sourceClass` in the allowed set and a non-empty note, and the default lies inside `[low, high]`

#### Scenario: Documentation drift
- **GIVEN** a crowd default changed without regenerating `docs/MODEL.md`
- **WHEN** `tests/test_model_doc.py` runs
- **THEN** it fails and prints the differing lines

### Requirement: All crowd output is labelled simulated and its limits are declared
Recordings produced with the crowd on SHALL keep `origin: simulated` and carry the crowd parameters in `world.json` and in the parameter hash of the session line. `docs/MODEL.md` and `simlab describe limits` SHALL state that the model is planar, has no reflection or diffraction, no height of beacons, no avoidance between people, no queues or flows, no carts, that agents are independent random tours, and that no parameter except the single-body loss has a source. No text SHALL describe crowd results as measured or as a forecast for a real store.

#### Scenario: Provenance
- **GIVEN** a recording generated with `--crowd busy`
- **WHEN** the session line and `world.json` are read
- **THEN** `origin` is `simulated`, the crowd parameters are listed and the parameter hash differs from the hash of the same scenario without crowd

#### Scenario: Limits text
- **WHEN** `simlab describe limits` runs
- **THEN** the output names the planar model, the missing beacon height and the independence of the agents

### Requirement: Channel conformance vectors cover the crowd geometry
`channel/vectors/crowd-shadow.json` SHALL contain hand-derived cases for the crowd loss (on the link, inside the body radius, in the edge, outside, beyond either end of the segment, inside the exclusion radius, several agents, the cap, a diagonal link), each with complete local parameters, `terms` `["crowd_shadow"]` and provenance `hand-derived`. The standard-library reference runner and the sim-lab test SHALL both evaluate the file, and `channel/README.md` SHALL list `crowd_shadow` and `carry` as not modelled by the TypeScript lab generators and the field scripts. The `sim-default` profile SHALL be regenerated from the registry with the crowd parameters and pass the drift test.

#### Scenario: Vectors agree
- **WHEN** `python3 -I channel/reference/run_vectors.py --check` and `pytest tools/sim-lab/tests/test_crowd_vectors.py` run
- **THEN** both pass and the edge case at 0.375 m gives 5 dB and the quarter-edge case gives 8.535534 dB within 1e-4

#### Scenario: Case without provenance
- **GIVEN** a vector case without `provenance`
- **WHEN** the reference runner validates the file
- **THEN** it exits non-zero and names the case id

#### Scenario: Profile drift
- **GIVEN** a crowd default changed in the registry without regenerating `sim-default`
- **WHEN** the drift test runs
- **THEN** it fails and names the parameter

