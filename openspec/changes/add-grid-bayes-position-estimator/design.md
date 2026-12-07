## Context

Verified against the worktree (base `main` `61a3ab4d`). Paths relative to `swift/indooro-EinkaeuferFinal/` unless stated. `Nav` = `Packages/IndooroKit/Sources/IndooroNavigation`.

- Current estimator: `Nav/PositioningPipeline.swift` (`tick`, `solve`), `Nav/BeaconPositionSolver.swift`, `Nav/PoseFusionService.swift`, `Nav/WalkableProjector.swift`; constants in `Nav/StabilizedNavigationConfig.swift` (`BeaconPositioningConfig`, path-loss 2.8, default TX power −72 dBm). Data sources: CoreLocation ranging delivers per beacon `rssi` (an average since the previous callback, Apple `CLBeacon.rssi` documentation, see `docs/engineering/research/positioning-methods.md` 1.1) about once per second; CoreBluetooth `didDiscover` delivers per-advertisement RSSI (`BeaconManager.swift` around lines 2242-2320; iBeacon frames are normally hidden from CoreBluetooth, see research file).
- Beacon points: `BeaconCatalog.anchors` (`IndooroPositioning/BeaconCatalog.swift`) uses the raw layout `x, y` of the beacon element; the same points feed the trilateration solver. This change uses the same points.
- Prototype (Python, research, not the product): `tools/sim-lab/indooro_sim/estimators.py` `GridBayesFilter` (class docstring: "discrete Bayes filter (hidden Markov model) over walkable cells with an RSSI likelihood. No distance inversion") and `OffsetGridBayesFilter` (joint hypothesis over a common RSSI offset and a censored likelihood for silent beacons); helper geometry in `tools/sim-lab/indooro_sim/layout.py` (`StoreGrid.walkable_cells`, `crossings`, `aisle_labels`); signal model `tools/sim-lab/indooro_sim/signal.py` and parameter provenance `docs/engineering/research/beacon-signal/PARAMETERS.md`. The sprint experiments used `OffsetGridBayesFilter(g, plan, p1m=-65.0, n=2.3, shelf_loss_db=3.0, miss_weight=1.0)` (`tools/sim-lab/experiments/sprint_beacon_signal.py`). All simulation numbers are SIMULATED.
- Layout: 1 cell = 1 m, origin top-left, y down; cell `(cx, cy)` has centre `(cx + 0.5, cy + 0.5)` (`IndoorGraph.swift` node convention). The normative derivation of walkable cells, blocking element ids and aisle labels is owned by `define-spatial-store-model` (EP-02); this change consumes it and does not re-derive it.
- Interface: `add-positioning-strategy-interface` (EP-05) defines `PositionEstimating` (input: timestamped beacon observations and optional step/heading; output `PositionEstimate` with point, spread radius, confidence, aisle id, aisle probability, strategy id). That change is written in parallel; names below follow its backlog scope and are verified against the merged code in task 0.

## Goals / Non-Goals

**Goals**
- A Swift implementation that can be reimplemented from this document alone, with deterministic ordering and numeric rules, and that reproduces the Python prototype on shared vectors within stated tolerances.
- Outputs that make navigation honest: point, covariance/spread, confidence, aisle posterior (AD-3).
- Works with one or two beacons (the posterior widens instead of the position freezing).

**Non-Goals**
- No claim about real-world accuracy. The default parameters are assumptions; acceptance is relative to `trilateration` on the benchmark and later on recorded walks (AD-1, AD-2).
- No default switch, no UI, no PDR fusion, no per-store parameter learning beyond the common offset (store parameters come from `add-store-commissioning-walk`).
- No bit-identical equality with Python (different libraries, summation order).

## Decisions

### D1 Strategy registration (AD-2)

`GridBayesEstimator: PositionEstimating`, strategy id `"gridBayes"`, registered in the factory of EP-05 under the configuration value `positioningStrategy = .gridBayes`. The default value stays `.trilateration`; Release builds ship with the default. A DEBUG setting (and `indooro-replay --strategy gridBayes`) selects it. The class is not thread-safe: one serial context calls `ingest`/`update` (the host must not call it on the main thread tick, see D11). No Apple frameworks are imported (Foundation only: `exp`, `log`, `log10`, `erfc`, `hypot`, `floor`).

### D2 State space

- Cells: all walkable cells of the spatial model, ordered by ascending `cy`, then ascending `cx` (row-major). Cell `i` has centre `xy[i]`. This order is normative for every array below (it is `np.nonzero(~blocked)` order in the prototype).
- Neighbours: 4-connected (`+x, -x, +y, -y` in this order); `nb[i][k] = -1` when the neighbour is blocked or outside the grid.
- Offset hypotheses: `offsetsDB`, ascending; default `-24, -21, ..., +24` (17 values, step 3 dB). The common offset `o` models the receiver gain, TX power setting and mean model error shared by all beacons (AD-2).
- Belief: `joint[o][i]`, `Double`, sum 1. Size `O × N`. Marginals: `b[i] = Σ_o joint[o][i]`, `offsetMarginal[o] = Σ_i joint[o][i]`.
- Beacons: layout beacons with a point inside the grid, sorted by name (stable order); `beaconIndex[name]`. Observations of unknown names are ignored.

### D3 Expected RSSI table (model, computed once per layout/profile/beacon set)

For beacon `j` and cell `i` with `d = hypot(xy[i].x - bx_j, xy[i].y - by_j)`:

```
mu[j][i] = ref_j - 10 * n * log10(max(d, d0)) - shelfLoss(j, i) + beaconOffset_j
shelfLoss(j, i) = min(maxShelfLossDB, shelfLossDB * crossings(j, i))     (0 when shelfLossDB == 0)
```

`ref_j` is the per-beacon reference RSSI at 1 m (D9), `n` the path-loss exponent, `d0 = 0.3` m (near-field clamp), `beaconOffset_j` a per-beacon offset in dB from the store profile (default 0).

`crossings(j, i)` = number of distinct blocking elements met by the straight line from the cell centre `a` to the beacon point `b`: `dist = hypot(b - a)`, `steps = max(2, Int(dist / 0.2))` (truncation), for `s = 1 ..< steps`: `t = Double(s) / Double(steps)`, point `a + (b - a) * t` (this exact expression and order), cell `(floor(x), floor(y))`; if inside the grid and `blockedElementId[cell] >= 0`, add the id to a set; result is the set size. The element that carries the beacon counts when a sample lands in it (as in the prototype); see Open Questions. The table is `O(B × N × dist/0.2)` and is built off the main thread when the layout or the beacon set changes; it is cached per `(layout revision, beacon set, profile)`.

### D4 Prediction (lazy random walk bounded by walking speed and walls)

For `dt = max(t - tLast, 0)` (first update: no prediction):

```
v = walkingSpeedMps (1.3);  steps = max(1, ceil(v * dt / 0.7));  a = min(0.2, (v * dt)^2 / (2 * steps))
repeat steps times, for every offset slice b = joint[o]:
    new = b * (1 - 4a)
    for k in 0..<4: for every cell i: if nb[i][k] >= 0 then new[nb[i][k]] += a * b[i] else new[i] += a * b[i]   (blocked direction: stay)
    b = new
```

Properties (tested): mass is conserved; mass never enters a blocked cell; `dt = 0` gives `a = 0` and no change; per axis the walk variance is `(v·dt)²` (std equals distance walked at the assumed speed, a generous bound so standing, walking and turning are all covered); `dt = 1.0` gives `steps = 2, a = 0.2`; `dt = 0.35` gives `steps = 1, a = 0.1035`. Offset diffusion (once per update with `dt > 0` or not first): `mixed = (1 - 2δ)·J`; `mixed[o+1] += δ·J[o]`; `mixed[o-1] += δ·J[o]`; `mixed[0] += δ·J[0]`; `mixed[last] += δ·J[last]` (reflecting edges), `δ = offsetDiffusion = 0.002`. A motion hook `MotionHint?` (steps, heading, standing) is accepted by `predict` and ignored in this change (tested as no-op).

### D5 Measurement update

Observation epoch: heard beacons `H` with RSSI `z_j` (dB) and silent beacons `S` = layout beacons not in `H` for this epoch. Valid RSSI: finite and within `-110 ... -20`; others are dropped and counted. Several values of one beacon within the epoch are averaged arithmetically in dB. For every `(o, i)`:

```
ll[o][i] = - 0.5 * Σ_{j in H} (z_j - o - mu[j][i])^2 / sigma^2
           + missWeight * Σ_{s in S} logPhi((threshold - o - mu[s][i]) / missSigma)
```

`logPhi(x) = log Φ(x)` of the standard normal. Heard beacons use a Gaussian density (constants cancel in normalisation). Silent beacons use the probability of being below the receiver threshold (Tobit/censored model): a silent beacon that should be loud in cell `i` penalises `i`; a silent beacon that would be weak there does not. `missWeight` scales this term because silence has more causes than distance (packet loss, body shadowing, a dead beacon); it is a provisional assumption.

Then: `ll -= max(ll)` (global max over `o, i`); `joint *= exp(ll)` elementwise; `s = Σ joint`; if `s` is not finite or `s <= 0` set `joint` to uniform and increment `degenerateResets`; else `joint /= s`; floor: `joint = (1 - floorProbability)·joint + floorProbability / (O·N)` (default `1e-4`). The floor lets mass return to any `(o, i)` after wrong convergence or a teleport of the user. An epoch with no heard beacon applies only the silent term.

`logPhi` implementation (Swift has no `log_ndtr`): for `x > -20`: `log(0.5 * erfc(-x / sqrt(2)))`; for `x <= -20`: `-0.5·x² - log(-x) - 0.5·log(2π) + log(1 - 1/x² + 3/x⁴ - 15/x⁶ + 105/x⁸ - 945/x¹⁰)` (error below 3e-12; the three-term series with the switch at -5 that this text had first is accurate only to about 3e-4 at -5). Tested against the values in the vectors to `1e-9` relative.

### D6 Epoch scheduling

The estimator keeps a buffer of observations since the last update. `update(at: t)` runs the Bayes step when `t - lastUpdate >= epochSeconds - 1e-9` (`epochSeconds = 1.0`, matching the ranging cadence; CoreBluetooth samples are averaged per epoch), also when the epoch contains no observation (silence is evidence through the censored term and the prediction must advance); the first update after init or reset waits for the first epoch with at least one valid observation. Between epochs the previous output is returned unchanged with its age. The core function `step(t, observations)` (D4 and D5 only) is separate and is what the vectors call.

### D7 Outputs

```
b = marginal;  mean = Σ b[i]·xy[i];  Σ = Σ b[i]·(xy[i]-mean)(xy[i]-mean)^T      (2x2, no within-cell term)
estimateIndex = argmin_{i in reachable set} ( |xy[i]-mean|^2 - pullStrength · b[i] / max(b) )       (pullStrength = 4.0, first minimal index)
point = xy[estimateIndex]
spreadRadiusMeters = sqrt(trace(Σ))
confidence = Σ { b[i] : |xy[i] - point|^2 <= confidenceRadius^2 }                (3.0 m)
aisleMass[a] = Σ { b[i] : label[i] = a } for a = 0..<maxLabel;  aisleId = label[estimateIndex];  aisleProbability = aisleId > 0 ? aisleMass[aisleId] : 0
offsetMeanDB = Σ_o offsetMarginal[o]·offsets[o]
```

The point is a walkable cell centre near the belief mean, so the mean of a bimodal belief (between two aisles, inside a shelf) cannot be displayed; the spread then is large and the confidence low. `PositionEstimate` also exposes `aisleTop3` (id, probability, descending, ties lower id) and `openAreaMass = aisleMass[0]`. The output is `nil` before the first update that contained a valid observation after init/reset. Compute the reachable set along open graph edges with path length at most `speedMps × dt` from the last distinct read-out, using elapsed time since that position was adopted so a cell-centre hold can accumulate a full step. Initial read-out is unrestricted. Relocalise to the unrestricted minimiser only after at least 5 seconds (provisional) of successive fresh updates with posterior mass above 0.8 outside the reachable set (provisional), with the same unrestricted winning cell throughout. Reset that timer on silence or contrary evidence and mark the resulting discontinuity for scoring. Expose estimate validity independently of coordinates, including on silent epochs.

### D8 Initialisation, reset, signal loss

- Init: uniform over all `(o, i)`. No estimate until the first valid observation.
- `reset(to point?, sigma?)`: with a point (manual calibration, QR anchor): `joint[o][i] ∝ exp(-|xy[i]-point|² / (2·seedSigma²))`, `seedSigma = 1.5` m (provisional), uniform over `o`; without point: uniform. `lastUpdate` is cleared so the next update has no prediction.
- Signal loss: no hard reset. Silence keeps predicting (belief diffuses; spread grows; confidence falls) and applies the silent-beacon term. The host applies the age-out rule of `fix-positioning-pipeline-defects` (state unknown after `positionHoldSeconds` without a heard beacon) to the display; the filter itself continues. Recovery after a long outage or a relocation relies on the floor (D5) and is measured by the benchmark metric "recovery time after outage" (`add-positioning-benchmark-harness`), not asserted as a number here.

### D9 Parameters and their source

`GridBayesConfig` (algorithm constants, in `StabilizedNavigationConfig`) and `StoreRadioProfile` (store physics, per store). Defaults, all provisional; class per `docs/engineering/research/beacon-signal/PARAMETERS.md` (OWN measured by the team: none exists; EXT computed from public data; LIT literature; ASM assumption):

| Parameter | Default | Class | Note |
| --- | --- | --- | --- |
| `referenceRSSIDBm` (per store) | −65 | LIT/ASM | iBKS105 table gives about −66 to −68 at −12 dBm TX; TX of the Indooro beacons unknown |
| `pathLossExponent` | 2.3 | LIT+EXT | UJI fit 2.25 to 2.64 |
| `shelfLossDBPerElement` | 3.0 | ASM | no supermarket measurement; UJI book shelves 1.1 to 2.1 dB each |
| `maxShelfLossDB` | 24 | ASM | |
| `sigmaDB` | 7.0 | ASM | larger than the 6.1 dB total fading on purpose: consecutive epochs are correlated, so independent-sample sigma would be overconfident |
| `detectionThresholdDBm` | −95 | LIT | receiver sensitivity |
| `missSigmaDB` | 6.0 | ASM | |
| `missWeight` | 1.0 | ASM | value used in the sprint experiments; the prototype class default is 0.3 |
| `walkingSpeedMps` | 1.3 | ASM | |
| `offsetDiffusion`, `floorProbability`, `seedSigma`, `confidenceRadius`, `pullStrength`, `epochSeconds`, `d0` | 0.002, 1e-4, 1.5, 3.0, 4.0, 1.0, 0.3 | ASM | as in the prototype where it has them |

Per-beacon reference `ref_j`, in order: (1) layout/registry `measuredPowerDbm` (EP-04/EP-14), (2) latest valid measured-power byte of a received frame (EP-04), (3) profile per-beacon `measuredPowerDbm`, (4) profile `referenceRSSIDBm`. Per-beacon offsets and the store values come from the store positioning profile written by the commissioning walk (`add-store-commissioning-walk`); until it exists the defaults apply and the output carries `parametersOrigin = .assumedDefaults` so reports and the UI cannot confuse them with a fitted store. The profile has `origin`, `fittedFromReportId?`, `version`.

### D10 Cross-check vectors against the Python prototype

`tools/sim-lab/experiments/make_gridbayes_vectors.py` (numpy/scipy pinned in the file header) builds small layouts (for example 12 × 8 with two shelf rows, 3 to 5 beacons, one shelf-mounted), runs `OffsetGridBayesFilter` with explicit parameters (offsets `-12 ... 12`, `p1m -65`, `n 2.3`, `sigma 7`, `shelf_loss_db 3`, `miss_weight 1`) on seeded traces (clean model data, noisy data, silence of 5 epochs, teleport of 15 m, single beacon, no beacon heard, wall between user and beacon), and writes `gridbayes-vectors/<name>.json`: grid (`blocked`, `blockedElementId`, `aisleLabel` as arrays, so the test does not depend on EP-02), beacons, parameters, observations per step, and per step the expected `marginal` belief, `offsetMarginal`, `mean`, `estimateIndex`, `estimateMargin` (best minus second-best score), `confidence`, `aisleMass`, `spreadRadius`. A Python test regenerates the vectors in a temp directory and compares them with the committed files (tolerance 1e-12) so prototype changes cannot silently invalidate them.

Swift tolerances (`GridBayesCrossCheckTests`): `marginal`, `offsetMarginal`, `aisleMass`: max absolute difference `<= 1e-9` after each step; `mean`, `spreadRadius`: `<= 1e-6` m; `confidence <= 1e-9`; `estimateIndex` equal when `estimateMargin > 1e-6`, otherwise the estimate must be one of the two best cells; `mu` table entries `<= 1e-9` dB; `logPhi` `<= 1e-9` relative. These are numerical-equivalence tolerances (Double on both sides), not accuracy claims; if a platform needs looser values the test records the observed maximum and the tolerance is changed with a comment, never silently. For point-dependent vector fields, apply the same constrained read-out to the prototype belief in the vector writer before comparison.

### D11 Performance and memory (device measurement)

Per update cost is `O × N × (steps·5 + |H| + |S|)` multiply-adds plus `O × N` `exp` and `|S| × O × N` `logPhi`. Demo layout: `N` walkable cells measured in task 6.1 (about 1 500 expected, not assumed), `O = 17`, up to 40 beacons. Memory: `joint` 2 × `O·N·8` bytes (two buffers), `mu` `B·N·8`, `crossings` `B·N·2` (UInt16). Measurement rule: `GridBayesPerformanceTests` (XCTest `measure` with `XCTCPUMetric`, `XCTMemoryMetric`, 1 000 updates of the replay trace) on macOS CI as an information value; the binding measurement is Instruments (Time Profiler, Allocations) on the oldest supported iPhone, 60 s walk, estimator running on a utility-QoS serial queue. Provisional budget to be confirmed or changed by the measurement: P95 update `<= 50 ms`, resident extra memory `<= 15 MB`, no main-thread work above 1 ms (the host copies the output). Reduction options if exceeded, in this order: `Float` belief, 9 instead of 17 offsets, skipping cells with mass `< 1e-12` in the prediction, `epochSeconds = 1.5`. The measured numbers and the device are written into the PR and `docs/engineering/research/` notes; no budget is claimed before it.

### D12 Acceptance gates (relative, set from the first baseline)

On the benchmark harness (`add-positioning-benchmark-harness`, scoring suite, committed baseline file, bootstrap intervals over seeds): (a) non-regression: for correct-aisle rate, jump rate, failure rate time to first fix, P90 and P95 metre error, `gridBayes` is not worse than `trilateration` beyond the harness's regression tolerance; (b) required improvement: wrong-aisle rate of `gridBayes` is lower than that of `trilateration` on the aggregate and in every scenario class where `trilateration`'s wrong-aisle rate is greater than 0, with non-overlapping 95 % intervals on the aggregate; (c) every report is labelled simulated; (d) the mismatch scenarios (wrong exponent, device offset ±8 dB, shelf loss 0 and 2× the assumed value, wrong measured power on one beacon) are part of the suite. The numeric tolerances are written after the first run by a proposal that the team confirms; this change delivers the machinery and records the first run, it does not switch the default. Switching needs field recordings and a later change (AD-2 migration). Needs to finish: commit the scored report, including P50/P90 metre error, jump rate across outages, and confidence calibration. The provisional calibration gate requires aisle expected calibration error ≤ 0.10 and spread coverage ≥ 0.68, with sample counts. Missing calibration fails the gate. The candidate stays behind its flag regardless of the simulated gate result.

## Risks / Trade-offs

- Current evidence is a simulation from the same propagation model family plus one static Android dataset. Grid Bayes is a candidate behind a flag. Switching the default requires paired replay of real iPhone recordings.

- Model mismatch gives confident wrong posteriors: mitigated by σ = 7 dB, floor, common offset, censored silence with a weight, and by reporting spread honestly; not removable without store data (commissioning walk).
- CoreLocation `rssi` is averaged by iOS over an undocumented window; CoreBluetooth hides iBeacon frames: the filter's per-epoch values may be smoother than the model's σ assumes (conservative direction).
- Beacon coordinates: the half-cell question (below) shifts every `mu` by up to 0.5 m.
- Shelf-mounted beacons count their own shelf as a crossing (prototype behaviour): bias towards weaker predicted RSSI inside that shelf's aisle sides.
- CPU/memory on older iPhones unknown: measured in D11; fallbacks listed.
- Discrete 1 m cells: the point estimate is quantised to cell centres; display smoothing is the host's job (marker animation).

## Migration Plan

Add-only: new files, one factory case, one config struct. Default strategy unchanged, so no user-visible change. Rollout: DEBUG selection and replay on recordings, then benchmark gate, then a later change switches the default. Rollback: remove the factory case or set `positioningStrategy = .trilateration` (the default); the cached `mu` table is derived data and needs no migration.

## Test Strategy

- Linux cloud (after EP-01, EP-02, EP-05): unit tests `GridBayesPredictionTests`, `GridBayesLikelihoodTests`, `GridBayesOutputTests`, `GridBayesNumericsTests`, `GridBayesCrossCheckTests` (vectors), `GridBayesDeterminismTests` (two runs equal bit for bit on the same platform), replay of synthetic and simulated recordings through `indooro-replay --strategy gridBayes`, the Python vector regeneration test (`python -I -m unittest` in `tools/sim-lab`), benchmark gate run in CI by EP-09.
- macOS/Xcode: build in the app target, `GridBayesPerformanceTests` information values.
- Device (iPhone + beacons): Instruments measurement (D11); real recordings through replay (field gate, with `establish-pilot-field-measurement`).

## Definition of Done

- All requirements of `grid-bayes-position-estimator` have a named passing test; vectors pass within the tolerances; Python regeneration test passes.
- Strategy selectable in DEBUG and by `indooro-replay`; default unchanged (a test asserts the default is `trilateration`).
- First benchmark run committed as report with the gate table, labelled simulated, and the proposal of numeric tolerances raised for team confirmation.
- Device measurement either done and documented or listed as open (no budget claim without it).
- `npx -y @fission-ai/openspec@1.3.1 validate add-grid-bayes-position-estimator --strict` passes.

## Open Questions

- BLOCKER (soft): exact names/signatures of `PositionEstimating`, `PositionEstimate` and the factory in `add-positioning-strategy-interface`; adapt the adapter, not the semantics.
- BLOCKER (soft): `define-spatial-store-model` must expose per-cell `blockedElementId` (not only a boolean) and aisle labels; if it exposes only booleans the crossing count falls back to counting blocked-cell runs (changes the shelf term; the vectors then need the same rule).
- Which point of a beacon element is the antenna (`x, y` as the solver uses, or the element centre)? A 0.5 m shift is not negligible against a 2 m aisle. EP-02's normative convention decides; this change follows `BeaconCatalog.anchors`.
- Should the element that carries a beacon be excluded from its own crossing count? Prototype: no. A product decision after the first benchmark run shows the effect.
- Is `epochSeconds = 1.0` right for CoreBluetooth-only operation? Unknown until a recording shows the advertisement rate.
