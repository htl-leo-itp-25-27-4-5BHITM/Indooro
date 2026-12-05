## ADDED Requirements

### Requirement: The fingerprint strategy is selectable, needs a radio map, and is not the default
The module `IndooroNavigation` SHALL provide a position estimation strategy with id `fingerprintKNN` implemented in Swift with Foundation only, registered in `PositioningStrategyRegistry` behind the interface `PositionEstimating`. Creating it SHALL require a radio map (file path through the strategy context, or an in-memory map in tests); without one creation SHALL fail with `radioMapMissing`. The default value of `positioningStrategy` SHALL remain `trilateration`, and no app build SHALL select `fingerprintKNN` by default. `indooro-replay` SHALL accept `--radio-map <path>`; requesting `fingerprintKNN` without it SHALL exit with code 2 and a message.

#### Scenario: Default is unchanged
- **GIVEN** a freshly constructed `StabilizedNavigationConfig`
- **WHEN** `positioningStrategy` is read
- **THEN** it equals `trilateration`

#### Scenario: Strategy without a map
- **GIVEN** a context without a radio map
- **WHEN** `PositioningStrategyRegistry.make(id: "fingerprintKNN", context:)` is called
- **THEN** it throws `radioMapMissing`

#### Scenario: Replay without the option
- **GIVEN** a recording and a layout
- **WHEN** `indooro-replay --strategy fingerprintKNN` runs without `--radio-map`
- **THEN** it exits with code 2 and names the missing option

### Requirement: Radio map format indooro-radio-map/1 is validated on load
A radio map SHALL be a JSON document with `schema` equal to `indooro-radio-map/1`, `origin` (`simulated`, `external` or `measured`), `source` (builder string, a list of recordings with name, SHA-256, origin and role, optional note), `receiver` (string or null), `layout` (`shopName`, `gridWidth`, `gridHeight`), `missingFillDbm` (-120 to -90), `beacons` (name, x, y in metres; sorted by name, unique) and `points` (id, x, y, `epochs`, and `rssi`, one entry per beacon in the beacon order, each `null` or an object with `mean` in -110 to -20 dBm, `std` >= 0 and `heardFraction` in (0, 1]; point ids unique). A map SHALL have at least 2 beacons and 3 points. The loader SHALL reject a missing or `unknown` origin, an unknown schema, an `rssi` list of the wrong length, out-of-range values and duplicate ids, each with `radioMapInvalid` and a reason naming the field. The file SHALL contain no timestamps, device names or person data.

#### Scenario: Valid minimal map
- **GIVEN** a map with beacons b1, b2, b3 and points P1, P2, P3 as in the vectors of this specification
- **WHEN** it is loaded
- **THEN** loading succeeds and the points keep the file order

#### Scenario: Unknown origin
- **GIVEN** a map whose `origin` is `unknown` or absent
- **WHEN** it is loaded
- **THEN** loading fails with `radioMapInvalid` naming `origin`

#### Scenario: Wrong vector length
- **GIVEN** a point whose `rssi` list has fewer entries than `beacons`
- **WHEN** it is loaded
- **THEN** loading fails with `radioMapInvalid` naming the point id

### Requirement: The builder creates a deterministic radio map from recordings with truth
`simlab radiomap build` SHALL read `indooro-recording` files and the layout JSON and write a radio map. A hold SHALL be a run of consecutive `truth` lines at the same position (each coordinate within 0.05 m); its id SHALL be the marker if present, else `P<n>` numbered in time order over all inputs. For each hold the window SHALL exclude `--trim-seconds` (default 2.0) at both ends, and a hold with fewer than `--min-epochs` (default 5) epochs of 1.0 s SHALL be skipped and reported. Per layout beacon the builder SHALL write the arithmetic mean in dB, the sample standard deviation and the heard fraction of the valid RSSI values (-110 to -20) in the window, or `null` when none exists. The output SHALL be byte-identical for equal inputs and SHALL record the SHA-256 of every input. The builder SHALL exit with code 2 when an input has no explicit origin or `unknown` origin, when inputs have different origins, when an input has role `evaluation` and `--allow-evaluation` is absent, or when hold ids are not unique; it SHALL exit with code 3 when fewer than 3 usable points result.

#### Scenario: Statistics of one hold
- **GIVEN** one beacon heard in a 5-epoch window with values -70, -72, -71, -69 (epoch 3 silent)
- **WHEN** the map is built
- **THEN** that beacon has `mean` -70.5, `std` 1.290994 (sample, 6 decimals) and `heardFraction` 0.8

#### Scenario: Deterministic output
- **GIVEN** the same recordings and layout
- **WHEN** the builder runs twice
- **THEN** both output files are byte-identical

#### Scenario: Evaluation recording refused
- **GIVEN** a recording whose session role is `evaluation`
- **WHEN** the builder runs without `--allow-evaluation`
- **THEN** it exits with code 2 and writes no map

#### Scenario: Unknown origin refused
- **GIVEN** a recording without an explicit origin
- **WHEN** the builder runs
- **THEN** it exits with code 2 and names the recording

#### Scenario: Too few points
- **GIVEN** recordings that yield only two holds of at least 5 epochs
- **WHEN** the builder runs
- **THEN** it exits with code 3

### Requirement: A radio map must not be scored with the data it was built from
`simlab radiomap verify --map <file> --against <recording>...` SHALL exit with code 0 when none of the given recordings has a SHA-256 listed in the map's `source.recordings`, and with code 4 naming the recordings otherwise. When `indooro-replay` runs `fingerprintKNN`, it SHALL write the map origin and the SHA-256 of the map file into the `warnings` of its output; for origin `simulated` it SHALL add the sentence "map and scoring data may come from the same simulator; ranking only".

#### Scenario: Disjoint data
- **GIVEN** a map built from recording A
- **WHEN** `verify --against B` runs
- **THEN** it exits with code 0

#### Scenario: Same recording
- **GIVEN** a map built from recording A
- **WHEN** `verify --against A` runs
- **THEN** it exits with code 4 and names A

#### Scenario: Warning in the replay output
- **GIVEN** a `simulated` map
- **WHEN** `indooro-replay --strategy fingerprintKNN --radio-map M` completes
- **THEN** the `warnings` contain the origin `simulated`, the SHA-256 of M and the ranking-only sentence

### Requirement: The map is checked against the layout and a stale map is refused
When the strategy is created or reconfigured it SHALL require equal `gridWidth` and `gridHeight`, at least 2 beacons present in both map and layout, and for every shared beacon a distance between the map coordinates and the layout coordinates of at most 0.5 m. Violations SHALL fail with `gridMismatch`, `tooFewSharedBeacons` and `staleRadioMap(beacon:movedMeters:)` respectively; the strategy SHALL NOT silently drop a moved beacon. Beacons present in only one of map and layout SHALL be ignored and counted. The documentation SHALL state that a changed shelf layout with unchanged beacon positions is not detected.

#### Scenario: Beacon moved
- **GIVEN** a map in which beacon b2 is at (6.0, 2.0) and a layout that places b2 at (6.0, 2.8)
- **WHEN** the strategy is created
- **THEN** creation fails with `staleRadioMap` naming b2 and 0.8 m

#### Scenario: Beacon within tolerance
- **GIVEN** the same map and a layout that places b2 at (6.0, 2.4)
- **WHEN** the strategy is created
- **THEN** creation succeeds

#### Scenario: Too few shared beacons
- **GIVEN** a map whose beacons share only one name with the layout
- **WHEN** the strategy is created
- **THEN** creation fails with `tooFewSharedBeacons`

### Requirement: The query vector is the windowed mean of valid RSSI
At `estimate(at: t)` the strategy SHALL build, per beacon known to the map, the arithmetic mean in dB of the valid RSSI observations with `t − windowSeconds < t_obs <= t` (default `windowSeconds` 3.0), for sources `rssi` and `ranging` alike. An observation is valid when its RSSI is an integer in -110 to -20; values 0 and 127 and other values SHALL be dropped and counted. Observations of beacons that are not in the map SHALL be ignored and counted. When no beacon has a value, the estimate SHALL have `point` and `rawPoint` nil, `confidence` 0, `beaconsUsed` 0 and `spreadMeters` nil. `observe(MotionObservation)` SHALL have no effect.

#### Scenario: Window mean
- **GIVEN** observations of b1 at t = 0.5, 1.5 and 2.5 with RSSI -70, -72, -71 and one at t = −3.0 with -40
- **WHEN** `estimate(at: 2.5)` runs
- **THEN** the query value of b1 is −71.0 (the old value is outside the window)

#### Scenario: Invalid values
- **GIVEN** an observation with RSSI 127 and one with RSSI 0
- **WHEN** `estimate` runs
- **THEN** both are dropped, counted as invalid, and the estimate has no beacon from them

#### Scenario: Silence
- **GIVEN** no observation in the last 3 seconds
- **WHEN** `estimate` runs
- **THEN** the point is nil and `beaconsUsed` is 0

### Requirement: Distance uses a common receiver offset and a fill value for missing beacons
For every map point `p` the strategy SHALL compute `d_p = sqrt(Σ_{j∈S}(a_j − b_j)² / |S|)` with `S` the beacons heard by the query or at `p`, `b_j` the map mean at `p` or `missingFillDbm` when `p` never heard `j`, and `a_j = z_j − o_p` for beacons heard by the query, `missingFillDbm` otherwise. With `offsetMode = commonShift` (default), `o_p` SHALL be the mean of `z_j − b_j` over the beacons heard by both, clamped to ±`maxOffsetDb` (24), when at least `minCommonBeacons` (2) are shared, else 0; with `offsetMode = none`, `o_p` SHALL be 0.

#### Scenario: Exact match
- **GIVEN** a map with P1 (2,2): b1 -60, b2 -75, b3 -85; P2 (6,2): b1 -70, b2 -65, b3 -75; P3 (10,2): b1 -85, b2 -75, b3 -60, and the query b1 -70, b2 -65, b3 -75
- **WHEN** the distances are computed
- **THEN** d(P2) = 0 and d(P1) = 9.4281 and d(P3) = 13.1233 (each within 1e-3)

#### Scenario: Receiver reads 9 dB higher
- **GIVEN** the same map and the query b1 -61, b2 -56, b3 -66 with `commonShift`
- **WHEN** the distances are computed
- **THEN** the offset for P2 is 9.0 and d(P2) = 0, d(P1) = 9.4281, d(P3) = 13.1233 (each within 1e-3)

#### Scenario: Offset correction disabled
- **GIVEN** the same query and `offsetMode = none`
- **WHEN** the distances are computed
- **THEN** d(P2) = 9.0, d(P1) = 15.5242 and d(P3) = 18.0093 (each within 1e-3)

#### Scenario: Too few shared beacons for an offset
- **GIVEN** a query that shares only one beacon with a point
- **WHEN** the offset for that point is computed
- **THEN** it is 0

### Requirement: The estimate is the weighted mean of the k nearest points with spread and an uncalibrated confidence
The strategy SHALL sort the points by `(d_p, point index)` ascending and take the first `k` (default 3, at most the number of points). With weights `w_i = 1/(d_i + epsilonDb)` (`epsilonDb` = 1.0) it SHALL report `rawPoint` as the weighted mean of the neighbours' coordinates, `point` as its projection onto the walkable graph (nil when the projection fails), `spreadMeters` as `sqrt(Σ w_i·|p_i − rawPoint|² / Σ w_i)`, `confidence` as `clamp(1 − d_1/dMaxDb, 0, 1) · min(1, |H|/3)` with `dMaxDb` = 12 and `|H|` the number of beacons with a query value, `beaconsUsed` as `|H|`, `wasHeld` false, and `aisleID` and `aisleProbability` nil. `confidence` SHALL be documented as a score that is not calibrated and not a probability.

#### Scenario: Three neighbours
- **GIVEN** the map and the exact query of the distance scenarios
- **WHEN** `estimate` runs with `k = 3`
- **THEN** the neighbours are P2, P1, P3, `rawPoint` is (5.914, 2.0), `spreadMeters` is 1.5095 and `confidence` is 1.0 (each within 1e-3)

#### Scenario: Single neighbour
- **GIVEN** the same map and query with `k = 1`
- **WHEN** `estimate` runs
- **THEN** `rawPoint` is (6.0, 2.0) and `spreadMeters` is 0

#### Scenario: Offset-corrected query gives the same estimate
- **GIVEN** the query of the 9 dB scenario with `commonShift`
- **WHEN** `estimate` runs with `k = 3`
- **THEN** `rawPoint` is (5.914, 2.0), `spreadMeters` is 1.5095 and `confidence` is 1.0 (each within 1e-3)

#### Scenario: Uncorrected offset lowers confidence
- **GIVEN** the 9 dB query with `offsetMode = none`
- **WHEN** `estimate` runs with `k = 3`
- **THEN** `rawPoint` is (5.8515, 2.0), `spreadMeters` is 2.9104 and `confidence` is 0.25 (each within 1e-3)

#### Scenario: Projection onto the walkable graph
- **GIVEN** a weighted mean that lies inside a shelf of the test layout
- **WHEN** `estimate` runs
- **THEN** `point` is the projected point of `WalkableProjector` for `rawPoint` and differs from `rawPoint`

#### Scenario: Ties are resolved by point order
- **GIVEN** two points with equal distance
- **WHEN** the neighbours are selected for `k = 1`
- **THEN** the point with the lower index is chosen

### Requirement: Results are deterministic and carry the map provenance
Two runs with the same map, layout, observations and configuration SHALL produce equal `PositionEstimate` values (bit for bit on the same platform). The strategy SHALL expose the map `origin`, the source recording names and hashes and the counts of dropped, ignored and invalid inputs for debug output. No result produced with a `simulated` or `external` map SHALL be labelled `measured` in any report written by the tools of this change.

#### Scenario: Replay twice
- **GIVEN** the synthetic test-room recording, its layout and a fixture map
- **WHEN** `indooro-replay --strategy fingerprintKNN --radio-map <fixture>` runs twice
- **THEN** both runs exit with code 0 and write byte-identical files

#### Scenario: Python reference agrees
- **GIVEN** 20 seeded random maps and queries
- **WHEN** the Swift strategy and the Python reference (`reference.py`) compute `rawPoint`, `spreadMeters` and `confidence`
- **THEN** they agree within 1e-9
