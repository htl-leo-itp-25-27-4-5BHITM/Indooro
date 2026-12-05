## MODIFIED Requirements

### Requirement: Off-route rerouting is rate-limited
The iOS navigation session SHALL record off-route evidence only WHILE the position quality state is tracking, the projected position is farther than `offRouteDistance` from the active route polyline, and the aisle evidence condition holds (see „Off-route evidence requires aisle evidence“), SHALL clear the evidence as soon as any of these conditions stops holding, and WHEN the evidence has lasted `offRouteHold` SHALL rebuild only the route to the active stop from the projected position and clear the evidence. No other gate (cooldown, minimum movement, alternative-edge gain, or route replacement relevance) SHALL decide about rerouting. Rerouting SHALL NOT change the planned stop order or the active stop. A route whose start and destination resolve to the same graph node SHALL be treated as no route. WHEN no position quality input is available, the position quality state SHALL be treated as tracking whenever the confidence is not low, and the aisle evidence condition SHALL hold.

#### Scenario: Short detour
- **GIVEN** the customer is more than 4.0 m from the route for 2.0 seconds
- **WHEN** they return within 4.0 m of the route
- **THEN** no reroute is performed

#### Scenario: Wrong aisle
- **GIVEN** a tour with active stop „Backwaren“ and the customer walks into a parallel aisle
- **WHEN** the projected position stays more than 4.0 m from the route for 2.5 seconds with normal confidence and no aisle information is available
- **THEN** exactly one new route to „Backwaren“ is built from the projected position and the stop order is unchanged

#### Scenario: Lateral noise inside the route's aisle
- **GIVEN** the aisle flag is enabled and the route runs through aisle 3, the aisle posterior gives aisle 3 a probability of 0.8, and the projected position is 4.5 m from the route polyline for 10 seconds in state tracking
- **WHEN** the session evaluates the evidence
- **THEN** no reroute happens

#### Scenario: Wrong aisle with a posterior
- **GIVEN** the aisle flag is enabled, current aisle is 3, the route runs through aisle 3 and from t = 0 s the posterior gives aisle 5 a probability of 0.9 and the projected position is 6 m from the route, ticks every 0.5 s, state tracking
- **WHEN** the session processes the ticks
- **THEN** the current aisle becomes 5 at t = 2.0 s and exactly one reroute happens at t = 4.5 s

### Requirement: Low confidence suspends rerouting
The iOS navigation session SHALL enter the degraded position quality state according to „Position quality has three states with hysteresis“ and SHALL leave it only under the exit rule of that requirement. For a strategy without spread input the enter threshold SHALL be the low confidence threshold (0.35) and the exit threshold the recovery threshold (0.55). WHILE the state is degraded or unknown, the session SHALL keep the active route and the active stop, SHALL clear off-route evidence, SHALL publish `isLowConfidence = true`, and SHALL publish the status message „Signal schwach - Kalibrierung empfohlen“ when the cause is low confidence, „Position ungenau“ when the cause is a wide spread, and the unknown-position message of the positioning pipeline when the state is unknown. Leaving the degraded state SHALL clear the status message.

#### Scenario: Confidence recovers between thresholds
- **GIVEN** the session is degraded because of low confidence on the trilateration strategy
- **WHEN** confidence rises to 0.45
- **THEN** the session stays degraded and no reroute happens

#### Scenario: Off-route during weak signal
- **GIVEN** confidence is 0.2 and the projected position is 6 m from the route for 10 seconds
- **WHEN** the session evaluates off-route evidence
- **THEN** no reroute happens and the route stays visible

#### Scenario: Wide spread alone degrades
- **GIVEN** the gridBayes strategy, confidence 0.8 and spread 4.5 m
- **WHEN** the tick is processed
- **THEN** the state is degraded with cause wide spread and the message is „Position ungenau“

## ADDED Requirements

### Requirement: Navigation consumes spread, confidence and aisle distribution
The iOS navigation session SHALL accept optional estimate quality with the strategy id, confidence, spread radius and an optional aisle posterior. WHEN the quality is absent the session SHALL behave as before. For `trilateration`, spread SHALL be `1.5 + 2.0 · residualMeters + 3.0 · (1 − geometryScore)` metres (provisional). Its solver residual supplies only that spread, its aisle posterior SHALL be absent, and all aisle-dependent behaviour SHALL be disabled. For `gridBayes` the quality values SHALL be taken unchanged from the estimate.

#### Scenario: No quality input
- **GIVEN** the existing replay scenarios of the navigation core
- **WHEN** they run without quality input
- **THEN** all metrics equal the committed values

#### Scenario: Trilateration spread
- **GIVEN** a trilateration tick with residual 0.8 m and geometry score 0.5
- **WHEN** the quality value is built
- **THEN** the spread is 4.6 m (1.5 + 1.6 + 1.5) within 0.01 m

#### Scenario: Trilateration has no aisle posterior
- **GIVEN** a trilateration estimate in a labelled aisle
- **WHEN** the trilateration quality value is built
- **THEN** the aisle posterior is absent and the aisle tracker and aisle-evidence rule are disabled

### Requirement: Position quality has three states with hysteresis
The iOS navigation session SHALL keep a position quality state with the values unknown, degraded (cause low confidence or wide spread) and tracking. The state SHALL be unknown WHEN no estimate exists or the positioning pipeline reports an unknown position. The first estimate after unknown SHALL give tracking WHEN `confidence >= confidenceExitDegraded` and `spread <= spreadExitDegraded`, else degraded. WHILE tracking, the state SHALL change to degraded immediately WHEN `confidence < confidenceEnterDegraded` or `spread > spreadEnterDegraded`. WHILE degraded, the state SHALL change to tracking only WHEN `confidence >= confidenceExitDegraded` and `spread <= spreadExitDegraded` have held continuously for `qualityHoldSeconds`. A manual position or an anchor scan SHALL set the state to tracking without a halo until the first estimate that satisfies the exit rule. The thresholds SHALL be looked up by strategy id.

#### Scenario: Trilateration keeps the existing behaviour
- **GIVEN** the trilateration strategy with default thresholds (0.35 enter, 0.55 exit) and a spread below 4.0 m
- **WHEN** confidence goes 0.60, 0.30, 0.45, 0.60 (held for 1.0 s)
- **THEN** the states are tracking, degraded, degraded, tracking

#### Scenario: Spread degrades gridBayes
- **GIVEN** the gridBayes strategy in state tracking
- **WHEN** spread becomes 4.5 m with confidence 0.8
- **THEN** the state is degraded at once, and it returns to tracking only after confidence 0.7 or more and spread 3.0 m or less have held for 1.0 s

#### Scenario: Manual position
- **GIVEN** the state is degraded
- **WHEN** the customer scans an anchor
- **THEN** the state is tracking with no halo until a confident estimate arrives

#### Scenario: Unknown position
- **GIVEN** the positioning pipeline reports an unknown position
- **WHEN** the tick is processed
- **THEN** the state is unknown, the halo radius is absent and off-route evidence is cleared

### Requirement: Aisle switches use hysteresis
WHILE aisle behaviour is enabled and a posterior is available, the iOS navigation session SHALL keep a current aisle that changes only WHEN the candidate aisle (highest probability, ties by lower id, id greater than 0) has a probability of at least `aisleSwitchEnterProbability` and at least `aisleSwitchMargin` above the current aisle's probability continuously for `aisleSwitchHoldSeconds`, SHALL adopt the first candidate without hold WHEN no current aisle exists and its probability reaches `aisleSwitchEnterProbability`, SHALL drop the current aisle WHEN its probability stays below `aisleLostProbability` for `aisleSwitchHoldSeconds`, SHALL freeze while the state is degraded, and SHALL clear it WHEN the state is unknown. Every change of the current aisle SHALL be counted.

#### Scenario: Sustained switch
- **GIVEN** the aisle flag is enabled and current aisle 3 and a posterior of 0.7 for aisle 5 and 0.3 for aisle 3
- **WHEN** ticks every 0.5 s arrive for 2.0 s
- **THEN** the current aisle is 5 at t = 2.0 s and the switch count is 1

#### Scenario: Oscillating posterior
- **GIVEN** the aisle flag is enabled and current aisle 3 and a posterior alternating between 0.55 for aisle 5 and 0.55 for aisle 3
- **WHEN** 20 seconds of ticks arrive
- **THEN** the current aisle stays 3 and the switch count is 0

#### Scenario: Degraded freezes the tracker
- **GIVEN** the aisle flag is enabled and current aisle 3 and the state degraded
- **WHEN** a posterior of 0.9 for aisle 5 arrives for 10 seconds
- **THEN** the current aisle stays 3

### Requirement: Aisle posterior use is gated by calibration
The `aislePosteriorEnabled` flag SHALL default to false. It SHALL gate the aisle tracker, the off-route aisle condition and all navigation and UI behaviour that trusts the posterior. It may be enabled for a strategy and pipeline revision only after the held-out benchmark reports aisle expected calibration error at most 0.10 and spread coverage at least 0.68 with sample counts (provisional). Field use SHALL additionally require the team to confirm those criteria on real iPhone recordings.

#### Scenario: Flag off
- **GIVEN** a confident posterior and the default configuration
- **WHEN** navigation evaluates it
- **THEN** it makes no aisle claim and applies the distance, hold and position-quality rule without an aisle condition

### Requirement: Off-route evidence requires aisle evidence
The off-route aisle evidence condition SHALL hold automatically when aisle behaviour is disabled, no posterior is available, the estimate lies in an unlabelled junction or cross-aisle, or the posterior is suspended. Otherwise it SHALL hold WHEN the active route has no aisle (the set of aisle ids along the next `routeAisleLookaheadMeters`, sampled every `routeAisleSampleStepMeters` from the route progress, is empty) or the away-motion rule applies, and otherwise only WHEN the current aisle exists, is not in the route aisle set, and the probability mass of the route aisle set is below `offRouteAisleProbability`.

#### Scenario: Route through open area
- **GIVEN** the next 10 m of the route lie in cells with aisle label 0
- **WHEN** the customer is 5 m from the route for 3 seconds in state tracking
- **THEN** the aisle condition holds and one reroute happens after the hold time

#### Scenario: Mass inside the route aisle
- **GIVEN** the aisle flag is enabled and the current aisle is 5, the route aisle set is {3, 4}, and the posterior gives 0.3 to aisle 4
- **WHEN** the condition is evaluated with `offRouteAisleProbability` 0.25
- **THEN** it does not hold

#### Scenario: No current aisle in a labelled cell
- **GIVEN** the aisle flag is enabled, the projected point is in a labelled cell, the current aisle is absent and the posterior is available
- **WHEN** the condition is evaluated
- **THEN** it does not hold

At an unlabelled junction or cross-aisle the session SHALL clear the current aisle and any pending switch. While tracking, movement away from the stop in the correct aisle SHALL bypass the aisle condition after the remaining distance inferred from the current route projection before monotonic progress clamping increases by at least 2 m over 2.5 s of trusted projected samples (provisional). A confident conflicting aisle lock SHALL be cleared after 5 s of continuous trusted projected motion covering at least 2 m in a different labelled aisle (provisional). The session SHALL suspend posterior use until it agrees with the projected aisle for the aisle switch hold or a manual reset occurs. The distance, hold and position-quality rule still governs rerouting, and neither case advances the active stop.

#### Scenario: Cross-aisle at a junction
- **GIVEN** a posterior favouring aisle 3 and a projected point in an unlabelled cross-aisle
- **WHEN** navigation evaluates the tick with the flag enabled
- **THEN** the current aisle is cleared and the distance and hold rule applies without an aisle condition

#### Scenario: Correct aisle but walking away
- **GIVEN** the aisle posterior agrees with the route and trusted motion increases the remaining distance inferred from the current route projection before monotonic progress clamping by 2 m over 2.5 s
- **WHEN** the position is tracking and satisfies the normal off-route distance and hold
- **THEN** the aisle condition does not veto rerouting and the active stop is preserved

#### Scenario: Confident wrong-aisle lock
- **GIVEN** the current aisle is locked to the route aisle while trusted projected motion covers 2 m along a different labelled aisle for 5 continuous seconds
- **WHEN** navigation evaluates that evidence
- **THEN** the lock clears, the posterior is suspended and the distance and hold rule can reroute to the same stop

### Requirement: Navigation quality parameters have documented defaults
All thresholds of the position quality state machine, the aisle tracker, the aisle evidence rule, the away-motion and lock timings, and the halo SHALL be named constants in one `NavigationQualityConfig` value inside `StabilizedNavigationConfig`, selected by strategy id, each marked `// provisional` in a code comment. The defaults for trilateration SHALL be: confidence enter 0.35, exit 0.55, spread enter 5.0 m, exit 4.0 m; for gridBayes: confidence enter 0.50, exit 0.70, spread enter 4.0 m, exit 3.0 m. Common defaults: `qualityHoldSeconds` 1.0, `aisleSwitchEnterProbability` 0.6, `aisleSwitchMargin` 0.2, `aisleSwitchHoldSeconds` 2.0 s, `aisleLostProbability` 0.15, `offRouteAisleProbability` 0.25, `routeAisleLookaheadMeters` 10.0, `routeAisleSampleStepMeters` 1.0, `awayMotionSeconds` 2.5 s, `awayMotionMeters` 2.0 m, `aisleLockEscapeSeconds` 5.0 s, `aisleLockEscapeMeters` 2.0 m, `haloMinRadiusMeters` 2.0, `haloMaxRadiusMeters` 10.0. These values SHALL be changed only after the tuning procedure of the design (reliability table from replay output against a team-decided target) and by a delta of this requirement; no value SHALL be presented as validated before recorded walks exist.

#### Scenario: A threshold is retuned
- **GIVEN** the reliability table of a benchmark run suggests a different `confidenceExitDegraded` for gridBayes
- **WHEN** the value is changed
- **THEN** the constant, its comment, this requirement and `BASELINE.md` are updated in the same change

#### Scenario: Defaults are testable
- **WHEN** `NavigationQualityConfig.default` is read for both strategies
- **THEN** a unit test finds exactly the values above

### Requirement: Replay reports navigation quality metrics
The replay driver SHALL report, in addition to the existing metrics, `falseReroutes` (reroutes while the ground-truth marker is within `offRouteDistance` of the active route), `wrongAisleDetectionDelays` (seconds from the ground truth leaving the route's aisle set to the reroute), `degradedSeconds`, `unknownSeconds`, `qualityToggles` (changes of the quality state) and `aisleSwitchCount`, deterministically, and SHALL include them in the equality of replay metrics. Threshold tuning SHALL read per-tick confidence, spread, state, true aisle and estimated aisle from the replay output.

#### Scenario: Replaying twice
- **GIVEN** one recording and one strategy
- **WHEN** it is replayed twice
- **THEN** all new metrics are identical

#### Scenario: Reliability table
- **GIVEN** a replay output file with ticks of confidence, spread, state and aisle correctness
- **WHEN** `scripts/field/tune_quality_thresholds.py` runs on it
- **THEN** it prints correct-aisle rate and tick share per confidence bin of 0.1 and per spread bin of 1 m, and the same input gives the same output
