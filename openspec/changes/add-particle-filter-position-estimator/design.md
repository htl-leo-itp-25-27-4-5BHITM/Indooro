## Context

Verified against the worktree (base `eng/integration`). Paths relative to `swift/indooro-EinkaeuferFinal/` unless stated. `Nav` = `Packages/IndooroKit/Sources/IndooroNavigation`.

| Item | Where | Fact |
|---|---|---|
| Module | `Nav/` (target `IndooroNavigation`, `swiftLanguageMode(.v5)`, depends on `IndooroModels`) | No particle filter exists. Foundation only, `SIMD2<Float>` from the standard library, `simd_*` shim in `IndooroModels/SIMDShim.swift`. New files in a subfolder need no `Package.swift` change. |
| Config | `Nav/StabilizedNavigationConfig.swift` | `StabilizedNavigationConfig` holds `beacon`, `poseFusion`, `route`, `confidence`, `planning`, `motion`; values marked `// provisional`. EP-05 adds `positioningStrategy`, EP-06 adds `GridBayesConfig`; this change adds `ParticleFilterConfig` the same way. |
| Random numbers | `Sources/IndooroNavigationTestKit/SeededRandom.swift` | `SplitMix64` with `nextUnit()` and `nextGaussian(sigma:)` (Box-Muller) lives in the test kit, which production code must not import. This change adds an internal copy named `ParticleRandom` (no name clash when tests import both modules). |
| Interface | EP-05 `openspec/changes/add-positioning-strategy-interface/design.md` D1 | `PositionEstimating`: `observe(BeaconObservation)`, `observe(MotionObservation)`, `estimate(at:) -> PositionEstimate`, `calibrate(to:at:)`, `reconfigure(_:)`, `reset()`. `PositionEstimate` has `point`, `rawPoint`, `confidence`, `spreadMeters`, `aisleID`, `aisleProbability`, `beaconsUsed`, `wasHeld`, `strategy`. `PositioningStrategyContext` has `beacons`, `graph`, `bounds`, `config`. Names are read again in task 0.2. |
| Radio model | EP-06 `openspec/changes/add-grid-bayes-position-estimator/design.md` D3, D5, D9 | Expected RSSI `mu[j][i] = ref_j - 10 n log10(max(d, d0)) - shelfLoss + beaconOffset_j`; Gaussian term for heard beacons, `logPhi` censored term for silent ones; valid RSSI -110 ... -20; per-epoch arithmetic mean in dB; `StoreRadioProfile` with `origin`, `parametersOrigin = .assumedDefaults`. Planned files `Nav/GridBayes/{GridBayesMath,GridBayesModel,StoreRadioProfile}.swift`. |
| Spatial model | `spatial/README.md`, `spatial/vectors/*.json` (EP-02, merged) | 1 unit = 1 m, origin top left, cell `(i, j)` covers `[i, i+1) x [j, j+1)`, node id `j * cols + i`, blocked cells, aisle segments with ids. The Swift adoption is owned by the consumers (`backlog.yaml` lane notes): EP-04 or EP-06, whichever merges first. |
| Aisle labels | `spatial/reference/spatial_model.py` `aisle_at(model, x, y)` | Aisle id per cell or none. The Swift side reads the same through EP-06's model. |
| Prototype | `tools/sim-lab/indooro_sim/estimators.py` | `TrilaterationBaseline`, `GridBayesFilter`, `OffsetGridBayesFilter`. No particle filter. No vectors can be generated; tests are analytic and statistical. |
| Test material | `NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl` and `layout-synthetic-testraum.json`; `Packages/IndooroKit/Sources/IndooroNavigationTestKit/Resources/layout-demosupermarkt.json` (loaded by `TestLayouts`); `SyntheticWalk`, `SyntheticRecording`, `TestLayouts`, `assertClose` in `IndooroNavigationTestKit` | Reused for replay and consistency tests. |
| Benchmark | EP-09 `design.md` D1, D2, D9 | `tools/sim-lab/benchmark/{corpus.json,estimator-defaults.json}`; check `no-shared-parameters` needs an entry per strategy; baseline entries are keyed by strategy id and pipeline revision. |
| Research | `docs/engineering/research/positioning-methods.md` section 4 table row "Particle filter with map constraint", section 6.B | Literature gains are for BLE plus step/heading fusion against a plain particle filter; depletion and tuning risk named; no supermarket numbers. |

## Goals / Non-Goals

Goals:
- A second model-based strategy with a continuous state, so the benchmark can separate "radio model" errors from "grid and motion kernel" errors.
- Outputs with the same meaning as `gridBayes` so navigation (EP-07) and the benchmark treat both alike.
- Particles can never be inside or behind a shelf.
- Reproducible runs (seeded) and a bounded cost (particle count clamp).
- A first scored comparison with `gridBayes` and `trilateration`, labelled simulated, plus a filter-seed sensitivity study.

Non-Goals:
- No accuracy claim. Defaults are assumptions, acceptance is relative on the benchmark and later on real recordings (AD-1, AD-2 amendment).
- No default switch, no UI, no step/heading fusion, no per-device offset model, no learning of store parameters, no walkable-graph snapping.
- No bit-identical equality across platforms (resampling is a threshold-and-index process; tiny float differences can change which particle is copied). Same-platform determinism only.

## Decisions

### D1 Strategy registration and boundary to gridBayes

`ParticleFilterEstimator: PositionEstimating`, id `"particleFilter"` (`PositioningStrategyID(rawValue: "particleFilter")`), registered in the factory of EP-05 under `positioningStrategy = .particleFilter`. Default stays `.trilateration`; Release builds ship the default. Not thread-safe: one serial context calls `observe` and `estimate` (the app calls from the main actor today, the replay from one thread). If the measured cost (D10) makes the main thread unsuitable, the host moves the strategy to a serial queue (as EP-06 D11 states); this change does not decide the app threading.
Alternatives considered: (a) a particle filter with its own radio model (rejected: two copies of the same physics drift apart and the comparison would then mix model and algorithm differences); (b) a Rao-Blackwellised filter that keeps the offset on a grid per particle (rejected: more state, no evidence it is needed; the offset is a nuisance parameter, a per-particle continuous value is enough); (c) not building it (the queue row asks for it; the decision stays with the team, see Open Questions).

### D2 State

Particle `p`: `x, y: Double` (metres, layout frame), `o: Double` (common offset hypothesis in dB, same meaning as EP-06's `offsetsDB` axis), `w: Double` (weight). Stored as structure-of-arrays (`[Double]` per field) for speed and deterministic iteration in index order. `N = particleCount`, default 500, valid range 100 ... 5000; a value outside the range is rejected by `PositioningStrategyRegistry.make` with a clear error (not clamped silently).
Spatial lookup (`ParticleFilterModel`): `cols`, `rows`, `walkableCellIndex[cy * cols + cx] -> Int` (EP-06's walkable-cell index, -1 when blocked or outside), `aisleLabel[cellIndex]`, both taken from EP-06's model so that both strategies see the same space. Cell of a point: `cx = Int(floor(x))`, `cy = Int(floor(y))`; a point outside the grid is blocked.
Beacons: layout beacons inside the grid, sorted by name, as EP-06 D2 (same `beaconIndex`); observations of unknown names are ignored.

### D3 Motion and map constraint

For `dt = max(t - tLast, 0)` and every particle in index order, draw `(dx, dy)` with per-axis standard deviation `motionSigma = walkingSpeedMps * dt` (default 1.3 m/s, the same value as EP-06 so that the two filters spread by the same amount without evidence). Reject a draw whose length exceeds `maxSpeedMps * dt` (default 4.0 m/s: a generous physical bound; with per-axis sigma 1.3 m it rejects about 1 % of draws and shrinks the per-axis spread by about 1 %, whereas the 2.5 m/s of `PoseFusionConfig.maxPlausibleSpeed` would reject about 16 % and distort the kernel) and draw again. A candidate move from `a` to `b` is accepted only if the straight segment `a -> b` meets no blocked cell: sample `s = 0 ... K` with `K = max(1, Int(ceil(len / 0.25)))`, point `a + (b - a) * (s / K)`, test the cell of each point. Sampling distance 0.25 m is smaller than the minimum thickness of any blocked region (one 1 m cell), so no tunnelling. Up to `moveRetries` (default 4) redraws per particle; if all fail the particle stays at `a` (it is never killed, so a particle pressed against a shelf is not lost). The offset does a random walk `o += N(0, offsetWalkSigmaDB)` per update with `dt > 0` (default 0.3 dB, reflecting at the range limits -24 and +24).
First update after init or reset: no motion. `dt = 0`: no motion and no offset step.
A motion hint (`MotionObservation`) is accepted and ignored here; a test asserts that feeding steps and headings changes nothing (the hook is for EP-33).
Rejected alternatives: killing particles that hit a shelf (depletion risk the research note names; staying keeps mass and lets the likelihood decide); a velocity state (no sensor input to support it in this change).

### D4 Likelihood (reuse, not copy)

Per update epoch (D7) the heard set `H` (beacons with at least one valid RSSI, averaged in dB) and silent set `S` (layout beacons without one) are computed exactly as EP-06 D5, by calling the same functions. For particle `i` in cell `c(i)`:

```
mu_j(i)  = ref_j - 10 * n * log10(max(d_ij, d0)) - shelfLoss(crossings[j][c(i)]) + beaconOffset_j     d_ij = hypot(x_i - bx_j, y_i - by_j)
ll_i     = -0.5 * sum_{j in H} (z_j - o_i - mu_j(i))^2 / sigma^2  +  missWeight * sum_{s in S} logPhi((threshold - o_i - mu_s(i)) / missSigma)
```

The difference to EP-06 is only that the distance uses the particle position and not the cell centre. The shelf term is looked up by the particle's cell in EP-06's crossing table (crossings were computed from the cell centre; error: a particle near a cell edge may see a different shelf count than the exact line would give; accepted, documented, measured in task 5.4 by comparing with exact per-particle crossing counts on one layout, information only). `ref_j`, `n`, `d0`, `sigma`, `threshold`, `missSigma`, `missWeight`, `beaconOffset_j`, valid RSSI range and `logPhi` are EP-06's values; `ParticleFilterConfig` holds none of them (so a store profile change affects both strategies alike).
Weights: `lw_i = log(w_i) + ll_i`; subtract `max lw`; `w_i = exp(lw_i - max)`; sum `s`; if `s` is not finite or `s <= 0` set all `w_i = 1/N` and increment `degenerateResets`; else `w_i /= s`. An epoch with no heard beacon applies only the silent term.
Cost per update: `N * (|H| + |S|)` terms, `N * |H|` `log10`, `N * |S|` `logPhi`. At `N = 500`, 40 beacons: 20 000 terms.

### D5 Resampling, roughening, injection

After the weight update compute `ESS = 1 / sum(w_i^2)`. If `ESS < essThreshold * N` (default 0.5) resample:
1. Systematic resampling: `u0 = rng.nextUnit() / N`, positions `u_k = u0 + k / N`, cumulative weights in index order, particle `k` copies the first index whose cumulative weight reaches `u_k` (ties to the lower index). Each particle is copied `floor(N*w_i)` or `ceil(N*w_i)` times. All weights become `1/N`.
2. Roughening: every copy except the first copy of each source gets jitter `N(0, roughenSigmaMeters)` per axis (default 0.2 m) and `N(0, roughenOffsetSigmaDB)` (default 0.3 dB), accepted only if the move passes the D3 segment test (otherwise unchanged). The first copy stays exact, so a unique high-weight particle is never moved.
3. Injection: the last `max(1, round(injectionFraction * N))` particles (default fraction 0.02) are replaced by fresh draws: uniform walkable cell index, uniform position inside that cell, uniform `o` in [-24, +24]. Their weight is `1/N`. This gives recovery after a teleport or a wrong convergence (the kidnapped-robot case) without a hard reset; it also keeps the estimate from being fully pinned by a wrong cluster. Recovery speed is measured by the benchmark metric `recoveryTime`, not asserted as a number.
Draw order (normative for determinism): per update, (1) motion draws in particle order, with redraws inline, then offset walk draws in particle order, (2) weight update (no draws), (3) when resampling: `u0`, then roughening draws in output order, then injection draws in order (cell, x, y, o).
Alternatives: multinomial resampling (higher variance, rejected); resampling every update (rejected: needless noise); regularised (kernel) resampling (more tuning, no evidence).

### D6 Outputs

Computed once per update epoch and cached; between epochs `estimate(at:)` returns the cached values with the age of the last update (as EP-06 D6).

```
mean     = sum w_i * (x_i, y_i)                                         -> rawPoint (may lie inside a shelf for a bimodal cloud)
Sigma    = sum w_i * (p_i - mean)(p_i - mean)^T                          (2x2)
spread   = sqrt(trace(Sigma))                                            -> spreadMeters
point    = p_m with m = argmin_i sum_j w_j * |p_i - p_j|                  (weighted medoid; first minimal index) -> point, always a particle position
confidence = sum { w_i : |p_i - point|^2 <= confidenceRadius^2 }         (3.0 m, EP-06 value)
aisleMass[a] = sum { w_i : aisleLabel(cell(p_i)) = a }
aisleID = aisleLabel(cell(point));  aisleProbability = aisleID > 0 ? aisleMass[aisleID] : 0
```

The medoid costs `O(N^2)` per epoch (250 000 distance terms at `N = 500`, 4 million at `N = 2000`). It is chosen because it is deterministic, needs no tuning and cannot return a point inside a shelf, which a mean can. Rejected: weighted mean as the point (bimodal beliefs between two aisles put the dot in a shelf), highest-weight particle (noisy), kernel mode search (parameters). `aisleTop3` and `openAreaMass` as in EP-06 if the interface exposes them. `beaconsUsed` = `|H|`. `wasHeld` = false (the host applies the age-out rule of EP-04). Output is `nil` (no point) before the first epoch that contained a valid observation after init or reset.
Reachable-set restriction of EP-06 D7 is not used: the particle cloud already respects walking speed and walls, so the medoid cannot jump further than the cloud moves. Documented difference; if the benchmark shows implausible jumps it is revisited (Open Questions).

### D7 Scheduling, reset, calibrate, reconfigure

Same epoch rule as EP-06 D6 (`epochSeconds = 1.0`, taken from EP-06's config so both strategies update on the same schedule): observations are buffered; `estimate(at: t)` runs the update when `t - lastUpdate >= epochSeconds - 1e-9`, also for an epoch with no observation (silence is evidence, motion must advance); the first update after init or reset waits for the first epoch with at least one valid observation.
`reset()`: particles uniform over walkable cells (cell uniform, position uniform inside the cell), `o` uniform in [-24, +24], weights `1/N`, `lastUpdate` cleared, RNG state restarted from `config.seed` (so `reset()` gives a reproducible start; tests rely on it).
`calibrate(to:at:)`: snap the point to the nearest walkable cell centre (ties to the lower cell index) and draw all particles from `N(point, seedSigmaMeters)` (default 1.5 m, EP-06's value) with the D3 segment test from the snapped point (redraw up to `moveRetries`, then place at the cell centre), `o` uniform, weights `1/N`; returns the snapped point. Mirrors EP-06 D8 `reset(to:)`.
`reconfigure(_ context:)`: rebuild the model from the context (new beacon set or layout revision) and run `reset()` semantics but keep the RNG stream position (so a replay that reconfigures once stays deterministic). Particles are not migrated between layouts: a new layout means new walkable space.

### D8 Randomness and determinism

`ParticleRandom` is SplitMix64 (the same constants as `SplitMix64` in the test kit) with `nextUnit()` and Box-Muller `nextGaussian()` that caches nothing (one draw consumes exactly two `next()` calls) so that the draw count is easy to reason about. Seed: `ParticleFilterConfig.seed`, default constant `0x1D0_0F11` (any fixed value; stated in the code). Same seed and same observation sequence give bit-identical outputs on one platform and toolchain. Across platforms (Linux, macOS) libm results for `log`, `exp`, `cos` can differ in the last bits, which can flip one resampling index; cross-platform tests therefore assert properties and tolerances (statistics over a trace), never a golden trace. Benchmark baselines for this strategy are produced on the CI runner image as EP-09 D7 states.
The benchmark varies recordings (seeds of the simulator); the filter seed is fixed per strategy configuration and recorded in `configSha256`. A separate study (task 5.3) runs one recording with 10 filter seeds in a Swift test and prints the spread of the main metrics, so the stochastic part of the error is visible and is not mixed into the benchmark's confidence intervals unnoticed.

### D9 Parameters (all provisional, evidence class ASM = assumption)

| Parameter | Default | Class | Note |
|---|---|---|---|
| `particleCount` | 500 | ASM | range 100 ... 5000; cost and variance trade-off, set by task 5.2 measurements |
| `walkingSpeedMps` | 1.3 | ASM | same as EP-06 (comparability) |
| `maxSpeedMps` | 4.0 | ASM | bound on displacement per second; deliberately above `PoseFusionConfig.maxPlausibleSpeed` (2.5) so it truncates the Gaussian kernel only in its tail |
| `moveRetries` | 4 | ASM | |
| `segmentSampleMeters` | 0.25 | ASM | must stay below 1.0 (cell size); a test asserts it |
| `offsetWalkSigmaDB` | 0.3 | ASM | per update with `dt > 0`; EP-06 uses bin diffusion 0.002 per epoch, which is not comparable; revisit after the first run |
| `essThreshold` | 0.5 | LIT/ASM | common choice for adaptive resampling |
| `roughenSigmaMeters`, `roughenOffsetSigmaDB` | 0.2, 0.3 | ASM | |
| `injectionFraction` | 0.02 | ASM | at least one particle |
| `seed` | fixed constant | n/a | |
| radio model, `confidenceRadius`, `seedSigma`, `epochSeconds` | EP-06 values | EP-06 | not duplicated |

Defaults are labelled provisional in code comments (`// provisional`) like the other config structs. Evidence classes follow `docs/engineering/research/beacon-signal/PARAMETERS.md`. No parameter was measured by the team. The reports of this change carry `parametersOrigin = .assumedDefaults` from the shared profile.

### D10 Performance and memory

Per update: `N * (|H| + |S|)` likelihood terms plus `O(N^2)` medoid plus `O(N)` motion and resampling. Memory: five `[Double]` of length `N` plus scratch of the same size (about 40 kB at `N = 500`), far below the grid filter's `O * cells` belief. The `ParticleFilterPerformanceTests` (XCTest `measure`, 1 000 updates of a replay trace, 40 beacons, `N` in 200, 500, 2000) print P50 and P95 per update on macOS CI as information. The binding measurement is Instruments on the oldest supported iPhone (Gerät task). Provisional budget, to be confirmed or changed by the measurement: P95 update at default `N` <= 10 ms; no claim before it. Reductions if exceeded, in order: skip the medoid for `N > 1000` by sub-sampling the 300 heaviest particles, `Float` storage, `epochSeconds = 1.5`.

### D11 Benchmark comparison and acceptance

Add strategy id `particleFilter` to `tools/sim-lab/benchmark/corpus.json` (strategy lists of the `smoke` and `scoring` suites) and an entry to `benchmark/estimator-defaults.json` (reference RSSI, exponent, shelf loss, device offset are EP-06's, listed with source file and symbol; the check `no-shared-parameters` must still pass). Run the `scoring` suite once with `trilateration`, `gridBayes` and `particleFilter` and commit the report next to the baseline report, labelled SIMULATED, containing: the four aisle shares together, P50 to P95, jump rate, failure rate, time to first fix, recovery time, calibration (aisle expected calibration error, spread coverage), runtime per update, paired differences `particleFilter - gridBayes` and `particleFilter - trilateration` with 95 % intervals, the filter-seed study. Acceptance for this change (all relative, nothing absolute): (a) the strategy runs the whole suite without exit code 3 and every output validates against the result schema; (b) the report exists and states, per scenario family, whether the paired difference to `gridBayes` is inside or outside the interval of zero; (c) the report states which of the two filters is better on the primary metric (wrong-aisle rate) and where, without a recommendation to switch. Whether to gate `particleFilter` in CI, keep it as an experimental strategy or remove it again is a team decision after reading the report (Mensch). The default stays `trilateration` (AD-2 amendment). Mismatch scenarios of EP-09 apply as they are; the circularity risk is the same as for `gridBayes`: shared model family between simulator and estimator (AD-2 amendment). The report says so.

## Data shapes

```text
ParticleFilterConfig { particleCount: Int = 500; walkingSpeedMps: Double = 1.3; maxSpeedMps: Double = 4.0; moveRetries: Int = 4
  segmentSampleMeters: Double = 0.25; offsetWalkSigmaDB: Double = 0.3; essThreshold: Double = 0.5
  roughenSigmaMeters: Double = 0.2; roughenOffsetSigmaDB: Double = 0.3; injectionFraction: Double = 0.02; seed: UInt64 }
ParticleSet { x: [Double]; y: [Double]; o: [Double]; w: [Double]; count: Int }       // structure of arrays
ParticleFilterDiagnostics { updates, resamples, degenerateResets, rejectedMoves, stayedInPlace, lastESS, droppedObservations }   // read by tests and the debug overlay of EP-06
```

## Error cases

- No beacons inside the grid or no walkable cell: `make` fails with a clear error (as EP-06 D1/3.5), the registry falls back to nothing silently; the host reports.
- Non-finite RSSI or outside the valid range: dropped and counted (same as EP-06).
- Weights collapse (sum zero or not finite): uniform reset of weights, counter incremented, no crash.
- `dt` negative or non-finite (clock jump): treated as 0, counted in diagnostics.
- A particle with no accepted move: stays; counter `stayedInPlace`.
- `particleCount` outside 100 ... 5000: rejected with an error.

## Risks / Trade-offs

- Particle depletion and tuning: mitigated by adaptive resampling, roughening, injection and staying in place at shelves; measured by `recoveryTime` and the seed study, not assumed.
- Same model family as the simulator: the result of the comparison says little about real accuracy (AD-2 amendment). The report is labelled simulated and states this.
- Cell-quantised shelf term: small bias near cell edges; quantified by task 5.4.
- Stochastic output: two runs with different seeds differ; the seed study makes the spread visible; replays are reproducible with a fixed seed.
- Duplicate effort: the strategy duplicates the purpose of `gridBayes` unless the benchmark shows a difference; the cost is bounded (about 600 lines, one strategy behind a flag) and it can be removed by deleting the folder and one registry case.
- Cross-platform float differences can change resampling: tests use tolerances and properties on cross-platform runs.
- Dependency on three unmerged changes (EP-05, EP-06, EP-02 adoption): task 0 checks and stops; names are read from merged code.

## Migration Plan

Add-only: new files, one registry case, one config struct, two benchmark entries. Default strategy unchanged, no user-visible change. Rollout: DEBUG selection and replay, then the scored report, then the team decision. Rollback: remove the registry case and the folder; benchmark entries removed with them; nothing is stored.

## Test Strategy

- Linux cloud (after EP-01, EP-02, EP-05, EP-06): `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test`; tests `ParticleFilterMotionTests`, `ParticleFilterLikelihoodTests`, `ParticleFilterResamplingTests`, `ParticleFilterOutputTests`, `ParticleFilterDeterminismTests`, `ParticleFilterSchedulerTests`, `ParticleFilterConsistencyTests` (agreement with `gridBayes`, informational print plus relative sanity bound); `indooro-replay --strategy particleFilter` twice with identical output; `cd tools/sim-lab && python3 -I -m unittest discover` after the benchmark entries; benchmark run for the report.
- macOS/Xcode: app target builds with the new registry case; performance test information values.
- Device: Instruments measurement, optional real recordings through replay once they exist (field gate belongs to `establish-pilot-field-measurement`).

## Definition of Done

- Every requirement of `particle-filter-position-estimator` has a named passing test or a tagged local task.
- Strategy selectable in DEBUG and by `indooro-replay`; a test asserts the default is `trilateration`.
- Scored comparison report committed, labelled simulated, with the paired differences and the seed study.
- Device measurement done and documented, or listed as open (no budget claim without it).
- `npx -y @fission-ai/openspec@1.3.1 validate add-particle-filter-position-estimator --strict` passes.

## Open Questions

- (Mensch: Team-Entscheid) AD-2 states the particle filter is "not built now" and the research note says it is "only worth it if A shows aisle confusion that motion cues fix". The queue (owner decision of 2026-12-05) asks for it as a candidate. Confirm that building it before the first scored `gridBayes` report is wanted, or hold the start until EP-09 has produced that report (the dependency order already puts EP-06 first). Non-blocking for the plan; the routine does not decide it.
- Whether the weighted medoid should be restricted by a reachable set like EP-06 D7 if the benchmark shows implausible jumps. Revisit after the first run.
- Whether the filter seed should be passed through `indooro-replay` as an option (needs an EP-05 CLI change) or stay a configuration constant plus the Swift seed study. This change uses the second; a CLI option is a later small change if wanted.
- Beacon antenna point: follows EP-06's decision (`BeaconCatalog.anchors` points); a 0.5 m shift matters for particles as much as for cells.
- Whether `offsetWalkSigmaDB` should be tied to EP-06's `offsetDiffusion` once both have run on the same recordings. Data needed.
