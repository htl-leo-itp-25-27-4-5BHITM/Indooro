## Context

Verified for this change (code on `main`; PR #226 and EP-01 read as plans, not assumed merged):

| Item | Where | Fact |
|---|---|---|
| Pipeline | `Packages/IndooroKit/Sources/IndooroNavigation/PositioningPipeline.swift` | `public final class PositioningPipeline`: `init(store:graph:bounds:config:)`, `recordStep`, `recordHeading`, `tick(beaconNames:samples:at:) -> PositioningTick` (`solvedPoint?`, `confidence`, `wasHeld`, `projectedPoint?`), `calibrate(to:at:)`, `clearSolverSeed()`, static `rangingQuality(rssi:accuracy:proximity:config:)`. The caller empties the sample buffer after each tick. |
| Replay | `NavigationReplay.swift`, nested `Replay`: `static func run(recording:layout:config:entrance:onTick:)` is internal (tests use `@testable`); `applyMeasurement` drops `rssi` 0 and 127, feeds `RSSISampleBuffer` (`rssi`) or `BeaconMeasurementStore.recordRanging` with `PositioningPipeline.rangingQuality` (`ranging`); `tick(at:)` calls `pipeline.tick`, empties samples, reads `store.activeMeasurements(at:).count` as `beaconsUsed`, then `core.tickUpdated(projected:confidence:at:)`; `calibrate` event calls `pipeline.calibrate`. `ReplayTick` has `t, truth, solved, projected, confidence, beaconsUsed, routeRebuild, stopChange`. |
| App | `indooroApp/Managers/BeaconManager.swift` (2485 lines): owns `rssiSamples` (l.247), `measurementStore` (l.248, long-lived, shared by every rebuilt pipeline), `positioningPipeline` (l.302); `tick` at l.613 then `refreshBeaconUI` reads `measurementStore.selection(for:at:)` and `rssiSamples.txPower`; `recordRanging` at l.959 with `iBeaconQuality` (= `PositioningPipeline.rangingQuality`); `rebuildNavigationPipeline` creates a new pipeline with the same store (l.1995); `clearBeaconMeasurements` clears samples, store, solver seed (l.2229); `calibrate` at l.746. |
| Compare | `Positioning/Compare/*` (781 lines), `Positioning/CLI/main.swift` (105), tests `Tests/IndooroPositioningCompareTests` (6 files, 420 lines) | macOS only; `PositioningMethod {current, engine}`; `CurrentPipelinePath` equals `NavigationReplay` tick for tick (test `PipelineAgreementTests`); `EnginePath` drives `PositioningEngine` with a manual clock; JSON schema `indooro-position-comparison/1` with keys `methods`, per-epoch `current`/`engine`, `summary`; exit codes 0, 2, 3; SHA-256 via `CryptoKit` (EP-01 blocker list). `TruthTrack.swift` and `ComparisonMetrics.swift` import only Foundation and `IndooroNavigation`. |
| Field scripts | `scripts/field/compare_positioning.{py,sh}` (158 lines before PR #226; PR #226 adds shadow evaluation), `positioning_verdict.py` (259, reads `/1`, keys `current`/`engine`), `evaluate_field_day.py` (imports `compare_positioning`), `stub_swift.py` (stub of `swift run compare-positioning`) | tests use the stub, CI runs them on Linux (`field-tools.yaml`). |
| Lab | `tools/beacon-lab/src/data/positionComparison.ts` | reads `/1`; reading `/2` is EP-11. |
| Config pattern | `indooroApp/App/AppEnvironment.swift` (`IndooroShadowPositioning` in Info.plist, DEBUG env `INDOORO_SHADOW_POSITIONING`) | same pattern is reused. |
| Spec | `openspec/specs/mobile-positioning-navigation/spec.md` | requirements `Offline comparison of the current pipeline and the positioning engine` and `Pre-registered decision rule for the positioning engine` exist and are the only ones that reference the comparison tool. |
| Backlog scope | `docs/engineering/CHANGE-BACKLOG.md` EP-05 | assigns: protocol, strategy `trilateration`, configuration, `indooro-replay` with N strategies and `indooro-position-comparison/2`, removal of the misleading comparison, update of `POSITIONING_DECISION.md`. EP-01 (not this change) owns the deletion of the verbatim `Positioning/Engine` copy and the duplicated test helpers. |

## Goals / Non-Goals

Goals:
- One seam (`PositionEstimating`) used by the app, the replay and the benchmark, so a new estimator is a new class plus a registry entry.
- Proof of "no behaviour change": golden traces recorded from the pre-refactor code, compared after.
- A Linux-runnable replay with N strategies for the benchmark harness.

Non-Goals:
- No estimator logic change, no new strategy (except a test-only one), no change to `PositioningPipeline` internals.
- No spread or aisle values for `trilateration` (EP-07), no aisle segmentation (EP-02 supplies it later).
- Not removing `PositioningEngine`, `ShadowPositioning` or the `shadow` recording line: the field-day shadow evaluation stays.
- No Lab changes (EP-11), no benchmark runner (EP-09), no change of the default strategy.

## Decisions

### D1 Interface (normative in the spec; Swift sketch for the implementer)
```text
public struct PositioningStrategyID: RawRepresentable, Hashable, Codable, Sendable { public let rawValue: String
    public static let trilateration = PositioningStrategyID(rawValue: "trilateration") }
public struct BeaconObservation: Equatable, Sendable { t, beacon: String, source: MeasurementSourceKind, rssi: Int,
    accuracy: Double?, proximity: BeaconProximityClass?, txPower: Float? }          // init(MeasurementRecord)
public enum MotionObservation: Equatable, Sendable { case steps(cumulative: Int, t: TimeInterval)
    case heading(degrees: Double, accuracy: Double, t: TimeInterval) }
public struct PositionEstimate: Equatable, Sendable { t, strategy, point: SIMD2<Float>?, rawPoint: SIMD2<Float>?, confidence: Float,
    spreadMeters: Float?, aisleID: String?, aisleProbability: Float?, beaconsUsed: Int, wasHeld: Bool }
public struct PositioningStrategyContext { beacons: [(name: String, point: SIMD2<Float>)], graph: IndoorGraph, bounds: CGRect,
    config: StabilizedNavigationConfig }
public protocol PositionEstimating: AnyObject { var id: PositioningStrategyID { get }
    func observe(_ observation: BeaconObservation); func observe(_ motion: MotionObservation)
    func estimate(at time: TimeInterval) -> PositionEstimate
    func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float>
    func reconfigure(_ context: PositioningStrategyContext); func reset() }
extension PositionEstimating { public func beaconReadings(at time: TimeInterval) -> [String: BeaconReading] { [:] } }
```
Final names may differ in detail; the member list, the field list of `PositionEstimate` and the behaviour in the spec are fixed. `point` is what `PositioningTick.projectedPoint` is today, `rawPoint` is `solvedPoint`. `BeaconReading` = the five values `refreshBeaconUI` shows (`rssi`, `distanceMeters`, `lastSeenAt`, `quality`, `txPower`). Class-bound protocol (`AnyObject`) because strategies are stateful. Not `Sendable`: the app uses it on the main actor, the replay on one thread.
Why this shape: observations mirror `MeasurementRecord`, so a recording line and a live callback are fed the same way; one `estimate(at:)` per tick keeps the tick scheduler (app timer or replay clock) outside the strategy; `reconfigure` reproduces the app's rebuild without losing the store (D4).

### D2 Strategy `trilateration`
`final class TrilaterationStrategy: PositionEstimating` owns `BeaconMeasurementStore`, `RSSISampleBuffer`, `PositioningPipeline` and the latest context. `observe(BeaconObservation)` copies the code of `Replay.applyMeasurement` (single source: after this change `NavigationReplay` calls the strategy, so there is no second copy). `observe(MotionObservation)` maps to `recordStep` / `recordHeading`. `estimate(at:)`: `let tick = pipeline.tick(beaconNames:..., samples:..., at:)`, `samples.removeSamples()`, `beaconsUsed = store.activeMeasurements(at:).count` read after the tick (as `Replay.tick` does), returns `PositionEstimate(point: tick.projectedPoint, rawPoint: tick.solvedPoint, confidence: tick.confidence, wasHeld: tick.wasHeld, ...)`. `calibrate` = `pipeline.calibrate`. `reset()` = `samples.removeAll()`, `store.clearMeasurements()`, `pipeline.clearSolverSeed()` (the three calls of `BeaconManager.clearBeaconMeasurements`). `reconfigure` = `store.syncBeacons(context.beacons)` and a new `PositioningPipeline` over the same store, samples kept. The constructor accepts an existing store (`init(context:store:)`) so the app can keep the identity of its long-lived store; default creates one from `context.config.beacon`.
Rejected: subclassing or editing `PositioningPipeline` (would risk the golden guarantee); making the protocol generic over input type (no second input type exists yet).

### D3 `NavigationReplay` on the interface
`Replay` holds `let strategy: any PositionEstimating` instead of `store`, `pipeline`, `samples`, `beaconNames`; `applyMeasurement` becomes `strategy.observe(BeaconObservation(record))`; `tick` becomes `let estimate = strategy.estimate(at: time)` and uses `estimate.point`, `estimate.rawPoint`, `estimate.confidence`, `estimate.beaconsUsed`; `calibrate` event uses `strategy.calibrate`. An overload `run(recording:layout:config:entrance:strategy:onTick:)` takes a strategy id (default `trilateration`) so that replay-based tests can run other strategies later. `ReplayTick`, `ReplayMetrics` and their order of fields are unchanged. The line filter (`step`/`heading` only with `motionAided`) stays in the replay: the strategy gets only the lines the old code fed.
Make the replay entry point `public` (`NavigationReplay.run` plus `ReplayMetrics` fields are used by the replay library from another module); `@testable` imports in existing tests keep compiling.

### D4 App wiring (separate PR, section 6 of the tasks)
`BeaconManager` replaces `rssiSamples`, `measurementStore`, `positioningPipeline` by one `positioningStrategy: (any PositionEstimating)?` plus the store it injects into `TrilaterationStrategy` (`init(context:store:)`) so that measurements survive `rebuildNavigationPipeline` exactly as today (the store was never rebuilt). Feeding: `recordBeaconSample` -> `observe(BeaconObservation(source: .rssi, ...))`; ranging callback -> `observe(... .ranging ...)` with `accuracy` and `proximity` (the strategy computes the quality with the same function the app used, `PositioningPipeline.rangingQuality`, using `context.config.beacon`); timer -> `estimate(at:)` then `publish`; `refreshBeaconUI` -> `strategy.beaconReadings(at:)`. The recorder calls (`NavigationRecorder.shared.recordRanging/recordRSSI`) stay at the same places in `BeaconManager`. The RSSI 0/127 guard stays where the app applies it today and is also in the strategy (idempotent).
Risk: `BeaconManager` is also edited by PR #226 and EP-04. Start this second PR from the updated `eng/integration` after the core PR merges, and verify it locally with macOS and a device walk. (Mensch: Team-Entscheid) Task 9.7 of `modernize-ios-client-architecture` still requires on-device evidence of input-delivery and timing parity between the old and new radio paths, plus switching store detection and layout loading, before deleting `BeaconManager`. The team must agree how to collect and accept that evidence. N-strategy replay compares estimator outputs from the same delivered inputs.

### D5 Configuration
`PositioningStrategyID.resolve(option:environment:infoValue:) -> PositioningStrategyID` pure function (tested): first non-empty of option, `INDOORO_POSITIONING_STRATEGY` (only in DEBUG builds of the app; the CLI `indooro-replay` ignores it and uses `--strategies` or the default), Info.plist `IndooroPositioningStrategy`, else `.trilateration`. Validation against `PositioningStrategyRegistry.availableIDs` happens in `make`. `AppEnvironment.positioningStrategyID` reads `Bundle.main` and the environment and calls `resolve`. The Info.plist key is documented in `TESTING.md` and not added with a value (absent means default). Settings UI: none.

### D6 Replay library and CLI (portable)
New targets in `Packages/IndooroKit` (also in the `coreOnly` list of EP-01): library `IndooroReplay` (depends on `IndooroModels`, `IndooroNavigation`), executable `IndooroReplayCLI` with product name `indooro-replay`, test target `IndooroReplayTests` (depends on `IndooroNavigationTestKit` for fixtures). Contents (moved with `git mv` from `Positioning/Compare`, then adapted): `TruthTrack.swift`, `ComparisonMetrics.swift` (unchanged logic), `ReplayPlan` and the tick loop from `ComparisonPaths.swift` generalised to `StrategyRun.run(plan:layout:config:strategy:)`, result and output writers re-keyed by strategy id (`ReplayComparisonResult`, `json()`, `csv()`, `summaryText()`, `tickCSV(strategyID)`), a pure-Swift `SHA256` (about 60 lines, tested with the NIST vectors for `abc` and the empty string; no CryptoKit, no new dependency). `main.swift` follows the argument style of the old CLI; exit codes 0, 2, 3 unchanged. Use EP-01’s guarded `simd` imports and the portable `NavigationReplay`, pipeline, solver and graph. The executable depends only on the portable IndooroKit targets. The full root package stays macOS-only.
`CurrentPipelinePath` is deleted: `StrategyRun` with `trilateration` replaces it, and the golden traces plus a test that compares `StrategyRun` ticks with `NavigationReplay` ticks (warm-up 0) replace `PipelineAgreementTests`. `EnginePath` is deleted with the engine comparison.

### D7 Schema `indooro-position-comparison/2`
Same as `/1` with `methods` renamed `strategies` (`id`, `label`; label from the registry), the per-epoch method objects moved into `estimates` keyed by strategy id, `spreadMeters`, `aisleID`, `aisleProbability` added (null for `trilateration`), `origin` is the recording origin (`measured`, `simulated`, `external`, `unknown`; `/1` had `synthetic`/`field`/`shadow`), `session` printed with the fields of the session line (all, as available). `trusted` keeps its meaning from `/1` (the strategy's estimate counts as trusted when a displayed point exists and confidence reaches `config.confidence.lowThreshold`, exactly the predicate of the deleted `CurrentPipelinePath`; `wasHeld` is not part of it, so `/1` and `/2` agree; stated in `TESTING.md`). Keys sorted, 1e-6 rounding, trailing newline, so equal input gives equal bytes. A sample `tools/beacon-lab/samples/synthetic-position-comparison-2.json` is generated from the synthetic fixture and verified by a Swift test (like `ComparisonSampleTests` does for `/1`); the `/1` sample stays for the Lab reader.
Origin resolution: Use `RecordingOrigin.resolve(session:fileName:)` when EP-03 is in the base. Otherwise read the explicit declaration from the raw session line (the base Swift model does not expose it), following the same rules. A recording of schema `/2` or without an explicit origin resolves to `unknown`; file names have no effect. Only the app recorder’s explicit `measured` declaration qualifies as measured evidence. Show and propagate `unknown` in replay and field reporting. Legacy comparison `/1` labels alone are insufficient evidence of an explicit declaration.

### D8 Python field tools
The existing field invocation through `scripts/field/compare_positioning.py` remains usable. Migrate its `swift_compare` subprocess from the root `swift run compare-positioning` to IndooroKit’s `indooro-replay` in the same PR that removes the old product. Preserve the script arguments, output paths and exit handling.
`compare_positioning.py` replay mode runs `swift run --package-path swift/indooro-EinkaeuferFinal/Packages/IndooroKit indooro-replay ...` (strategy default `trilateration`) and keeps its anonymisation and layout fetching; preserve the existing `--layout`, `--out`, `--name` and optional `--warmup` and keep shadow support when present. The shadow `/1` label denotes the comparison mode; carry the resolved recording provenance separately. `positioning_verdict.py` reads `/1` (`current` = baseline, `engine` = candidate, as today) and `/2` (`--baseline` default `trilateration`, `--candidate` default: the first other strategy in `strategies`; with no candidate it prints the figures and "no candidate strategy: no decision applicable", exit 0). `evaluate_field_day.py` passes the new options through and its report text says "Replay" instead of "Vergleich zweier Pipelines" where it said so. `stub_swift.py` emits `/2` for the replay step and keeps emitting `/1` for the shadow tests. Existing tests keep passing; new tests cover `/2`.

### D9 Golden traces (the proof)
Order matters: the golden files are recorded from the unchanged code first (task 1.x), committed in their own commit, then the refactor follows. Inputs: `synthetic-testraum-2026-10-19-1.jsonl` with its layout (NavigationFixtures), the demo-supermarket synthetic walks produced by `SyntheticWalk` (seeded; 3 seeds, one with a calibration event, one with motion aid on), a recording with ranging only, one with RSSI only, one with a silent beacon. Format `NavigationFixtures/golden/<name>.golden.jsonl`: one JSON line per tick with `t`, and every Float as its IEEE bit pattern (`"solved":[1065353216,...]` as UInt32, `null` when nil, Double `t` as UInt64 bit pattern) plus integer fields, then one final line with all `ReplayMetrics` numbers (Doubles as UInt64 bit patterns). Written by a test helper `GoldenTrace.record(...)` run once with `UPDATE_GOLDEN=1`; the comparison test reads the files and uses `assertClose` per class when `ProcessInfo` says non-Apple platform (EP-01 policy) and exact equality on Apple platforms. The test fails with the first differing tick index and field. Re-recording requires an explicit change note (EP-04 does this on purpose).

### D10 Documents
`POSITIONING_DECISION.md`: sections 1, 2, 4, 7 reworded from "Engine minus aktuelle Pipeline" to "Kandidat minus Basislinie"; all thresholds, the 3-run minimum, the outcome table and the limits stay as written (copy, do not tune); status line "Vorschlag, bis das Team bestätigt"; the paragraph "5. Erwartung vor den Daten" (both paths use the same pipeline) becomes the historical note why the old engine comparison was dropped. Change log entry. `Positioning/README.md` is deleted with its directory unless `Positioning/Engine` is still present (EP-01 deletes it; if EP-01 left a README, reduce it to the shadow-engine note).

## Risks / Trade-offs

- Golden traces miss behaviour the fixtures do not exercise (for example a rare jump-gate branch). Mitigation: choose recordings covering held ticks, calibration, motion aid, ranging and RSSI sources (D9) and compare the `BeaconManager`-level behaviour with a device walk.
- `BeaconManager` change touches a 2485-line file and cannot run on Linux. Mitigation: last PR, based on the updated `eng/integration`, minimal edit list (D4), full macOS suites, device walk.
- Migrate the field scripts in the same PR as Swift removal. Run the Python suite with its Swift stub and verify the actual command-line arguments locally.
- Class-bound protocol and `any` existentials cost a virtual call per observation: negligible at 1 Hz ranging and 0.35 s ticks.
- The two spec requirements are REMOVED while the Lab, `positioning_verdict.py` and the sample still speak `/1`: both schemas are readable by the scripts until EP-11 migrates the Lab; the `/1` sample is kept.
- A test-only second strategy is registered through a test registry instance; nothing is added to production registry (no half-built strategy ships).

## Migration Plan

1. Branch from `eng/integration` and target it with the core PR. Record golden traces from unchanged code (commit alone).
2. Add types, protocol, `TrilaterationStrategy`, registry; unit tests.
3. Rewire `NavigationReplay`; golden traces and all replay tests green.
4. Add `IndooroReplay`, `indooro-replay`, `/2`; tests on macOS and Linux.
5. Rewire Python tools; delete `Positioning/Compare`, CLI, root product and test target; docs.
6. Branch again from updated `eng/integration` for the separate app-wiring PR (`BeaconManager`, `AppEnvironment`). Target `eng/integration` and run the local checks in section 6.
Rollback: revert steps 6, then 5 (the removed comparison code returns from git), then earlier steps; no data or schema in storage depends on the interface. `/2` files already written stay valid.

## Test Strategy

- Cloud (Linux, after EP-01): `(cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test)`, the real CLI fixture commands in task 4.9, and `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'`. Add the CLI smoke run to `swift-linux.yaml` for when the workflow runs on GitHub.
- Local macOS/Xcode `(Lokal: macOS/Xcode)`: run the package, golden and simulator commands in tasks 6.4 and 7.2. The root suite count drops by exactly the removed comparison tests.
- Device `(Gerät: iPhone + Beacons)`: one 2-minute walk in the test room recorded with the old and the new build (`/2` or `/3` recording), both replayed with `indooro-replay`; figures within the run-to-run spread; debug beacon list identical in structure.
- Human `(Mensch: Team)`: confirm retiring the two-way comparison and the rewritten decision document (proposal status).

## Definition of Done

- Protocol, strategy, registry, config resolution, replay library, CLI, `/2` writer, tests merged; golden traces exact on macOS and within policy on Linux.
- `grep -rn "compare-positioning\|PositioningMethod\|CurrentPipelinePath\|EnginePath" swift scripts docs tools` returns only historical mentions in archived changes and the changelog line of the decision document.
- Local Linux CLI smoke and determinism checks, macOS suites and Python tests pass. The Linux workflow includes a real CLI smoke run.
- `POSITIONING_DECISION.md` rewritten; `npx -y @fission-ai/openspec@1.3.1 validate add-positioning-strategy-interface --strict` passes.
- Device walk comparison attached to the app-wiring PR.

## Open Questions

1. Keep one change id. Sections 1–5 form the core PR, and section 6 is the separately verified app-wiring PR.
2. BLOCKER only if EP-01 is not merged: the root `Package.swift` structure and `Positioning/Engine` deletion are assumed done by EP-01.
3. (Mensch: Team-Entscheid) Task 9.7 of `modernize-ios-client-architecture` still requires on-device evidence of input-delivery and timing parity between the old and new radio paths, plus switching store detection and layout loading, before deleting `BeaconManager`. The team must agree how to collect and accept that evidence. N-strategy replay compares estimator outputs from the same delivered inputs.
4. `trusted` predicate: copied from the old code (D7). If the benchmark (EP-09) wants a different definition it adds its own metric rather than changing this one.
5. Whether `PositionEstimate.point` should be nullable for strategies that always produce a point after warm-up: kept optional, because `trilateration` returns nil with fewer than three fresh beacons.
