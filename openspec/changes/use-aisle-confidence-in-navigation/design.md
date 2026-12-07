## Context

Verified against the worktree (base `main` `61a3ab4d`). `Nav` = `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation`, `App` = `swift/indooro-EinkaeuferFinal/indooroApp`.

- `Nav/NavigationSessionCore.swift`: pure struct, entry `tickUpdated(projected:confidence:at:trusted:)`; `applyConfidence` toggles `isLowConfidence` with `ConfidenceConfig.lowThreshold` 0.35 and `recoverThreshold` 0.55 and publishes „Signal schwach - Kalibrierung empfohlen“; `evaluateOffRoute(distance:position:at:)` guards `distance > offRouteDistanceMeters && !isLowConfidence`, hold `offRouteHoldSeconds`; untrusted ticks only update confidence. The session has no notion of aisles, spread or strategies.
- `App/Utilities/NavigationSession.swift`: `@MainActor ObservableObject` around the core; `handle(_ sample: NavigationSample)` (line 266) and the snapshot path via `SnapshotTickAdapter` (`Packages/IndooroKit/Sources/IndooroPositioning/SnapshotTickAdapter.swift`) both map to `tickUpdated`. Published: `isLowConfidence`, `statusMessage`, `navigationStatusMessage`.
- `App/Views/Main/MapView.swift` line 34: `displayUserPosition = beaconManager.userPosition ?? beaconManager.rawUserPosition`; `UserLocationMarker(isTrusted:)` at line 148. `StoreMapPage.swift:774` `untrustedPositionBanner` with the text `navigationSession.navigationStatusMessage ?? "Position ungenau"`.
- `Nav/BeaconPositionSolver.swift`: `BeaconPositionEstimate{point, residualMeters, geometryScore, confidence, usedBeaconCount}`; not exposed beyond `PositioningTick` (only `confidence`).
- Aisles: no aisle concept in Swift today (grep finds none). `define-spatial-store-model` (EP-02) adds aisle segments with stable ids; the prototype labelling is `tools/sim-lab/indooro_sim/layout.py::_aisle_labels` (label 0 = open area).
- Estimator outputs (EP-05/EP-06): `PositionEstimate` with point, spread radius, confidence, aisle id, aisle probability, strategy id (`docs/engineering/CHANGE-BACKLOG.md`); `gridBayes` additionally exposes the top aisles (`add-grid-bayes-position-estimator` D7). EP-05 is written in parallel: names are verified in task 0.
- Customer text: `ShelfLocationDescriptor` (`IndooroModels`) and the spec requirement „Shelf location is described in customer words“ exist; there is no separate aisle display name.
- Related active changes whose text this one builds on: `stabilize-ios-navigation-pipeline` (defines `Off-route rerouting is rate-limited` and `Low confidence suspends rerouting`), `fix-ios-contract-and-spec-drift` (defines `Untrusted positions are rendered as degraded`: marker at 45 % opacity, dashed ring of 3 m, banner), `fix-positioning-pipeline-defects` EP-04 (defines `PositionDisplay` and the age-out to „Position unbekannt“).

## Goals / Non-Goals

**Goals**
- The session decides with position quality and aisle evidence, not distance alone; behaviour without such input is unchanged (tests stay green).
- All thresholds are named, configurable, provisional, with a stated tuning rule; both strategies feed the same state machine.
- Pure logic fully testable on Linux with replay; UI states specified so a fresh agent can implement them.

**Non-Goals**
- No threshold is claimed to be right; AD-1: no metre target before baselines. No new estimator, no routing change, no arrival logic, no customer-facing aisle names, no AR.

## Decisions

### D1 Inputs

```swift
public struct AisleProbability: Equatable, Sendable { public var id: Int; public var probability: Float }   // id > 0
public struct NavigationEstimateQuality: Equatable, Sendable {
    public var strategyID: String
    public var confidence: Float                 // scale depends on the strategy
    public var spreadRadiusMeters: Float
    public var aislePosterior: [AisleProbability]?     // descending probability, ties lower id
}
```

New core entry `tickUpdated(projected:confidence:at:trusted:quality: NavigationEstimateQuality?, display: PositionDisplay?)`; with both nil it is exactly the existing function (no behaviour change, existing tests unchanged). `SnapshotTickAdapter` and `NavigationSample` carry the quality value; `NavigationSample.quality` defaults to nil.

Mapping per strategy (adapter, pure, tested):
- `gridBayes`: copy spread, confidence, top aisles from `PositionEstimate`.
- `trilateration`: `confidence` = existing combined confidence; `spreadRadiusMeters = trilaterationSpreadFloor + trilaterationSpreadPerResidual · residualMeters + trilaterationSpreadPerGeometry · (1 − geometryScore)` with provisional constants 1.5 m, 2.0, 3.0 (an assumed shape: spread grows with solver residual and bad geometry; to be fitted, see D8); aisle posterior is absent and aisle-dependent behaviour is disabled. This needs `PositioningTick` to expose `solverResidualMeters` and `geometryScore`; if EP-05's trilateration wrapper already provides a spread, use it and drop this mapping.

### D2 Position quality state machine

States: `unknown`, `degraded(reason)` with reasons `lowConfidence` and `wideSpread`, `tracking`. Thresholds are looked up by `strategyID` (D6), defaults for an unknown id are the `trilateration` row.

| From | Condition (evaluated per tick) | To |
| --- | --- | --- |
| any | no estimate this tick AND display is `unknown` (EP-04), or no quality input and no projected point after the hold time | `unknown` |
| `unknown` | first estimate with quality | `degraded` or `tracking` by the entry rule below, without dwell |
| `tracking` | `confidence < confidenceEnterDegraded` OR `spread > spreadEnterDegraded` | `degraded` (reason: confidence if it triggered, else spread) |
| `degraded` | `confidence >= confidenceExitDegraded` AND `spread <= spreadExitDegraded` continuously for `qualityHoldSeconds` | `tracking` |
| `tracking`/`degraded` | manual calibration or anchor scan (existing `manualPositionHolds`) | `tracking` until the first estimate that satisfies the exit rule replaces it (existing rule), halo hidden |

Entry rule for the first estimate: `tracking` iff `confidence >= confidenceExitDegraded` and `spread <= spreadExitDegraded`, else `degraded`. A `lastKnown` display (EP-04) keeps the previous state but is never `tracking` for longer than `positionHoldSeconds`. Flicker control: a transition into `degraded` is immediate; into `tracking` needs the dwell. `isLowConfidence` (published, existing) = `quality != tracking`; the status message is „Signal schwach - Kalibrierung empfohlen“ for reason `lowConfidence` (unchanged text), „Position ungenau“ for `wideSpread`, and the EP-04 text for `unknown`. For `trilateration` with the default thresholds and no spread limit hit, this reproduces the existing 0.35 / 0.55 behaviour (tested).

Effects: in `degraded` and `unknown` off-route evidence is cleared and not collected; route and active stop are kept; progress is updated only in `tracking` (as untrusted ticks today). The core publishes `haloRadiusMeters` = `clamp(spread, haloMinRadius, haloMaxRadius)` for `degraded`, nil otherwise.

### D3 Aisle tracking with hysteresis

`aislePosteriorEnabled` defaults to false and gates all navigation and UI behaviour that trusts the posterior. Enable only for a strategy and pipeline revision with held-out benchmark aisle expected calibration error ≤ 0.10 and spread-radius coverage ≥ 0.68, with sample counts (provisional). Field use additionally requires team confirmation of those criteria on real iPhone recordings.

`AisleTracker` (pure) keeps `currentAisleID: Int?` and a candidate timer. Per tick with a distribution (`p(a)` = 0 for absent ids):
- candidate = entry with the highest probability and id > 0 (ties: lower id). No candidate or `p(candidate) < aisleLostProbability` for `aisleSwitchHoldSeconds`: `currentAisleID = nil`.
- `currentAisleID == nil`: adopt the candidate when `p(candidate) >= aisleSwitchEnterProbability` (no hold for the first adoption).
- candidate == current: clear the timer.
- candidate != current: start/continue the timer only while `p(candidate) >= aisleSwitchEnterProbability` AND `p(candidate) - p(current) >= aisleSwitchMargin`; when the timer reaches `aisleSwitchHoldSeconds` switch and increment `aisleSwitchCount`; if either condition fails the timer resets.
- State `unknown` clears the tracker; `degraded` freezes it (no switch, no loss) because a wide posterior is not evidence of a new aisle.

### D4 Aisle evidence for off-route

Route aisle set `A_route`: sample the active route polyline from the progress point forward every `routeAisleSampleStepMeters` (1.0 m) up to `routeAisleLookaheadMeters` (10.0 m, but at least to the route end if shorter), map each sample to the aisle label of the spatial model (label 0 = open area, ignored); set of distinct ids > 0. It is recomputed when the route or the progress changes by more than 1 m. `routeAisleMass = Σ_{a ∈ A_route} p(a)`.

Off-route evidence starts and continues only while ALL hold: state is `tracking`; distance to the route polyline `> offRouteDistanceMeters` (4.0, unchanged); and `aisleEvidence`, where `aisleEvidence` is true when the flag is off, the posterior is absent or suspended, the projected point is in an unlabelled junction or cross-aisle, `A_route` is empty, or away-motion is established, otherwise `currentAisleID != nil && currentAisleID ∉ A_route && routeAisleMass < offRouteAisleProbability`. When evidence has lasted `offRouteHoldSeconds` (2.5, unchanged) the session rebuilds only the route to the active stop from the projected position, exactly as today, and clears the evidence. Rationale: with a posterior, lateral noise that keeps the customer's probability mass in the route's aisle no longer triggers a reroute, while a sustained wrong aisle still does (delay: aisle switch hold plus off-route hold; measured, see D7).

Clear the aisle claim and switch timer in an unlabelled junction or cross-aisle. While tracking, bypass the aisle condition if trusted samples show an increase of at least 2 m in remaining distance inferred from the current route projection before monotonic progress clamping over 2.5 s. Also drop a confident conflicting lock after 5 s of continuous trusted projected motion covering at least 2 m within a different labelled aisle. Suspend posterior use until it agrees with the projected aisle for the switch hold or a manual reset occurs. Keep the normal distance and hold test and preserve the active stop.

### D5 Map and panel behaviour (German UI strings)

| State | Map | Banner | Tour panel |
| --- | --- | --- | --- |
| `tracking` | precise `UserLocationMarker` (heading rules unchanged) | none | unchanged |
| `degraded` | extend the existing dashed low-trust ring in `UserLocationMarker.swift`; no precise marker and no heading arrow; halo: filled circle with 18 % accent opacity and dashed outline, radius `haloRadiusMeters` in metres at the map scale; VoiceOver label „Standort ungefähr, Genauigkeit etwa \(n) Meter“ (n rounded up) | „Position ungenau“ or the low-confidence text, actions „Ich bin hier“ / „QR-Code scannen“ as today | additionally shows the shelf description of the active stop (primary and detail of `ShelfLocationDescriptor`) with the heading „So findest du es:“ |
| `unknown` | no marker, no halo | „Position unbekannt - Standort setzen oder QR-Code scannen“ (EP-04) | as `degraded` |

The route line stays visible in all states (existing rule: low confidence keeps the route). `haloMinRadiusMeters = 2.0`, `haloMaxRadiusMeters = 10.0` (provisional) keep the halo from collapsing to the old dot or filling the screen. The debug overlay (DEBUG only) additionally prints strategy id, spread, confidence, `currentAisleID`, top-3 aisle posterior.

### D6 Parameters (`NavigationQualityConfig` in `StabilizedNavigationConfig.swift`, all provisional, none validated)

| Constant | trilateration | gridBayes | Source |
| --- | --- | --- | --- |
| `confidenceEnterDegraded` | 0.35 | 0.50 | trilateration: existing `lowThreshold`; gridBayes: placeholder, scale is probability mass within 3 m |
| `confidenceExitDegraded` | 0.55 | 0.70 | existing `recoverThreshold`; placeholder |
| `spreadEnterDegraded` (m) | 5.0 | 4.0 | placeholder: about the depth of a shelf block plus aisle (AD-1: 3–5 m shelves, 2 m aisles) |
| `spreadExitDegraded` (m) | 4.0 | 3.0 | placeholder |
| `qualityHoldSeconds` | 1.0 | 1.0 | placeholder (about three ticks) |
| `aisleSwitchEnterProbability` | 0.6 | 0.6 | placeholder |
| `aisleSwitchMargin` | 0.2 | 0.2 | placeholder |
| `aisleSwitchHoldSeconds` | 2.0 | 2.0 | placeholder |
| `aisleLostProbability` | 0.15 | 0.15 | placeholder |
| `awayMotionSeconds` / `awayMotionMeters` | 2.5 / 2.0 | provisional route-contradiction window and displacement |
| `aisleLockEscapeSeconds` / `aisleLockEscapeMeters` | 5.0 / 2.0 | provisional conflicting-motion window and displacement |
| `offRouteDistanceMeters`, `offRouteHoldSeconds` | 4.0, 2.5 | same | existing (`RouteStabilityConfig`) |
| `offRouteAisleProbability` | 0.25 | 0.25 | placeholder |
| `routeAisleLookaheadMeters`, `routeAisleSampleStepMeters` | 10.0, 1.0 | same | placeholder |
| `haloMinRadiusMeters`, `haloMaxRadiusMeters` | 2.0, 10.0 | same | placeholder |
| trilateration spread constants | 1.5, 2.0, 3.0 | n/a | placeholder shape |

Every constant has a code comment `// provisional` and appears in the spec requirement „Navigation quality parameters have documented defaults“; changing one needs a delta of that requirement.

### D7 Replay metrics and acceptance

`ReplayMetrics` (in `Nav/NavigationReplay.swift`) gets `falseReroutes` (reroutes while the truth marker is within `offRouteDistanceMeters` of the active route), `wrongAisleDetectionDelays` (seconds from the truth leaving the route's aisle set to the reroute; the existing `offRouteDetectionDelays` stays), `degradedSeconds`, `unknownSeconds` (shared with EP-04 if merged), `qualityToggles`, `aisleSwitchCount`. Replay takes the quality input from the selected strategy (EP-05 `indooro-replay --strategy`). Acceptance is relative: on the same recordings and seeds, `falseReroutes` must not exceed the committed baseline of the current rule and `wrongAisleDetectionDelays` must not exceed the baseline's by more than the benchmark's regression tolerance; for `gridBayes` with posterior, `falseReroutes` should be lower, to be confirmed by the first run. No absolute values are claimed. Scenario tests (synthetic): `lateralNoiseSameAisle` (no reroute), `wrongAisle` (exactly one reroute, delay recorded), `blackout` (halo then unknown, no reroute), `aisleOscillation` (posterior alternating 0.55/0.45: no switch).

### D8 Tuning procedure (how the placeholders get real values)

1. Collect replay output with per-tick `confidence, spread, state, truth aisle, estimated aisle` from the benchmark scoring suite (simulated, labelled) and later from real recordings (`establish-pilot-field-measurement`).
2. `scripts/field/tune_quality_thresholds.py` (stdlib, tested on a fixture CSV) prints the reliability table: confidence in bins of 0.1 and spread in bins of 1 m versus empirical correct-aisle rate and share of ticks.
3. Choose `confidenceExitDegraded` and `spreadExitDegraded` as the loosest values for which the correct-aisle rate in state `tracking` is at least `P_target`, and the enter values from the same table with the hysteresis gap kept at least 0.1 and 1 m. `P_target` and the largest acceptable share of degraded time are TEAM decisions (AD-1: set only after the first baseline); nobody sets them in this change.
4. Fit the trilateration spread constants so that 80 % of true errors in the benchmark are below the published spread (a calibration check, reported with its interval).
5. Each change of a value goes through the delta requirement and `BASELINE.md`.

### D8a Tuning runbook and `P_target` (task 5.5, status 2026-12-06)

1. Replay a labelled recording with `ReplayQualityOptions(useQualityInput: true, aisleLookup: <EP-02 lookup>)` and write
   `NavigationReplay.qualityCSV(ticks:)` per run (columns `t,confidence,spread_m,state,true_aisle,est_aisle`).
2. `python3 -I scripts/field/tune_quality_thresholds.py <csv> [--state tracking]` prints the reliability table. Same input, same output.
3. The team reads the table and decides `P_target` (required correct-aisle rate in state `tracking`) and the acceptable degraded share.
   **No value is chosen in this change.** A chosen value goes through a delta of the requirement „Navigation quality parameters have
   documented defaults“ and `BASELINE.md`.
4. First measurement (simulated, `BASELINE.md`): with the placeholders the trilateration spread stays above `spreadExitDegraded`, so
   the quality rule suppresses the wrong-aisle reroute on `wrongAisle`. Fit step 4 above before the app enables the quality input. The aisle lookup for step 1 is `SpatialAisles(...).lookup` (`Nav/SpatialAisles.swift`).

### D7a Acceptance status (review 2026-12-06): NOT MET for `trilateration`

Measured (simulated, seeds 11 and 55, placeholders of D6): on `wrongAisle` the baseline rule reroutes once (delay 7.35 s), the quality rule never (0 reroutes, 34.3 s degraded of about 35 s); on `stationary60s` degraded time rises from 53.9 s to 58.8 s of 60 s. The provisional spread `1.5 + 2.0 * residual + 3.0 * (1 - geometryScore)` is at least about 4.2 m (p50 5.1 to 6.7 m) while the true error of the same ticks is 0.8 to 1.0 m at p50 and 1.6 to 2.7 m at p80, so the published spread is two to three times too large and stays above `spreadExitDegraded` (4.0 m). Because degraded suspends off-route evidence (D2, requirement "Low confidence suspends rerouting"), a required reroute is suppressed: `wrongAisleDetectionDelays` is undefined against a baseline delay, i.e. the relative acceptance of D7 fails. Thresholds and acceptance are not changed here. Until the team decision on `P_target`, the degraded share and the spread constants is taken and the constants are refitted by D8 step 4 (delta of the requirement "Navigation quality parameters have documented defaults"), the app MUST NOT pass the quality input to the core (default path, `quality == nil`, is unchanged and tested) and the change MUST NOT be archived.

## Risks / Trade-offs

- The aisle condition can delay a true reroute by up to the aisle switch hold plus the off-route hold (about 4.5 s with the defaults): measured by `wrongAisleDetectionDelays`; if it breaks the relative acceptance, shorten the holds first.
- The trilateration residual yields a provisional spread radius only. Aisle tracking and posterior-based rerouting are disabled for this strategy.
- Placeholders may over- or under-trigger degraded; the UI then shows more halo than necessary (safe direction) or too little. Tuning in D8 is mandatory before any default switch.
- Hiding the precise dot may look like a regression to testers on `trilateration` whose spread formula is crude: the DEBUG overlay shows the numbers so the cause is visible.
- Merge risk with four active iOS changes on the same files; order below.

## Migration Plan

Order: after `stabilize-ios-navigation-pipeline` and `fix-ios-contract-and-spec-drift` are merged (their code defines the starting point), after EP-05 (types), with EP-02 (aisle labels) available. Each task group is a separate commit; behaviour with `quality == nil` is unchanged, so the core change ships first without UI effect (groups 2 to 5), then the UI (group 6). Rollback: revert the UI group; set `NavigationQualityConfig` to the trilateration row for all strategies and set `aislePosteriorEnabled = false`.

## Test Strategy

- Linux cloud (after EP-01): `NavigationQualityTests` (state machine table, dwell, manual rule, equivalence with the old 0.35/0.55 behaviour), `AisleTrackerTests`, `RouteAisleEvidenceTests`, replay scenarios, adapter tests for both strategies, `tune_quality_thresholds` unit test. Command: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test`; `python -I -m unittest discover scripts/field`.
- macOS/Xcode: SwiftUI halo/marker/banner, snapshot or UI tests (`MCindooroAppUITests`), accessibility audit, `xcodebuild`.
- Device: a walk with the recorder and the DEBUG overlay: halo appears in a beacon-sparse area, a deliberate wrong aisle yields one reroute, no reroute for lateral noise.

## Definition of Done

- Every requirement has a named passing test; behaviour with no quality input is unchanged (regression tests of `NavigationSessionTests`, `NavigationReplayTests` unchanged and green).
- All constants are in `NavigationQualityConfig` with `// provisional`, listed in the spec, and `BASELINE.md` shows the replay metrics with and without the aisle rule.
- UI states verified on the simulator with screenshots in the PR; device check done or listed as open.
- `npx -y @fission-ai/openspec@1.3.1 validate use-aisle-confidence-in-navigation --strict` passes.

## Open Questions

- BLOCKER (soft): `PositionEstimate` field names and whether the trilateration wrapper already supplies a spread (EP-05).
- BLOCKER for group 5: aisle labels API from EP-02 (stable ids, label 0 convention).
- `P_target` (correct-aisle rate required for showing the precise dot) and the acceptable degraded share: TEAM decision after the first baseline.
- Should customers see aisle names? Not decided; the text fallback uses shelf labels only.
- The requirement `Untrusted positions are rendered as degraded` of `fix-ios-contract-and-spec-drift` fixes a 3 m ring; if that change is archived with different text before this one starts, rebase the delta on its text.
