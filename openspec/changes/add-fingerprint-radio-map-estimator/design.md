## Context

Verified against the worktree (base `eng/integration`). Paths relative to `swift/indooro-EinkaeuferFinal/` unless stated. `Nav` = `Packages/IndooroKit/Sources/IndooroNavigation`.

| Item | Where | Fact |
|---|---|---|
| Strategy interface | `openspec/changes/add-positioning-strategy-interface/` (EP-05, not merged when this was written) | Defines `PositionEstimating` (`observe`, `estimate(at:)`, `calibrate`, `reconfigure`, `reset`), `PositionEstimate` (`point`, `rawPoint`, `confidence`, optional `spreadMeters`, `aisleID`, `aisleProbability`, `beaconsUsed`, `wasHeld`), `PositioningStrategyContext`, `PositioningStrategyRegistry`, and the headless `indooro-replay`. `Nav` contains none of these yet (`ls Nav`: `PositioningPipeline`, `NavigationReplay`, `IndoorGraph`, `WalkableProjector`, ...). Names below follow the EP-05 design; task 0.2 verifies them. |
| Recording lines | `Nav/NavigationReplay.swift` | `MeasurementRecord` has `t`, `source` (`rssi` or `ranging`), `beacon`, `rssi`, optional `accuracy`, `proximity`, `txPower`. `TruthRecord` has `t`, `x`, `y`, optional `marker` (`^M[0-9]{1,3}$`). `SessionRecord` has `schema`, `deviceModel`, optional `scenario`, `role` (`calibration`, `evaluation`). The `measurement` beacon name is the layout `beaconId`. Fixture: `NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl` with `layout-synthetic-testraum.json` (beacons `Indooro1..4`). |
| Beacon points | `Nav/NavigationReplay.swift` (line 572: `element.type == "beacon"`, `element.beaconId`), `IndooroPositioning/BeaconCatalog.swift` | Beacon point = layout element `x, y`. Same points as the other strategies. |
| Projection | `Nav/WalkableProjector.swift`, `Nav/IndoorGraph.swift` | `WalkableProjector(graph:).project(_:floor:) -> IndoorEdgeProjection?` with `projectedPoint`; internal to the module, so the estimator in `Nav/Fingerprint/` can use it. Deterministic, no history. |
| Prototype | `tools/sim-lab/experiments/uji_library.py` lines 268-280 | Radio map = per-point mean of the calibration campaign, not heard filled with -105 dBm; query = mean of the epochs, not heard -105; Euclidean distance over a beacon subset; 3 nearest neighbours; mean of their coordinates snapped to a walkable cell. This is the numeric ancestor of D3 and D4. `external` data, Android, a library. |
| Evidence | `docs/engineering/research/beacon-signal/RESULTS.md`, `docs/engineering/research/positioning-methods.md` | UJI kNN median 2.3-2.4 m, wrong-aisle 12-19 % with survey points in corridors only (caveat in RESULTS.md: weaker setup than the filter); "any model-based method calibrated on one phone and used on another without offset handling: 7-14 m"; device offsets 17-19 dB between phone models. Literature: Faragher and Harle 2015 (fingerprinting with BLE), rank-based fingerprinting for offset invariance (Machaj et al. 2011, secondary source), radio-map staleness when a beacon moves, simulated maps usable for algorithm comparison only (Kawecki et al. 2022, abstract level). No supermarket number exists. |
| Python lab | `tools/sim-lab/` | Contains `indooro_sim/{estimators,layout,metrics,signal,walker}.py` and `experiments/`; no `pyproject.toml`, no `tests/`, no CLI yet (EP-08 adds them). The builder here is written against the EP-08 package layout (task 0.3). |
| AD-2 text | `docs/engineering/ARCHITECTURE-DECISIONS.md` | Fingerprinting was an alternative that was not chosen as the main route; "Rejected for now" lists per-store fingerprint surveys. The amendment makes `gridBayes` a candidate and demands a second reference. This change adds a third candidate under the same flag and benchmark rules; it does not turn fingerprinting into a store requirement. |

## Goals / Non-Goals

Goals:
- A deterministic, reimplementable specification of one fingerprint strategy and of the map format, small enough to be tested exhaustively on Linux.
- A fair test: the map is built only from data that the scored recordings do not contain, and every result carries the map origin.
- No dependence on a survey: the estimator works with any map that satisfies the format, whatever produced it.

Non-Goals:
- No accuracy claim, no gate, no change of the default strategy (AD-2 amendment).
- No survey procedure, no dense-grid recording protocol, no change to the commissioning walk (EP-18 decides what its walk records).
- No temporal filter, no motion input (`observe(MotionObservation)` is ignored), no aisle posterior, no per-device offset table.
- No map download or app integration.

## Decisions

### D1 Strategy `fingerprintKNN`

`FingerprintEstimator: PositionEstimating`, id `"fingerprintKNN"`, registered in the registry of EP-05. Foundation only (`exp` is not needed; `sqrt`, `Codable`, `JSONDecoder`). One serial caller, not thread-safe. Needs a `RadioMap` at creation: `PositioningStrategyRegistry.make` throws `FingerprintError.radioMapMissing` when the context carries no map (D9). Release default stays `trilateration`; nothing in the app selects this strategy.
Alternatives rejected: a Swift port of the Python lambda with hard-coded constants (no format, no staleness check, no provenance); a kNN inside `GridBayesEstimator` as an alternative likelihood (couples two candidates and two lanes of work).

### D2 Radio map `indooro-radio-map/1`

```json
{
  "schema": "indooro-radio-map/1",
  "origin": "simulated",
  "source": {
    "builder": "simlab radiomap 1",
    "recordings": [{"name": "sim-standing-001.jsonl", "sha256": "<64 hex>", "origin": "simulated", "role": "calibration"}],
    "note": "free text, optional, no device or person identifiers"
  },
  "receiver": "iPhone 15 | null",
  "layout": {"shopName": "Testraum", "gridWidth": 14, "gridHeight": 8},
  "missingFillDbm": -105,
  "beacons": [{"name": "Indooro1", "x": 2.0, "y": 1.5}],
  "points": [
    {"id": "M1", "x": 1.0, "y": 5.0, "epochs": 60,
     "rssi": [{"mean": -77.2, "std": 2.1, "heardFraction": 0.95}, null]}
  ]
}
```

Rules (normative in the spec): `origin` is one of `simulated`, `external`, `measured`; `unknown` or a missing value is invalid (AD-5). `beacons` sorted by `name` (byte order), unique. `rssi` has exactly one entry per beacon in that order; `null` means the beacon was never heard at that point. `mean` in -110...-20, `std` >= 0, `heardFraction` in (0, 1]. `points` ordered by `id` (marker number ascending, then `P<n>` in numeric order); ids unique; coordinates in metres, layout convention (1 unit = 1 m, origin top left, y down). At least 3 points and 2 beacons. `missingFillDbm` in -120...-90, default -105 (the prototype value; assumption `ASM`: below the receiver sensitivity). The file contains no timestamps, no device names, no person data. JSON key order is sorted and numbers are written with 6 decimals so equal input gives equal bytes.

### D3 Query vector

The estimator keeps valid observations of the last `windowSeconds` (default 3.0, `ASM`: three ranging epochs at 1 Hz; CoreBluetooth samples are averaged the same way). At `estimate(at: t)` the query is, per beacon known to the map, the arithmetic mean in dB of the valid RSSI values with `t - windowSeconds < t_obs <= t`. Valid: finite integer in -110...-20 (0 and 127 are dropped as in `NavigationReplay`); other values are counted in `droppedInvalid`. `source` rssi and ranging are treated alike. Observations of beacons that are not in the map are ignored and counted. `H` = beacons with a query value. If `|H| < minHeardBeacons` (default 1) there is no estimate (D6).

Alternative rejected: Kalman or EMA smoothing of the query (adds lag and hides whether the map or the filter causes errors; temporal filtering is the job of later strategies).

### D4 Distance with common-offset correction

For map point `p` with heard set `Hp` (entries that are not `null`), common set `C = H ∩ Hp`, query `z`, map mean `m`:

```
o_p  = clamp( mean_{j in C}( z_j - m_pj ), -maxOffsetDb, +maxOffsetDb )   if offsetMode == commonShift and |C| >= minCommonBeacons, else 0
S    = H ∪ Hp                                   (beacons heard in neither are excluded)
a_j  = z_j - o_p  (j in H)     else  fill        (fill = map.missingFillDbm)
b_j  = m_pj       (j in Hp)    else  fill
d_p  = sqrt( (1/|S|) * Σ_{j in S} (a_j - b_j)^2 )
```

Defaults (all `ASM`, provisional): `offsetMode = commonShift`, `maxOffsetDb = 24`, `minCommonBeacons = 2`, `fill` from the map. `offsetMode = none` is selectable for tests and for studying the effect. The offset is computed per candidate point, so a receiver that reads 9 dB higher than the receiver that recorded the map gives the same distances (scenario in the spec). Normalising by `|S|` keeps points that hear many beacons from being preferred only because they have more terms. A beacon that the map heard at `p` but the query did not hear contributes `(fill - m_pj)^2`, which is the censored-data shortcut of the prototype and penalises a point that should have been loud; the weight of silence is therefore the fill value, documented as an assumption (the Bayes filter uses a proper censored model; this is a known simplification).
Alternatives: signal-strength rank distance (offset-free without a parameter, discards magnitude; kept as an open question and a possible follow-up), subtracting the mean of the whole vector (breaks when the sets of heard beacons differ), median offset (more robust, no benefit shown yet).

### D5 Neighbours, weights, outputs

Sort points by `(d_p ascending, point index ascending)`; take the first `k` (default 3, `ASM`: the prototype value; capped at the number of points). Weights `w_i = 1 / (d_i + epsilonDb)`, `epsilonDb = 1.0`. Then:

```
raw      = Σ w_i * (x_i, y_i) / Σ w_i                                (rawPoint)
point    = WalkableProjector.project(raw).projectedPoint             (nil if the graph is empty or the projection fails)
spread   = sqrt( Σ w_i * |(x_i, y_i) - raw|^2 / Σ w_i )              (spreadMeters, metres)
confidence = clamp(1 - d_1 / dMaxDb, 0, 1) * min(1, |H| / 3)         (dMaxDb = 12, ASM)
beaconsUsed = |H|,  wasHeld = false,  aisleID = nil,  aisleProbability = nil
```

`confidence` is an uncalibrated score between 0 and 1, not a probability; consumers must not treat it as one (AD-3). `spreadMeters` is the weighted dispersion of the neighbours: it is small when the neighbours agree and says nothing about the distance to the true position. The weighted mean of far-apart neighbours can lie inside a shelf; the projection moves it to the walkable graph, `rawPoint` keeps the unprojected value so that the benchmark can see the effect.
Rejected: choosing the single best point (quantises to the map grid and is the `k = 1` setting, still available); adaptive k (no evidence).

### D6 No estimate, silence, reset, calibrate

- `|H| = 0` (nothing valid in the window): `point = rawPoint = nil`, `confidence = 0`, `beaconsUsed = 0`, `spreadMeters = nil`. No hold: the host's age-out rule for the display belongs to `fix-positioning-pipeline-defects`.
- `reset()` clears the observation buffer. `reconfigure(context)` replaces graph and beacon points, re-validates the map (D7) and clears the buffer; a failed validation makes later `estimate` calls return the no-estimate result and sets `lastError` (the interface has no throwing `reconfigure`; task 0.2 checks and adapts).
- `calibrate(to: p, at:)` returns `p` projected on the graph and keeps no state (a fingerprint estimate has none to correct); the next `estimate` is independent of it.
- `observe(MotionObservation)` is ignored (tested as no-op).

### D7 Staleness and compatibility check (at creation and `reconfigure`)

1. `map.layout.gridWidth/gridHeight` must equal the layout's; `shopName` mismatch is a warning.
2. Let `B` = map beacons whose name also exists in the context's beacons. `|B| >= 2`, else `FingerprintError.tooFewSharedBeacons`.
3. For every beacon in `B`: distance between map coordinates and layout coordinates `<= beaconToleranceMeters` (0.5 m). Otherwise `FingerprintError.staleRadioMap(beacon:, movedMeters:)`: a moved beacon invalidates every fingerprint that contains it; the strategy refuses to start. It does not drop that beacon silently.
4. Map beacons not in the layout and layout beacons not in the map are ignored and counted in `ignoredMapBeacons` / `ignoredLayoutBeacons` (visible in a debug description).
The layout has no revision hash that the app and the builder share, so this geometric check is the only coupling; a changed shelf layout with unchanged beacons passes the check. That residual risk is stated in the spec and in `RADIOMAP.md`.

### D8 Builder `simlab radiomap build` (Python)

Input: one or more `indooro-recording` JSONL files (`/2` or `/3`), the layout JSON, `--out map.json`, options `--trim-seconds` (default 2.0), `--min-epochs` (default 5), `--note`.
1. Parse lines `session`, `measurement`, `truth` only (others ignored). Origin comes from the `session` line (`/3`). A recording without an explicit origin is `unknown` and is refused (AD-5); `--origin` cannot override it. All inputs must have the same origin, else exit 2. A recording whose session `role` is `evaluation` is refused unless `--allow-evaluation` is given, which prints a warning that results are then circular and writes `source.recordings[].role`.
2. A hold = consecutive `truth` lines with the same position (each coordinate within 0.05 m) from the first line to the first truth line with a different position, or to the last measurement of the file. The hold id is the marker when present, else `P<n>` numbered in time order over all inputs in command-line order. Hold ids must be unique across all input recordings, otherwise the build fails with exit 2 (explicit is better than silent renumbering or merging).
3. Window of a hold: `[t_start + trim, t_end - trim]`; epochs are 1.0 s bins from the window start. A hold with fewer than `min-epochs` epochs is skipped and listed in the report.
4. Per beacon of the layout: values = all valid RSSI (-110...-20) of `measurement` lines in the window; `mean` arithmetic mean in dB, `std` sample standard deviation (n-1; 0 for one value), `heardFraction` = bins with at least one valid sample divided by all bins. No value: `null`. Beacons of the recording that are not in the layout are reported and dropped.
5. Output per D2, sorted, rounded to 6 decimals, trailing newline; SHA-256 of each input recorded. Deterministic: same inputs give the same bytes. Exit codes: 0 done, 2 usage/invalid input/origin rule violated, 3 fewer than 3 usable points.
`simlab radiomap verify --map M --against R...`: exit 0 when no `against` recording has a SHA-256 listed in `source.recordings`, else exit 4 with the names (the anti-circularity check for the benchmark; a recording must not both build and score a map). A second check, `--same-layout`, is not added: tuning and scoring on different layouts is a benchmark rule (EP-09), not this tool's job.

### D9 Delivery of the map to the strategy

`PositioningStrategyContext` gets one additive optional field `radioMapURL: URL?` (default nil); `PositioningStrategyRegistry.make(id: "fingerprintKNN", context:)` loads and validates the file with `RadioMap.load(from:)` and throws `radioMapMissing` / `radioMapInvalid(reason)` / the D7 errors. `indooro-replay` gets `--radio-map <path>`, used only for strategies that need it; exit code 2 with a message when `fingerprintKNN` is requested without it. The strategy also has an in-memory initialiser `FingerprintEstimator(map:context:config:)` used by the tests. If EP-05 merged a different extension point (for example a free-form options dictionary), task 0.2 adopts that mechanism and the name `radioMapURL` is only a placeholder: adapt the adapter, not the semantics.
Alternative: a global or static map holder (hidden state, breaks determinism of replays); embedding the map in the recording (mixes calibration and test data, the thing the anti-circularity rule forbids).

### D10 Data honesty and circularity

- The estimator exposes `provenance` (`origin`, `source.recordings` names and hashes, builder string) for debug output; `indooro-replay` writes the map origin and the map file SHA-256 into the `warnings` of `indooro-position-comparison/2` when `fingerprintKNN` runs (`"fingerprintKNN radio map origin: simulated, sha256 ..."`). A `simulated` map scored on `simulated` recordings of the same simulator is the circular case that AD-6 describes (same signal model, standing points on the same cells): every such report carries the line "map and scoring data come from the same simulator; ranking only".
- Maps built from `external` data (UJI) are scored on the held-out campaign (the roles of EP-10), and the report names the dataset citation from the map source.
- A `measured` map exists only after the team recorded a commissioning walk (EP-18); nothing in this change creates one, and no number from a `simulated` or `external` run is ever labelled `measured`.

### D11 Performance

Per estimate `O(P × |S|)` with `P` points and about 40 beacons; a 500-point map is 20 000 multiply-adds. Memory `P × B × 24 bytes`. A test prints the time of 1 000 estimates on a generated 500 × 40 map as an information value; no budget is asserted and none is claimed for devices.

## Data shapes (Swift sketch)

```swift
public struct RadioMap: Codable, Equatable, Sendable { schema, origin: RadioMapOrigin, source, receiver, layout, missingFillDbm, beacons: [RadioMapBeacon], points: [RadioMapPoint] }
public enum RadioMapOrigin: String, Codable, Sendable { case simulated, external, measured }
public struct RadioMapPoint { id: String; x, y: Double; epochs: Int; rssi: [RadioMapCell?] }      // RadioMapCell { mean, std, heardFraction }
public struct FingerprintConfig: Equatable, Sendable { k = 3, windowSeconds = 3.0, minHeardBeacons = 1, offsetMode = .commonShift,
    maxOffsetDb = 24, minCommonBeacons = 2, epsilonDb = 1.0, dMaxDb = 12, beaconToleranceMeters = 0.5 }
public enum FingerprintError: Error, Equatable { radioMapMissing, radioMapInvalid(String), tooFewSharedBeacons, staleRadioMap(beacon: String, movedMeters: Double), gridMismatch }
```

## Risks / Trade-offs

- The map is only as good as its source. A `simulated` map reproduces the simulator's own model, so a good score there says nothing about a store; only an `external` map on a held-out campaign and, later, a `measured` map on a held-out walk are evidence (D10, AD-2 amendment).
- The only comparable number (UJI, `external`) is from a setup that favoured the filter (corridor-only survey points, other campaign for calibration). A fair second run with a map from both corridors and aisles is part of task 5.2 and must be reported with that caveat.
- Receiver offset: handled by one common shift per candidate point. Beacons whose offsets differ from each other (different TX power settings) are not corrected; per-beacon offsets would need data that does not exist (EP-35 for per-device offsets).
- Missing-beacon handling through a fill value is crude; if the first run shows that missing beacons dominate the distance, the follow-up is a censored term as in `gridBayes`, not a parameter tweak here.
- Beacon geometry check does not detect a changed shelf layout (D7). The map therefore carries the layout grid size and the doc tells operators to rebuild the map after a layout change; a layout revision hash would need a layout change and is not in scope.
- Radio maps age (battery changes, furniture, crowds, literature in `positioning-methods.md` rows for fingerprinting). No drift detection here.
- This candidate competes with the program decision AD-2. Mitigation: flag only, no survey, no UI, and a team question below.

## Migration Plan

Add-only: new files, one registry case, one optional context field, one CLI option, one Python subpackage. Default behaviour is unchanged. Rollback: remove the registry case and the subcommand; maps are derived files outside the repository (`research-data/` is git-ignored; test maps are hand-made fixtures).

## Test Strategy

- Linux: `swift test` for `Packages/IndooroKit` (new `Fingerprint*Tests`), `python3 -I -m unittest` for `tools/sim-lab/tests/radiomap`, a CLI smoke run of `indooro-replay --strategy fingerprintKNN --radio-map <fixture>` twice with byte-equal output, `openspec validate`.
- The hand-checkable vectors of the spec (three points, three beacons) are computed in Python by `tools/sim-lab/indooro_sim/radiomap/reference.py` (a 30-line reference implementation of D3-D5, not used by the product) and compared with the Swift results within 1e-9 on generated random maps (seeded). The Python reference is a test oracle, not an estimator.
- macOS/Xcode: the package and root suites once `(Lokal: macOS/Xcode)`.
- No device test.

## Definition of Done

- Every requirement of `fingerprint-position-estimator` has a passing named test; Swift and Python results agree within tolerance; builder output byte-identical on rerun.
- The strategy is selectable only through the registry and `indooro-replay`; a test asserts the default is still `trilateration`.
- `npx -y @fission-ai/openspec@1.3.1 validate add-fingerprint-radio-map-estimator --strict` passes.
- If EP-09 and EP-10 are merged: first report committed with the map origin label (task 5.2); otherwise group 5 stays open and is listed.

## Open Questions

1. (Mensch: Team, TD-12, blocks implementation) AD-2 and its amendment allow only `gridBayes` as a candidate and list per-store fingerprint surveys under "Rejected for now". This change keeps the estimator a flagged candidate and never requires a survey. Does the team accept a map from the commissioning walk (EP-18, sparse marker holds) as an input at all, or is the strategy only a research reference on `simulated` and `external` data?
2. Which extension point did EP-05 merge for per-strategy inputs? (`radioMapURL` on the context is the placeholder in D9.)
3. Do `add-simulation-lab-core` scenarios write `truth` holds (marker or constant position) for standing points, so that the builder can use them? If it writes only continuous truth, a hold-by-time-window option is needed (a small builder extension, not an estimator change).
4. Is 1 s binning in the builder right for the CoreLocation 1 Hz ranging? It matches the `gridBayes` epoch; a recording with a different cadence needs a documented rule.
5. Should a rank-based distance (offset-free, no parameter) be added as a second `offsetMode` after the first benchmark? Not decided here.
