## Context

Verified against the code on `eng/integration` (EP-05 is a plan, not merged, and is read from `openspec/changes/add-positioning-strategy-interface/`):

| Item | Where | Fact |
|---|---|---|
| Solver output | `Packages/IndooroKit/Sources/IndooroNavigation/BeaconPositionSolver.swift` | `struct BeaconPositionEstimate { point, residualMeters, geometryScore, confidence, usedBeaconCount }` is internal. `confidence = 0.24 countScore + 0.28 geometryScore + 0.24 qualityScore + 0.24 residualScore`, `residualScore = clamp(1 - residual / 2.2)`. |
| Tick | `PositioningPipeline.swift` | `public struct PositioningTick { timestamp, solvedPoint, confidence, wasHeld, projectedPoint }`, built only inside `PositioningPipeline.solve` (three return sites). `solve(measurements:timestamp:)` receives `[BeaconAnchorMeasurement]` with `ageSeconds`. No test constructs `PositioningTick` directly (grep over `Tests/`). |
| Measurements | `BeaconMeasurementStore.swift` | `activeMeasurements(at:)` returns fresh measurements with `distanceMeters`, `quality`, `ageSeconds`; stale after `BeaconPositioningConfig.staleMeasurementSeconds` (2.0 s, internal). |
| Existing confidence | `PositioningPipeline.trackingConfidence`, `ConfidenceConfig` (`lowThreshold` 0.35, `recoverThreshold` 0.55, `minBeaconCountForTracking` 3) | One scalar, consumed by `PoseFusionService.smoothingAlpha` and `NavigationSessionCore`. |
| Replay | `NavigationReplay.swift` | `ReplayTick` has `t, truth, solved, projected, confidence, beaconsUsed, routeRebuild, stopChange`; `csvHeader` and `csv(ticks:)` serialise exactly these. |
| App diagnosis | `indooroApp/Views/Main/SettingsSheet.swift` | Section "Diagnose" sits inside `#if DEBUG` (lines 93 to 113). `BeaconManager.tick` (line 615) calls `positioningPipeline.tick`; EP-05 moves this behind the strategy. |
| EP-05 shape | `openspec/changes/add-positioning-strategy-interface/design.md` D1, D2 | `PositionEstimate { t, strategy, point, rawPoint, confidence, spreadMeters?, aisleID?, aisleProbability?, beaconsUsed, wasHeld }`; `TrilaterationStrategy.estimate(at:)` builds it from `PositioningTick`. |

## Goals / Non-Goals

Goals:
- One explainable quality value per estimate, usable by every strategy, the replay and the app.
- Components exposed next to the score so a reader sees why (beacon count, residual, age).
- Zero behaviour change: positions, `confidence`, routes, replay metrics and golden traces stay identical.

Non-Goals:
- No state machine, hysteresis, dwell time or navigation reaction (EP-07).
- No spread for `trilateration` (EP-07 derives it from the residual; this change exposes the raw residual only).
- No schema change of `indooro-position-comparison/2`, no CSV column change (OQ-1).
- No claim that the score predicts error. Weights are provisional until `measured` or `simulated` recordings are analysed; tests prove the arithmetic, not the predictive value.

## Decisions

### D1 Value types (normative in the spec; Swift sketch for the implementer)
```text
public enum EstimateQualityGrade: String, Codable, Equatable, Sendable { case none, poor, fair, good }   // ordered none < poor < fair < good
public struct EstimateQualityComponents: Equatable, Sendable {
    public var beaconCount: Int                     // fresh measurements used at the tick
    public var residualMeters: Float?               // solver residual; nil if the strategy has none
    public var spreadMeters: Float?                 // strategy spread; nil if none (always nil for trilateration)
    public var meanMeasurementAgeSeconds: Float?    // mean age of the used measurements; nil without measurements
    public var wasHeld: Bool                        // jump gate held the new solution
}
public struct EstimateQuality: Equatable, Sendable {
    public var score: Float                         // 0...1, 0 exactly when grade == .none
    public var grade: EstimateQualityGrade
    public var components: EstimateQualityComponents
}
public enum EstimateQualityModel {
    public static func evaluate(_ components: EstimateQualityComponents, hasPosition: Bool,
                                config: EstimateQualityConfig = .default) -> EstimateQuality
}
```
`hasPosition` is true when the estimate has a `point`. Names may differ in detail; the member list, the rule of D2 and the guarantees of the spec are fixed. The code is Foundation-only (no `simd`), so it builds on Linux without a guard.

### D2 Scoring rule (provisional constants in `EstimateQualityConfig`)
Component scores, each clamped to 0...1:
- `beaconScore = beaconCount / fullBeaconCount` (`fullBeaconCount` 5).
- `accuracyScore`: if `residualMeters` is present, `1 - residualMeters / residualFullPenaltyMeters` (2.2, the same literal the solver uses for its own `residualScore`; documented as a copy, not shared, so that solver tuning does not silently move this model). Else if `spreadMeters` is present, `1 - spreadMeters / spreadFullPenaltyMeters` (4.0). If both are present the worse (smaller) score is used. If neither is present the component is absent.
- `freshnessScore = 1 - meanMeasurementAgeSeconds / staleSeconds` (`staleSeconds` 2.0, equal to `BeaconPositioningConfig.staleMeasurementSeconds`; read from the pipeline config when built there, default otherwise). Absent without measurements.

Combination: weighted mean over the components that are present with weights 0.35 (beacons), 0.40 (accuracy), 0.25 (freshness), renormalised over the present ones; `beaconScore` is always present. If `wasHeld` the score is capped at `heldScoreCap` (0.5). If `hasPosition` is false the score is 0 and the grade is `none`. Grades: `good` for score >= 0.70 (`goodAtScore`), `fair` for >= 0.40 (`fairAtScore`), else `poor`.
Why a weighted mean and not the minimum: the minimum hides a second weak component and makes the value jump on one noisy input; the mean with a visible component list keeps the value smooth and still explainable. Why a held cap: a held tick shows an old position while a new solution was rejected, which is never "good".
Rejected: reusing `confidence` as the score (it is the thing being explained and it feeds the estimator); a learned model (no data, AD-1 evidence rules); a hysteresis grade (EP-07's job).

### D3 Where the inputs come from for `trilateration`
`PositioningPipeline.solve` already holds `measurements` and the solver result. It sets on every `PositioningTick`: `beaconCount = measurements.count`, `meanMeasurementAgeSeconds = measurements.isEmpty ? nil : mean(ageSeconds)`, `solverResidualMeters = solved?.residualMeters` (nil on the no-solution return). The solver type stays internal. `beaconCount` equals what EP-05 reads as `store.activeMeasurements(at:).count` after the tick; a test asserts equality on the synthetic fixture. These are stored lets with `public` access and an extended internal initialiser; no existing call site passes them (single construction site).

### D4 Carriage
- `PositionEstimate.quality` is filled by the strategy in `estimate(at:)`: `TrilaterationStrategy` calls `EstimateQualityModel.evaluate` with the tick fields and `hasPosition = tick.projectedPoint != nil`. A strategy without residual (gridBayes, EP-06) passes `residualMeters: nil` and its `spreadMeters`; the model needs no change.
- `ReplayTick.quality` is copied from the estimate. `ReplayTick`'s `Equatable` includes the new field; the golden helper of EP-05 serialises named fields and is not changed, so golden files stay valid. `NavigationReplay.csv` is unchanged (OQ-1).
- `BeaconManager` stores the last `EstimateQuality` in a `@Published private(set) var estimateQuality: EstimateQuality?` for the diagnosis view; nothing else reads it.

### D5 Display (tagged local)
In the DEBUG "Diagnose" section of `SettingsSheet.swift`: a row "Ortungsqualität" with the German grade label (`none` "Keine Ortung", `poor` "Schwach", `fair` "Mittel", `good` "Gut"), the score with one decimal, and a caption line "n Beacons, Restfehler x,x m, Alter x,x s" (components that are nil are left out). Format fixed: decimal comma, one decimal, independent of the device locale (the whole app text is German); full summary "Mittel (0,6) · 4 Beacons, Restfehler 1,2 m, Alter 0,6 s". No customer-visible UI, no colour-only signal. The German strings live in the model file as `EstimateQuality.germanSummary` so a Linux test covers them.

### D6 Configuration
`EstimateQualityConfig` is a `public struct` with the constants above, marked `// provisional`, and `public static let default`. `StabilizedNavigationConfig` gets `public var quality = EstimateQualityConfig()` next to `confidence`. This is a stored-property addition with a default, so existing initialisations compile. EP-07's own `NavigationQualityConfig` stays separate (different purpose).

## Error cases and edge cases
- Non-finite residual, spread or age (NaN, inf): the component is treated as absent. Negative age is clamped to 0. `beaconCount` below 0 cannot occur; 0 gives `beaconScore` 0.
- `hasPosition == false`: grade `none`, score 0, components still carried for diagnosis (a replay shows "2 beacons, no solution").
- Position but zero beacons (cannot happen for `trilateration`, possible for a dead-reckoning strategy later): `beaconScore` 0; the accuracy and freshness components decide if present; the score can still be above 0, by design.
- Boundary values: exactly 0.70 is `good`, exactly 0.40 is `fair`.

## Risks
- Weights are untested guesses; a reader may over-trust the grade. Mitigation: constants marked provisional, spec forbids the label "accuracy" or "error estimate" for the score, DEBUG-only display, no navigation use.
- Merge conflicts with EP-04/EP-05/EP-07 in four shared files. Mitigation: additive fields only, lane `swift`, start after EP-05.
- Two similar names (`PositionQuality` in EP-07, `EstimateQuality` here). Mitigation: stated in the proposal; EP-07 planners must read this boundary.

## Migration
None. No persisted data, no wire format. Existing recordings replay with identical positions; only the new `quality` field is added to the in-memory replay tick.

## Open questions for the team
- OQ-1: Should `indooro-position-comparison/2` and the replay CSV carry `quality` (score, grade, components) so the Lab and the field scripts can show it? Needs an owner for the schema version (EP-05 defines `/2`, EP-11 reads it). Not decided here; a follow-up change if wanted.
- OQ-2: Should EP-07 take `EstimateQuality.score` as the input of its `degraded` state instead of building the state from spread and confidence alone? Left to EP-07's planner and the team.
- OQ-3: Are the default weights and thresholds acceptable as placeholders, or must they be fitted on the first `simulated` benchmark before the debug display is shown to field testers? The change keeps them provisional and does not fit them.
