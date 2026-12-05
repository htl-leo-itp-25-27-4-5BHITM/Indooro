## Context

Verified against the worktree (base: `eng/integration` at planning time). EP-05 and EP-27 are written in parallel and are read as plans; names from EP-05 are adapted in task 0.3. Paths are relative to `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/` unless stated. `Nav` = `Sources/IndooroNavigation`.

| Item | Where | Fact |
|---|---|---|
| Motion in the pipeline | `Nav/PositioningPipeline.swift` l.96-105, 137, 180 | `recordStep`, `recordHeading` return unless `config.motion.motionAided`; `motionAid(at:)` builds `MotionAid` (damping when standing, displacement along the nearest graph edge). Inside the trilateration pipeline only. |
| Motion tracker | `Nav/MotionTracker.swift` (internal) | cumulative step counter with base reset, `isStanding(at:)` after `standingAfterSeconds`, `consumeNewSteps()`, `recordHeading` accepts accuracy 0...`headingMaxAccuracyDegrees` (25), converts compass degrees to a map direction (`mapHeading = remainder(pi - bearing, 2 pi)`, vector `(sin, cos)`), `headingDirection(at:)` fresh within `headingMaxAgeSeconds` (2.0). |
| Motion config | `Nav/StabilizedNavigationConfig.swift` `MotionConfig` (internal) | `motionAided` false, `standingAfterSeconds` 1.5, `stepLengthMeters` 0.7, `headingToleranceRadians` pi/3, `headingMaxAccuracyDegrees` 25, `headingMaxAgeSeconds` 2.0; all `provisional`. |
| Graph | `Nav/IndoorGraph.swift` | `IndoorGraphBuilder.fromLayout(gridWidth:gridHeight:elements:)` builds a 4-neighbour grid: node id `y * gridWidth + x` at `(x + 0.5, y + 0.5)`, edge polyline of two points, length 1 m. Internal API used here: `nearestProjection(for:)`, `edge(id:)`, `node(id:)`, `neighborPoints(of:)`; `WalkableProjector.project(_:)`. |
| Sensor protocols | `Sources/IndooroPositioning/{MotionProvider,HeadingProvider}.swift` | `MotionProvider.steps()` (`StepSample`: cumulative steps, timestamp), `HeadingProvider.headings()` (`HeadingSample`: degrees 0 = north clockwise, accuracy, timestamp). Apple wrappers `CoreMotionStepProvider`, `CoreLocationHeadingProvider`. These targets are not in the Linux build (`coreOnly` in `Package.swift`). The Linux-portable input is the value type `MotionObservation` of EP-05 (steps and heading), so the sensor input "as protocol" is already given by `MotionProvider` and `HeadingProvider` on the device side and by `MotionObservation` in the core. This change adds no new sensor protocol. |
| Recording | `Nav/NavigationReplay.swift` l.263-292, 553-560, 678-681 | `StepRecord(t, steps, distance, source)` and `HeadingRecord(t, degrees, accuracy, source)` exist; the replay removes `step` and `heading` lines unless `config.motion.motionAided`. `NavigationRecorder` (app) writes both line types. |
| App | `indooroApp/Managers/BeaconManager.swift` | The recorder gets heading (l.2354); nothing feeds steps or heading into a positioning object. EP-05 task 6 rewires the app to the strategy; feeding `MotionObservation` live is a local task here. |
| Test kit | `Sources/IndooroNavigationTestKit/` | `SyntheticWalk` (polyline, speed, tick, noise, seed), `SyntheticRecording` (measurement lines, no step or heading lines), `TestLayouts.demoSupermarket`, `assertClose`. EP-27 adds simulated step and heading streams (soft dependency). |

## Goals / Non-Goals

Goals
- A second, independent candidate that uses the sensors already on the phone: follows a walker between BLE fixes, stays still when standing, survives short beacon outages, never walks through shelves, reports a spread.
- Pure and deterministic: no CoreMotion types in the core; Linux tests with scripted inputs.
- Composable: wraps any registered BLE strategy, so the same fusion can later sit on `gridBayes`.

Non-Goals
- No claim about real accuracy. All constants are provisional; acceptance is relative to `trilateration` on benchmark and recordings (AD-2).
- No default switch, no navigation decision on the output (AD-3), no aisle posterior (EP-06, EP-07), no map matching with hysteresis (EP-32), no step length learning, no sensor processing below CoreMotion's step count and CoreLocation's heading, no floor change.
- No edit of the trilateration pipeline or the `motionAided` flag (`improve-positioning-with-motion`).

## Decisions

### D1 Wrapper over an inner BLE strategy (alternative: own BLE processing)
`PDRFusionStrategy: PositionEstimating` holds `inner: any PositionEstimating`. `observe(BeaconObservation)` forwards; `observe(MotionObservation)` feeds the own `MotionTracker` only. `estimate(at:)` calls `inner.estimate(at:)`, then predicts, then corrects. `calibrate`, `reconfigure`, `reset` forward to the inner strategy and reset the own state. `beaconReadings(at:)` forwards.
Rejected: duplicating BLE solving inside the fusion (second copy of `PositioningPipeline`; breaks AD-2 separation); a separate "fusion layer" outside the interface (the replay and the benchmark could not select it by id).
Registry id `pdrFusion`, label "PDR-Fusion". The registry builds the inner strategy from `PDRFusionConfig.innerStrategy` (default `.trilateration`). Whether composite ids such as `pdrFusion+gridBayes` are also exposed is an open question (Q2); the config field makes it possible without a new class.

### D2 Which inner output is the measurement
Measurement `z = inner.rawPoint ?? inner.point`. Reason: `point` of `trilateration` is already EMA-smoothed and jump-gated; fusing it again would add lag and double-count information. `rawPoint` is the solver output before smoothing. For `gridBayes` (EP-06) `rawPoint` may be nil; then `point` is used and its `spreadMeters` already describes its uncertainty. Held estimates (`wasHeld`) and estimates without point are skipped.
Measurement variance: `r = spreadMeters^2` when the inner estimate has a spread; otherwise `r = (bleSigmaMeters / max(confidence, confidenceFloor))^2`, so confidence 1 gives 6.25, 0.5 gives 25, anything at or below 0.2 gives 156.25. The mapping is an assumption (the inner confidence is not tied to error, AD-2); it is a config value to be tuned only with benchmark and recordings.
Rate: BLE ranging arrives about once per second and successive inner solutions are correlated, so at most one correction per `bleUpdateIntervalSeconds` (1.0) is applied. Without this, a 0.35 s tick would count the same information three times and the variance would collapse.

### D3 State and variance model
State `(p, v)`: `p` on the walkable graph, `v` scalar variance in m^2 (isotropic). Alternatives: a full 2x2 covariance (more code, no benefit while the heading error is folded into `v`), edge-parametrised state (distance along an edge; precise but the BLE correction would need projection anyway). Chosen: point plus scalar.
Prediction per tick, in order:
1. `n = tracker.consumeNewSteps()`; `standing = tracker.isStanding(at:) == true`.
2. If `n > 0`: `d = n * stepLengthMeters`; with a valid heading `h`, `GraphAdvance.advance(...)` returns end point and travelled `t`; `p` = end point (projected); `v += t^2 (sigmaLen^2 + sin^2(max(a, floor)))` and `v += (d - t)^2` for the unmoved part. Without a valid heading: `p` unchanged, `v += d^2`.
3. If `standing`: `v += qStanding * dt`.
4. If the tracker has never seen steps: `v += (fallbackSpeed * dt)^2`.
`dt` is clamped to [0, 5] s so that a replay gap does not explode the variance in one step (the variance still grows by later ticks).
Why a heading error floor of 8 degrees: iPhone compass accuracy values in an indoor environment with steel shelves vary widely; the tracker already rejects values above 25 degrees. The floor is an assumption.

### D4 Graph advance (pure function)
`GraphAdvance.advance(graph:from:heading:distance:toleranceRadians:) -> (point, travelled)`.
1. `proj = graph.nearestProjection(for: from)`; no projection: return `(from, 0)`.
2. Edge tangent from the edge polyline (from to to). Direction sign by the larger dot product with `heading`; require `cos >= cos(tolerance)`, else `(proj.projectedPoint, 0)`.
3. Walk the polyline segments; when the end node is reached with distance left, take outgoing edges except the reverse of the last one; choose the largest dot with the heading, require the cosine bound; ties by smaller neighbour node id, then smaller edge id. Stop at the node when none qualifies or after 64 edges.
4. Return end point and travelled length.
On the 4-neighbour grid only axis directions exist, so a heading is quantised to the nearest of four directions when within 60 degrees; at 45 degrees both qualify and the tie-break decides. This is a coarse model: real aisles are mostly axis aligned (rotated shelves excepted). A finer walkable surface (continuous movement inside a corridor cell, cross-aisle freedom of 0.5 m) is a later refinement if recordings show lateral drift (Q4).
Deterministic: all comparisons on `Float`, fixed iteration order, explicit tie-breaks.

### D5 Correction (Kalman with gate)
`K = v / (v + r)`, `p' = project(p + K (z - p))`, `v' = max((1 - K) v, minVariance)`. Gate on `m = |z - p| / sqrt(v + r) <= 3` (a plain 3-sigma rule on the distance; no probability claim, because the variance is a model assumption). Outlier handling copies the idea of the jump gate in `PoseFusionService` (a cluster of consistent far measurements wins after N confirmations) so that a wrong dead-reckoned position cannot persist: three outliers within 2 m of their running mean re-initialise the state. The numbers are provisional.
Rejected: a particle filter on the graph (EP-31 owns that); fixed-weight complementary filter (cannot express "trust steps more right after a good fix" and gives no spread).

### D6 Outputs and the honest limit
`spreadMeters = sqrt(v)`; `confidence = clamp(1 - spread / 6, 0, 1)` (6 m is an assumption: at that spread the position says little about the aisle). At `v > 36` the strategy reports no position instead of a drifting one (AD-3: a wrong confident dot is the worst failure). Dead reckoning with a valid heading adds about 0.037 m^2 per metre walked (0.0258 per 0.7 m step, for single-step ticks) and with no heading `d^2` per tick (0.49 per step), so the limit is reached after roughly a minute of walking without a valid heading and only after several hundred metres with a good heading; the exact time follows from the constants and is measured by a test, not promised.

### D7 Replay: motion lines for a strategy that consumes them
The replay filter `case .step, .heading: return config.motion.motionAided` is extended to `... || strategy.consumesMotion`. `consumesMotion` is a defaulted member (false) that EP-05's protocol gains in a protocol extension, or, if EP-05 is merged without it, an equivalent capability check named in task 0.3 (for example a registry attribute). The requirement is stated in this capability because EP-05's spec is not yet in `openspec/specs/` and a MODIFIED requirement would have to copy text that does not exist. Golden traces of `trilateration` stay equal because its `consumesMotion` is false and `motionAided` stays false.
Risk: `NavigationReplay.swift` is shared with EP-01, EP-03, EP-04, EP-05, EP-07. The edit is one condition; task 3.3 runs the EP-05 golden tests unchanged.

### D8 Configuration
`PDRFusionConfig` (module-internal like `MotionConfig`, fields `provisional`): `innerStrategy`, `sigmaLen` 0.15, `headingSigmaFloorDegrees` 8, `standingVariancePerSecond` 0.01, `fallbackSpeedMps` 1.0, `bleSigmaMeters` 2.5, `confidenceFloor` 0.2, `bleUpdateIntervalSeconds` 1.0, `gateSigmas` 3, `outlierConfirmations` 3, `outlierClusterRadiusMeters` 2.0, `minVariance` 0.25, `maxVariance` 36, `calibrationVariance` 1.0, `confidenceSpreadMeters` 6. Step length, tolerance, standing time, heading limits are read from `MotionConfig` (single source). `StabilizedNavigationConfig` gets `var pdr = PDRFusionConfig()`.

### D9 Test approach without EP-27
Unit tests use a `ScriptedStrategy` (test double conforming to `PositionEstimating`, returns a prepared list of `PositionEstimate`) and `PDRTestStreams` (a test-local generator: steps at `speed / stepLength`, heading constant or with a seeded Gaussian error using `SeededRandom` of the test kit). An end-to-end test runs `SyntheticRecording` (measurement lines) merged with generated `step` and `heading` lines through the replay with `pdrFusion` over `trilateration`. When EP-27 is merged, one extra test replays an EP-27 recording and the benchmark comparison task starts. The test-local generator is deliberately simple and is not a noise model; the documented noise models belong to EP-27.

## Risks / Trade-offs

- Compass reliability indoors (steel shelves, refrigeration) can be far worse than the accuracy value says. Mitigation: heading gate from `MotionConfig`, variance growth with the reported accuracy, correction by BLE, and a device walk to look at real heading errors (task 7.1).
- Map orientation: the code assumes the layout y axis points to compass south (north = up), as `BeaconManager.mapHeadingRadians` does. A store whose plan is rotated against north gives a constant heading offset. Open question Q1; no field exists in the layout JSON.
- Step length is fixed at 0.7 m (provisional); real strides differ by person (15 % or more). The variance term `sigmaLen` accepts this; BLE corrections absorb the rest.
- The grid graph quantises headings to four directions; diagonal walks through open areas move along an axis. Accepted for now; effect visible in the replay metrics.
- Variance too small gives a stubborn estimate, too large gives plain BLE. All constants are config values and provisional; no tuning on simulated data is claimed as evidence.
- Double counting of BLE information is avoided by the update rate and by using `rawPoint`; the benchmark (EP-09) shows if it still happens.
- Shared files (`StabilizedNavigationConfig.swift`, registry, `NavigationReplay.swift`): conflicts are small; start after EP-05 is merged and merge `eng/integration` before pushing.

## Migration Plan

1. After EP-05 is merged: add types, tests first, then the strategy, registry entry, replay condition.
2. Selectable only in DEBUG and by `indooro-replay`; no app default changes. Rollback: remove the registry entry; nothing is persisted.
3. App feeding of live motion (`BeaconManager`) is a separate local PR after the core PR.

## Open Questions (for the team, not decided here)

- Q1 North orientation: may a layout be rotated against north? If yes, where is the offset stored (layout JSON field, store profile) and who measures it? Until answered the offset is 0.
- Q2 Should composite strategy ids (`pdrFusion` on `gridBayes`) be exposed in the registry, or only the config field?
- Q3 Acceptance rule: the thresholds for "lower standing jitter, no higher wrong-aisle rate" need a team-confirmed margin (same family as `POSITIONING_DECISION.md`).
- Q4 Is a finer walkable surface than the 1 m grid graph needed for lateral movement inside corridors?
- Q5 Does the app already have the Motion usage description (`NSMotionUsageDescription`) for the pedometer in the shipped build, and is the pedometer allowed in the pilot privacy statement? (check by a human; the recorder already uses `CMPedometer`).

## Test Strategy

- Cloud (Linux, after EP-01 and EP-05): `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test --filter 'GraphAdvanceTests|PDRFusion'`, then the full `swift test`; `npx -y @fission-ai/openspec@1.3.1 validate add-pdr-fusion-strategy --strict`.
- Replay: `swift run indooro-replay --strategy pdrFusion ...` twice on a fixture; outputs equal.
- Local `(Lokal: macOS/Xcode)`: macOS suites, live feeding in `BeaconManager`.
- Device `(Gerät: iPhone + Beacons)`: one recorded walk with step and heading lines; read the heading error and step length by eye against truth markers, replay with both strategies.
- Human `(Mensch: Team)`: Q1, Q3.

## Definition of Done

- Strategy, config, graph advance, registry entry, replay condition and tests merged; EP-05 golden traces unchanged; full IndooroKit tests green on Linux.
- Replay of a synthetic recording with `pdrFusion` is deterministic and shows lower standing jitter than `trilateration` in the test fixture (a property test, not an accuracy claim).
- Open `(Lokal)`, `(Gerät)` and `(Mensch)` tasks listed in the PR; the change is not archived while they are open.
