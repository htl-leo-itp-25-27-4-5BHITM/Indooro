## Context

Verified code facts (branch base `eng/integration`, `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`, module `IndooroNavigation`; the package already builds the core on Linux through the `coreOnly` switch in `Package.swift`):

- `PositioningPipeline.solve(...)` (`PositioningPipeline.swift`) runs solver, then `PoseFusionService.update` (EMA plus jump gate in Euclidean distance), then `projector.project(estimate.point)` with `WalkableProjector`, and returns `PositioningTick.projectedPoint`. `calibrate(to:at:)` projects the manual point with the same projector and resets the estimator.
- `WalkableProjector.project` calls `IndoorGraph.nearestProjection(for:floor:maxDistance:)`: the nearest point on any graph edge, ties to the smaller edge id. No history.
- `IndoorGraph` (`IndoorGraph.swift`) is built by `IndoorGraphBuilder.fromLayout`: one node per walkable 1 m cell (id `y * gridWidth + x`, point = cell centre `(x + 0.5, y + 0.5)`), edges of length 1.0 between right and down neighbours, no diagonals, no edge through a blocked cell. Edge projections carry `edgeID`, `projectedPoint`, `distanceToPoint`, `alongEdgeDistance`, `edgeLength`. Helpers used here: `candidateEdges(near:floor:within:)` (scans all edges, O(E)), `edge(id:)`, `node(id:)`, `distances(fromNodeID:)` (Dijkstra without cut-off, ties by node id), `project(point:onto:)`.
- `ReplayMetrics` and `ReplayTick` (`NavigationReplay.swift`) count `projectedJumps` against the estimator gate and report `maxProjectedStepMeters`. `Replay.tick` calls `pipeline.tick`, then `core.tickUpdated(projected:...)`.
- Test material: `IndooroNavigationTestKit` (`TestLayouts.demoSupermarket`, `TestLayouts.demoGraph`, `SyntheticWalk` with `noiseSigmaMeters`, `outlierProbability`, `dropoutProbability`, `seed`, `SplitMix64`). The demo layout (`Resources/layout-demosupermarkt.json`) is 40 x 60; the shelf "Käse & Wurst" is `x 29, y 56, width 9, height 3`.
- `PositioningTick` has no spread and no aisle. `add-positioning-strategy-interface` (EP-05) wraps the pipeline as strategy `trilateration` and adds `PositionEstimate.spreadMeters` (nil for `trilateration`).

## Goals / Non-Goals

Goals:

- A position stage that always returns a point on the walkable graph, never moves along a path that the customer could not have walked in the elapsed time unless evidence is confirmed, and does not flip between two candidates on noise (hysteresis).
- Default off, flag-off behaviour bit-identical to today (golden traces and existing tests unchanged).
- Deterministic and pure: no randomness, no wall clock, no dictionary-order dependence. Same inputs give the same outputs on macOS and Linux (tolerance policy of the repository for floats).
- Measurable: a replay metric for steps that pass through blocked cells, so "no jumps through shelves" is a test, not a claim.

Non-goals: see "Not in this change" in `proposal.md`. In particular no accuracy number is promised or claimed and no default is switched.

## Decisions

### D1. Where the stage sits and why a stage and not a strategy

The matcher replaces only the last step of the pipeline (`projector.project(estimate.point)`) when `config.mapMatching.enabled`. The input is the smoothed estimate, not the strategy output, because the pipeline's output is already projected: projecting a projected point throws away how close the raw estimate was to each candidate, and that distance is the evidence the matcher needs.

Alternatives:

1. Decorator strategy `MapMatchingStrategy` wrapping any `PositionEstimating`. Rejected for `trilateration`: it only sees the already projected `point` (see above). It remains possible for a strategy that outputs unprojected points; open question 3.
2. Put the logic inside `WalkableProjector`. Rejected: that type's contract is "history-free" and is tested as such (`WalkableProjectorTests`). It stays the flag-off path.
3. Viterbi over a sliding window. Rejected for now: needs a fixed lag (position shown later than measured), more state and more tuning for a 1 Hz noisy input; the one-step rule below already gives the two properties required (reachability and hysteresis). Revisit with real recordings.

Seam: an internal protocol `WalkableProjecting` with `project(_ point: SIMD2<Float>, at time: TimeInterval, spreadMeters: Float?) -> IndoorEdgeProjection?` and `reset(to: IndoorEdgeProjection?)`. `WalkableProjector` conforms (ignores time and spread), `MapMatcher` conforms. The pipeline holds one of them, chosen at init from the config. `PositioningTick` gets `public let mapMatch: MapMatchStatus?` (nil when disabled).

### D1a. Relation to the earlier `MapMatcher` and to the current requirement

`stabilize-ios-navigation-pipeline` (design D4) replaced an earlier history-based `MapMatcher` (route bias, heading term, scores) by the history-free `WalkableProjector`, because continuity belongs to the estimator. The legacy iOS target `swift/indooro-/indooroApp/Utilities/MapMatcher.swift` still holds that old type; it is a different module and is not touched, but the name `MapMatcher` must not be imported next to it (the new type lives in `IndooroNavigation`). The new stage differs: no heading, no route knowledge, no scores; only graph reachability in elapsed time, a switch margin and a confirmed relocation, and it is off by default. While the flag is on, the scenario "Aisle change through a shelf" of the requirement "Projected position is history-free and unbiased" does not hold in its literal form (the projection reaches aisle B after the relocation confirmation, not as soon as B is nearest). That requirement is not in `openspec/specs/` yet, so there is nothing to MODIFY; the follow-up change named in `proposal.md` handles it before any default switch.

### D2. Data shapes

```swift
public struct MapMatchingConfig: Sendable {
    public var enabled = false                    // flag, default OFF
    var candidateRadiusMeters: Float = 3.0        // provisional
    var observationSigmaMeters: Float = 1.5       // provisional
    var maxSpeedMetersPerSecond: Float = 2.5      // provisional (same value as PoseFusionConfig.maxPlausibleSpeed)
    var transitionMarginMeters: Float = 1.5       // provisional
    var switchMargin: Float = 2.0                 // provisional (unitless cost)
    var relocateConfirmations: Int = 3            // provisional
    var relocateClusterRadiusMeters: Float = 1.275 // provisional (same value as PoseFusionConfig.jumpClusterRadius)
}
public enum MapMatchStatus: Equatable, Sendable { case free, held, relocated }
```

`MapMatcher` state: `location: IndoorEdgeProjection?` (edge, point, along), `locationTime: TimeInterval?`, `voteAnchor: SIMD2<Float>?`, `voteCount: Int`. Output: `IndoorEdgeProjection` (the same type the projector returns, so `PositioningPipeline` changes only where it calls `project`) plus `status` and the matcher keeps `lastStatus`.

`distanceToPoint` of the returned projection is the distance from the estimate to the matched point, as in `nearestProjection`.

### D3. Algorithm per call `project(p, at t, spreadMeters s)`

1. If `p` is not finite: return nil, state unchanged.
2. `global = graph.nearestProjection(for: p)`. If nil (empty graph): return nil.
3. If `location == nil` (first call or after reset): `location = global`, `locationTime = t`, status `free`, return it.
4. Allowance `A = maxSpeed * max(0, t - locationTime) + transitionMargin`. The time since the last accepted location grows while the matcher holds (same idea as `PoseFusionService`, which uses the time since the last accepted point).
5. Reach: `reach = graph.distances(from: [(location.edge.from, along), (location.edge.to, edgeLength - along)], maxCost: A)` (new bounded helper, D6). Graph distance from the location to a projection `q` on edge `e`: if `e == location.edge`: `abs(q.along - location.along)`; else `min(reach[e.from] + q.along, reach[e.to] + (q.edgeLength - q.along))`, infinite when absent. `q` is reachable iff that distance is `<= A`.
6. Candidates: `R = max(candidateRadiusMeters, s ?? 0)`; the edges of `graph.candidateEdges(near: p, within: R)`, each projected with `graph.project(point: p, onto:)`, sorted by edge id. `best reachable r` = the reachable candidate with the smallest `distanceToPoint`; ties (difference <= 1e-5) go to the smaller edge id.
7. `sigma = max(observationSigmaMeters, s ?? 0)`. If `global` is reachable: set `location = global`, `locationTime = t`, clear the votes, status `free`, return it. (When the nearest point is reachable the stage equals the memoryless projection except for the time limit; this keeps ordinary walking identical to today.)
8. Otherwise `global` is not reachable. `advantage = (r.distance^2 - global.distance^2) / sigma^2` if `r` exists, else `+infinity`.
   - If `advantage <= switchMargin` (the unreachable nearest point is not clearly better than the reachable one): clear the votes, `location = r`, `locationTime = t`, status `free`, return `r`.
   - Else vote for `global`: if `voteAnchor` exists and `|global.point - voteAnchor| <= relocateClusterRadiusMeters` then `voteCount += 1` else `voteAnchor = global.point`, `voteCount = 1`.
   - If `voteCount >= relocateConfirmations`: `location = global`, `locationTime = t`, clear votes, status `relocated`, return `global`.
   - Else if `r` exists: `location = r`, `locationTime = t`, status `free`, return `r` (the reachable point moves with the estimate but never leaves the reachable region).
   - Else status `held`, return the previous `location` unchanged, `locationTime` unchanged (allowance keeps growing).

`reset(to:)` sets `location` (or nil), `locationTime = nil`, clears votes. It is called by `PositioningPipeline.calibrate` (with the effective manual point), `clearSolverSeed`, and on layout rebuild (a new pipeline is created, so the state is new). When EP-04 is merged, `PositionDisplay.unknown` also resets it.

Why the invariant holds: every returned point except `relocated` and the first one is reachable from the previous location along the graph within `A`. Edges never cross blocked cells, so a reachable move cannot cross a shelf; a step through a shelf between two aisles has a graph distance of at least the way around the block and is rejected until it is confirmed as a relocation.

### D4. Hysteresis and confirmation

Two mechanisms, both with named provisional values:

- `switchMargin` (cost units of squared distance divided by `sigma^2`): an unreachable but nearer candidate does not start a relocation unless it is clearly better. With `sigma = 1.5 m` and `switchMargin = 2.0`, an estimate exactly on a shelf midline (2.0 m from both aisles) gives advantage 0, stays; an estimate at `y = 58.4` (1.1 m from the lower aisle row, 2.9 m from the upper, so the upper row is still inside the candidate radius 3.0) gives `(8.41 - 1.21) / 2.25 = 3.2`, votes. An estimate at `y = 58.8` would leave the upper row outside the candidate radius, so no reachable candidate exists and the tick is `held`.
- `relocateConfirmations` consecutive votes within `relocateClusterRadiusMeters` before a relocation (with a tick about every 0.35 s this is about 1 s; provisional). A vote sequence is broken by any tick that clears the votes (step 7 or the first branch of step 8) or by a vote outside the cluster radius.

Rationale: reachability handles the jump (the physical constraint); the margin handles flapping near equal distances (noise); the confirmation handles a real relocation (dropout, wrong first fix, manual carry) without a permanent hold.

### D5. Parameters are provisional, with a tuning rule

All values above are placeholders without evidence. Tuning rule (documented in `TESTING.md`): run `NavigationReplay` (or `indooro-replay --map-matching on`) over real iPhone recordings and simulated recordings (labelled by origin), compare `projectedShelfCrossings`, `mapMatchHeldTicks`, `mapMatchRelocations`, `projectedJumps` and the existing lag metrics with the flag on and off, and change a value only with a note in the PR that names the recordings. `maxSpeedMetersPerSecond` and `relocateClusterRadiusMeters` deliberately repeat the estimator's values; if the estimator changes, the numbers are reviewed together (open question 5).

### D6. Graph helper

`IndoorGraph.distances(from sources: [(nodeID: Int, cost: Float)], maxCost: Float) -> [Int: Float]`: Dijkstra with the same heap and tie-break (cost, then node id) as `distances(fromNodeID:)`, multi-source with initial costs, never expands a node whose cost exceeds `maxCost`. The existing `distances(fromNodeID:)` stays unchanged (it feeds tour planning). With `maxCost` about 2.4 m on a 1 m lattice a call touches fewer than about 40 nodes. The O(E) scan in `candidateEdges` is existing behaviour and also used by the projector today; it is not changed (open question 6).

### D7. Which strategies use it

The pipeline path of `trilateration` only. `gridBayes` (EP-06) outputs a walkable cell centre chosen by its own constrained state; running a second history-based stage on it would add lag without a defined benefit. A strategy that wants the stage later passes its unprojected estimate through the same `MapMatcher` type; the seam of D1 allows it, nothing is built now.

### D8. Metrics

- `projectedShelfCrossings`: for consecutive projected positions `a -> b` of the replay (not across a `calibrate` event, same exclusion as `projectedJumps`), sample the segment every 0.25 m including both ends; the step counts once if any sample lies in a cell inside the grid for which `graph.node(id: y * gridWidth + x)` is nil (a blocked or non-walkable cell). The metric is computed from positions only, so it is comparable between flag off and on. The matcher's `relocated` steps are expected to show up here; tests assert zero outside relocated ticks.
- `mapMatchHeldTicks`, `mapMatchRelocations`: counts of statuses `held` and `relocated` (0 when disabled).
- All three are diagnostic fields: not part of `ReplayMetrics` equality (like `routeBuildCount`) and not part of the golden metric line of EP-05, so existing goldens stay valid without re-recording. Tests read them directly.

### D9. Error cases

Non-finite estimate: nil, state unchanged. Graph without nodes: nil. Location edge no longer present (layout changed without rebuilding the pipeline): treated as `location == nil` (first-call branch). Time going backwards (`t < locationTime`): `dt = 0`, allowance is the margin. Estimate far from every walkable edge (more than `R`): `global` still exists (unbounded nearest), candidates may be empty, so the case is decided by D3 step 7 or 8.

## Risks / Trade-offs

- A wrong first fix pins the matcher to a wrong region until a confirmed relocation (about `relocateConfirmations` ticks, only when the nearest point is clearly better). Same wrongness as today, plus a short delay. Mitigation: the confirmation count is small and measured by replay.
- Too small `maxSpeed` produces many held ticks; too large makes the stage equal to the memoryless projection. Both visible in the metrics. No default is chosen here.
- Relocation is a jump (possibly through a shelf). It is counted and flagged, not hidden. A glide along the shortest path would avoid the visual jump at the cost of lag (open question 2).
- The matcher cannot fix a good-looking wrong aisle: if the estimator itself moves consistently into the wrong aisle through reachable cells, the output follows. That is the job of the estimator (EP-06) and of aisle evidence (EP-07).
- `IndoorGraph` semantics change under EP-02 (anchors do not block, outline). The matcher uses whatever graph it is given; tests build their graph through `TestLayouts.demoGraph`, so they follow.
- Float differences between macOS and Linux can change a tie in rare cases; tie tolerance 1e-5 and the repository's tolerance policy apply; the scenario tests assert structure (counts, on-graph, reachable), not coordinates.

## Migration

None. The flag is off. Switching the default is a later change with benchmark evidence on the real Swift code and real iPhone recordings (AD-2).

## Open questions for the team

1. Should the stage ever become the default for `trilateration`, and which evidence decides it (recordings, shelf-crossing and jump rates)?
2. After a confirmed relocation: jump (this change) or glide along the shortest graph path at a capped speed? A glide trades the visual jump for lag.
3. Should a strategy other than `trilateration` (weighted centroid, particle filter, PDR fusion) run through the same matcher, and as a decorator or inside the strategy?
4. Spread for `trilateration`: EP-07 derives it from the solver residual; this change accepts an optional spread and ignores it when nil. Who wires it once EP-07 exists?
5. One shared speed and cluster-radius value for estimator gate and matcher, or independent ones?
6. Is the O(E) `candidateEdges` scan acceptable for large stores (100 x 100 grids), or does a cell index belong in a separate performance change?
7. Name and place of the app switch (Info.plist key, DEBUG environment variable), to be aligned with the key naming of `add-positioning-strategy-interface`.
