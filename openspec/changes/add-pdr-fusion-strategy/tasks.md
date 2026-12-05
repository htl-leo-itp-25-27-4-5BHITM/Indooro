## 0. Preconditions

- [ ] 0.1 Check merged dependencies in `eng/integration`: `git log --oneline origin/eng/integration | grep -i "strategy\|linux"`; `ls swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation | grep -i "PositionEstimating\|TrilaterationStrategy\|PositioningStrategyRegistry"` must list the EP-05 files. EP-05 missing: stop and report; do not copy its code.
- [ ] 0.2 Baseline: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test` is green on Linux. Write the test count into the PR.
- [ ] 0.3 Read the merged EP-05 code and write the real names into the PR description: protocol and `MotionObservation` cases, `PositionEstimate` fields, the registry or factory (how a strategy with an inner strategy is built), the way the strategy id is resolved (`PositioningStrategyID.resolve`), the way `NavigationReplay` selects a strategy, and whether the protocol has a capability member for "consumes motion" (design D7). Adapt this change's names to them; do not rename EP-05's.
- [ ] 0.4 Check whether EP-27 `add-motion-simulation-for-pdr` is merged (`ls openspec/changes | grep motion-simulation`, `git log --oneline origin/eng/integration | grep -i motion`). Not merged: skip tasks 6.x, keep the rest.
- [ ] 0.5 Re-verify the facts of `design.md` Context against the code: `MotionTracker` API (`recordStep`, `isStanding`, `consumeNewSteps`, `recordHeading`, `headingDirection`), `MotionConfig` defaults, `IndoorGraph.nearestProjection`, `edge(id:)`, `node(id:)`, `IndoorGraphBuilder.fromLayout` node numbering. Differences go into the PR and into `design.md` as a commit `docs(openspec): ...`.

## 1. Graph advance (tests first)

- [ ] 1.1 Create `Tests/IndooroNavigationTests/GraphAdvanceTests.swift` with the spec scenarios: straight advance on a free 12 x 3 grid (expects (4.6, 1.5), travelled 2.1), blocked cell (3.5, 1.5), corridor 12 x 1 with heading up (no move), tie at a junction (east neighbour, two runs equal), turn at a corner (heading 45 degrees off, within tolerance, takes the bend), dead end, start point off the graph (projected first), 64-edge limit, zero distance, non-finite heading returns unchanged. Build graphs with `IndoorGraphBuilder.fromLayout(gridWidth:gridHeight:elements:)`.
- [ ] 1.2 Create `Sources/IndooroNavigation/PDR/GraphAdvance.swift` per design D4: `enum GraphAdvance { static func advance(graph: IndoorGraph, from: SIMD2<Float>, heading: SIMD2<Float>, distance: Float, toleranceRadians: Float) -> (point: SIMD2<Float>, travelled: Float) }`. Imports: Foundation, `IndooroModels`; `simd` under `#if canImport(simd)`.
- [ ] 1.3 Run `swift test --filter GraphAdvanceTests` (all green, list the command and result in the PR).

## 2. Configuration and test helpers

- [ ] 2.1 Create `Sources/IndooroNavigation/PDR/PDRFusionConfig.swift` with the fields and defaults of design D8, each commented `provisional`, and add `var pdr = PDRFusionConfig()` to `StabilizedNavigationConfig` (`Sources/IndooroNavigation/StabilizedNavigationConfig.swift`). Test `Tests/IndooroNavigationTests/PDRFusionConfigTests.swift`: defaults equal the table in design D8; `PositioningStrategyID.resolve` with no input still returns `trilateration` (and `pdrFusion` is not the default anywhere).
- [ ] 2.2 Create `Tests/IndooroNavigationTests/PDRTestStreams.swift`: `ScriptedStrategy` (a `PositionEstimating` double that returns a prepared array of `PositionEstimate` and records every observation it receives) and `PDRTestStreams` (step lines at `speed / 0.7` steps per second, heading lines every 0.5 s with constant or seeded Gaussian error via `SeededRandom` from `IndooroNavigationTestKit`, output as `MotionObservation` and as `StepRecord`/`HeadingRecord`). Document in a header comment that this is a test-local generator and not a sensor noise model (EP-27 owns that).

## 3. Strategy core (tests first)

- [ ] 3.1 Create `Tests/IndooroNavigationTests/PDRFusionFilterTests.swift` with one test per scenario of the spec: inner strategy never sees motion; compass east is map east and 0 degrees is up; cold start (`v` 6.25, spread 2.5); reset clears state; variance growth values 1.0258, 2.96 and 1.1225; equal-variance update ((6.0, 3.0), `v` 2.0); single outlier held; three outliers re-initialise; rate limit (no correction at 0.35 s); confidence 0.75 for `v` 2.25; limit at `v` > 36 and recovery with `v` = `r`; no pedometer fallback within 1.0 m; calibrate sets `v` 1.0 and discards steps; standing jitter below half of the inner jitter; walking error below the inner error and step-to-step displacement below 2.0 m per second; determinism (two runs equal). Tests that need exact numbers use `assertClose` with the tolerance of the spec.
- [ ] 3.2 Create `Sources/IndooroNavigation/PDR/PDRFusionStrategy.swift` per design D1 to D6: class `PDRFusionStrategy: PositionEstimating` (`id` `pdrFusion`), inner strategy, own `MotionTracker(config: config.motion)`, state `(p, v)`, prediction steps 1 to 4 of D3 with `dt` clamped to [0, 5], correction with gate and outlier cluster of D5, outputs of D6, `calibrate`, `reconfigure` (forward, new projector and graph, state reset), `reset`, `beaconReadings` forward. No Apple-only imports.
- [ ] 3.3 Replay condition (design D7): in `Sources/IndooroNavigation/NavigationReplay.swift` extend the timeline filter at the `.step, .heading` case so that the lines are kept when the strategy consumes motion, and deliver them as `MotionObservation`. Add `PDRFusionStrategy` as a consumer. Run the EP-05 golden trace tests unchanged and attach the result to the PR (they must pass without re-recording).
- [ ] 3.4 Run `swift test --filter 'GraphAdvanceTests|PDRFusion'`, then the full `swift test`. Fix failures in the implementation, not by loosening a scenario; a scenario that is wrong gets a spec edit in a separate commit `docs(openspec): ...`.

## 4. Registration and replay

- [ ] 4.1 Registry entry (EP-05's registry or factory): id `pdrFusion`, label "PDR-Fusion", builds the inner strategy from `PDRFusionConfig.innerStrategy`, fails with a clear error when the inner id is unknown (test in `PDRFusionFilterTests`: error names the id). `availableIDs` lists `pdrFusion` only in builds and tools where other candidate strategies are listed (same rule as `gridBayes`, EP-06).
- [ ] 4.2 Create `Tests/IndooroNavigationTests/PDRFusionReplayTests.swift`: a synthetic recording (`SyntheticRecording` measurement lines for the demo layout, 3 seeds) merged with step and heading lines from `PDRTestStreams` runs through the replay with `trilateration` and with `pdrFusion`; assert determinism (two runs equal), that `trilateration` ticks equal the golden behaviour with and without motion lines, that `pdrFusion` receives all motion lines, and that standing jitter (standard deviation of ticks during a 20 s stand) of `pdrFusion` is lower than that of `trilateration`. State in a comment that this is a property of the fixture, not an accuracy claim.
- [ ] 4.3 Replay command: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift run indooro-replay --strategy pdrFusion <fixture.jsonl>` twice; the two outputs are byte-identical (`cmp`). Put the command lines in the PR.

## 5. Documentation

- [ ] 5.1 `swift/indooro-EinkaeuferFinal/TESTING.md`: add a short section "pdrFusion" (what it is, the selection in DEBUG and by the CLI, that it is a candidate, how to replay, that all constants are provisional, link to this change). German headings if the file uses them.
- [ ] 5.2 Update `docs/engineering/backlog.yaml` status of this change to `in-progress` when starting (rule of `CLOUD-IMPLEMENTATION-GUIDE.md` section 3).

## 6. Simulated streams and benchmark (after EP-27 and EP-09)

- [ ] 6.1 Generate recordings with `simlab generate --motion nominal` for the EP-27 scenarios `motion-straight`, `motion-pause-tour`, `motion-undercount-cart` and `motion-north-offset` (the last one shows the effect of design Q1: a constant heading offset). Replay each (`origin: simulated`) with `trilateration` and `pdrFusion` using `indooro-replay`; write the figures with the label `simulated` into the PR (standing jitter, jump rate, error against truth). No sentence may call them accuracy.
- [ ] 6.2 Register `pdrFusion` as a candidate in the benchmark configuration of EP-09 (`tools/sim-lab`, `simlab benchmark --strategy pdrFusion`, only if EP-09 exposes the option; otherwise write the missing hook as a note in the PR and stop this task). Run once on the tuning suite; do not score on it.

## 7. Local, device and team tasks (not run in the cloud)

- [ ] 7.1 (Gerät: iPhone + Beacons) Record one walk of 2 minutes in the test room with step and heading lines (existing recorder, schema as written by `NavigationRecorder`), with truth markers; replay with both strategies; write heading error against the walking direction and the measured step length into the report. Data origin `measured` only if the recording declares it.
- [ ] 7.2 (Lokal: macOS/Xcode) Feed live `MotionObservation` from `CoreMotionStepProvider` and `CoreLocationHeadingProvider` into the selected strategy in `indooroApp/Managers/BeaconManager.swift` (after the EP-05 wiring PR is merged; minimal edit, only when `pdrFusion` is selected). Run the macOS suites and the app in the simulator.
- [ ] 7.3 (Lokal: macOS/Xcode) Run `swift test` of the root package and of `IndooroKit` on macOS; compare the test count with 0.2.
- [ ] 7.4 (Mensch: Team) Answer design Q1 (north orientation of layouts), Q3 (acceptance margin) and Q5 (motion permission text). Until Q3 is answered `pdrFusion` is not used for any navigation decision.

## 8. Final verification

- [ ] 8.1 `npx -y @fission-ai/openspec@1.3.1 validate add-pdr-fusion-strategy --strict` passes.
- [ ] 8.2 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test` is green on Linux; the EP-05 golden traces pass without re-recording.
- [ ] 8.3 `git diff --stat origin/eng/integration...HEAD` shows only the files of the proposal Impact section; `grep -rn "motionAided" swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PDR` returns nothing (the flag has no role in the fusion).
- [ ] 8.4 PR description lists the unticked `(Lokal)`, `(Gerät)` and `(Mensch)` tasks and "Found, not fixed".
