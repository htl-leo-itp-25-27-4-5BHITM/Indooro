## 0. Preconditions

- [x] 0.1 Check that `add-positioning-strategy-interface` (EP-05) is merged and read the final `PositionEstimate` field names (spread, confidence, aisle id, aisle probability, strategy id). Adapt the names in `NavigationEstimateQuality` (design D1) to them. If EP-05 is not merged, stop: this change has no input type. Erledigt: `PositionEstimate` (EP-05) hat `spreadMeters`, `aisleID: String?`, `aisleProbability`, `strategy`; `NavigationEstimateQuality.make(from:)` bildet darauf ab (Gang-Id `Int`, Posterior als Liste).
- [ ] 0.2 Check that `stabilize-ios-navigation-pipeline` and `fix-ios-contract-and-spec-drift` are merged and archived (their delta requirements define the two navigation requirements and the degraded-marker requirement modified here). If one is not archived, move its open field tasks to a follow-up change first and archive it; `openspec validate --strict` fails on a MODIFIED header that does not exist in `openspec/specs`.
- [x] 0.3 Check that `define-spatial-store-model` (EP-02) is merged and that the aisle label lookup per cell exists (design D4). If not, do groups 1 to 4 and 8 (trilateration only, empty aisle distribution) and leave group 5 and the aisle replay metrics for later. Geprueft: EP-02 liefert den Gang-Lookup nur in Python (`spatial/reference`); die Swift-Ableitung `SpatialAisles` (`Nav/SpatialAisles.swift`, Konformitaet gegen `spatial/vectors/aisles.json`) kommt in Task 4.1 aus dieser Aenderung. Die Gang-Logik laeuft gegen den injizierten `NavigationAisleLookup`; Tests nutzen zusaetzlich einen synthetischen Lookup.
- [x] 0.4 Re-read `NavigationSessionCore.swift`, `StabilizedNavigationConfig.swift`, `SnapshotTickAdapter.swift` and `NavigationReplay.swift` on current `main` and note changed line numbers in the design. Run `swift test` for `IndooroNavigationTests` first and record the green baseline. Gruen: `swift test` (IndooroNavigationTests) 256 Tests vor den Aenderungen.
- [x] 0.5 Run the replay of all committed recordings and scenarios and commit the metrics as the reference for task 1.4 (no behaviour change without quality input). Referenz sind die unveraenderten Golden Traces und `NavigationReplayTests` (der Standardpfad des Replays bleibt ohne Qualitaetseingang).

## 1. Configuration and quality input

- [x] 1.1 Add `NavigationQualityConfig` to `Nav/StabilizedNavigationConfig.swift` with all constants of the requirement „Navigation quality parameters have documented defaults“, per strategy id (`trilateration`, `gridBayes`), each with a `// provisional` comment.
- [x] 1.2 Add `NavigationEstimateQuality` (strategy id, confidence, spread radius, aisle distribution, posterior flag) in a new file `Nav/PositionQuality.swift`.
- [x] 1.3 Add the overload `tickUpdated(projected:confidence:at:trusted:quality:display:)` to `NavigationSessionCore`. With `quality == nil` and `display == nil` it SHALL call the existing code path unchanged.
- [x] 1.4 Test: replay every scenario of task 0.5 without quality input and assert all metrics equal the reference (scenario „No quality input“).
- [x] 1.5 Test: `NavigationQualityConfig.default` equals the documented values for both strategies (scenario „Defaults are testable“).
- [x] 1.6 Add the trilateration spread mapping `1.5 + 2.0 · residual + 3.0 · (1 − geometryScore)` in `SnapshotTickAdapter.swift` and carry residual and geometry score from the solver result. Test the scenarios „Trilateration spread“ and „Trilateration has no aisle posterior“.

## 2. Position quality state machine

- [x] 2.1 Implement the states `unknown`, `degraded(cause)` and `tracking` and the transition rules in `Nav/PositionQuality.swift` as a pure struct with an injected time.
- [x] 2.2 Replace the two-level `isLowConfidence` logic in `NavigationSessionCore` by the state machine. Keep `isLowConfidence` as `state != tracking` for the existing UI bindings.
- [ ] 2.3 (Lokal: macOS/Xcode) Publish the state, the halo radius (clamped spread, absent unless degraded) and the status message from `NavigationSession.swift` (`indooroApp/Utilities`). Geschrieben, nicht gebaut: `positionQuality` und `haloRadiusMeters` in `NavigationSession.swift` aus dem Core; der Qualitaetseingang wird nicht an den Core gegeben (siehe BASELINE.md, Befund).
- [x] 2.4 Test: trilateration thresholds with confidence 0.60, 0.30, 0.45, 0.60 (scenario „Trilateration keeps the existing behaviour“).
- [x] 2.5 Test: gridBayes spread degrade and recovery after the hold time (scenario „Spread degrades gridBayes“).
- [x] 2.6 Test: unknown position clears off-route evidence and halo (scenario „Unknown position“). Use the `PositionDisplay.unknown` value of `fix-positioning-pipeline-defects` when it is merged; otherwise a local stub and a note in the PR. Genutzt: `PositionDisplay.unknown` aus EP-04.
- [x] 2.7 Test: manual position and anchor scan give tracking without halo (scenario „Manual position“).
- [x] 2.8 Test: status messages for the three causes and clearing on exit (scenarios „Wide spread alone degrades“, „Confidence recovers between thresholds“).

## 3. Aisle tracker

- [x] 3.1 Implement `Nav/AisleTracker.swift` (candidate, margin, hold, lost rule, freeze while degraded, clear on unknown, switch counter) as a pure struct.
- [x] 3.2 Wire the tracker into `NavigationSessionCore` and publish `currentAisleID`.
- [x] 3.3 Test: sustained switch at t = 2.0 s and count 1 (scenario „Sustained switch“).
- [x] 3.4 Test: oscillating posterior over 20 s gives count 0 (scenario „Oscillating posterior“).
- [x] 3.5 Test: degraded state freezes the tracker (scenario „Degraded freezes the tracker“).

## 4. Off-route with aisle evidence

- [x] 4.1 Compute the route aisle set along the lookahead from the route progress with the aisle lookup of EP-02 (design D4). `NavigationSessionCore.routeAisleSet()` uses the injected `NavigationAisleLookup`; `SpatialAisles` (`Nav/SpatialAisles.swift`, port of `spatial_model.py::_aisles`, 1-based list index as integer label, 0 outside aisles) supplies it and is tested against every `aisles`/`aisleAt` vector without layout `boundary` (`SpatialAisleVectorTests`, same skip list as `SpatialAccessVectorTests`) plus a core integration test. Not covered: layout `boundary` (EP-02 divergence, like `ShelfAccessCells`); wiring the lookup into `NavigationSession.swift` stays with the app plumbing (2.3/6.x, Lokal: macOS).
- [x] 4.2 Extend `evaluateOffRoute` with the quality state and the aisle evidence condition. Without an aisle distribution the rule SHALL equal the current rule. Gate all aisle behaviour with `aislePosteriorEnabled` (default off) and test disabled and uncalibrated strategies, including trilateration. Add tests for junctions, walking away in the correct aisle, and bounded escape from a confident wrong-aisle lock. (Gegen injizierten Lookup; Tests mit synthetischem Lookup.)
- [x] 4.3 Test: route through open area (scenario „Route through open area“).
- [x] 4.4 Test: mass inside the route aisle, no current aisle (scenarios „Mass inside the route aisle“, „No current aisle in a labelled cell“).
- [x] 4.5 Test: lateral noise inside the route's aisle gives no reroute in 10 s (scenario „Lateral noise inside the route's aisle“).
- [x] 4.6 Test: wrong aisle with posterior gives one reroute at t = 4.5 s (scenario „Wrong aisle with a posterior“).
- [x] 4.7 Test: the existing scenarios „Short detour“ and „Wrong aisle“ without aisle information keep their results; off-route during weak signal gives no reroute.

## 5. Replay metrics and tuning script

- [x] 5.1 Add `falseReroutes`, `wrongAisleDetectionDelays`, `degradedSeconds`, `unknownSeconds`, `qualityToggles` and `aisleSwitchCount` to `NavigationReplay` metrics and to the equality of replay metrics. Add per-tick confidence, spread, state, true aisle and estimated aisle to the replay output.
- [x] 5.2 Test: replaying one recording twice gives identical new metrics (scenario „Replaying twice“).
- [x] 5.3 Add `scripts/field/tune_quality_thresholds.py` (standard library only): reliability table per confidence bin of 0.1 and per spread bin of 1 m from replay output, deterministic output.
- [x] 5.4 Add `scripts/field/test_tune_quality_thresholds.py` with a small committed fixture (scenario „Reliability table“) and run `python -I -m unittest discover scripts/field`.
- [x] 5.5 Document the tuning procedure and the team decision on the target reliability `P_target` in `docs/engineering` or the design (open question of the design). Do not choose a value without the team.

## 6. Map UI (SwiftUI)

- [ ] 6.1 (Lokal: macOS/Xcode) Extend the existing low-trust ring in `UserLocationMarker.swift` with the clamped spread radius and specified fill. Pass the radius from `MapView.swift`. Draw the precise marker and the heading arrow only in `tracking`.
- [ ] 6.2 (Lokal: macOS/Xcode) Add the VoiceOver label „Standort ungefähr, Genauigkeit etwa <n> Meter“ with `n` rounded up.
- [ ] 6.3 (Lokal: macOS/Xcode) Show the banner with the status message and the action „Position setzen“ in `degraded` and `unknown`. Keep the action behaviour („Tap setzt Ziel“ disabled).
- [ ] 6.4 (Lokal: macOS/Xcode) Show „So findest du es:“ with the shelf description in the tour panel and the target card in `degraded` and `unknown` (`ShoppingFeatureViews.swift`, `ShelfLocationDescriptor`). Keep the route line.
- [ ] 6.5 (Lokal: macOS/Xcode) Add snapshot or UI tests for the scenarios „Two beacons visible“, „Wide spread with high confidence“, „Confidence recovers“, „Debug mode“, „Unknown position“, „Degraded during a tour“ and „Tracking“.
- [ ] 6.6 (Lokal: macOS/Xcode) Check the screens with Dynamic Type at the largest size and with VoiceOver in the simulator.

## 7. Device check

- [ ] 7.1 (Gerät: iPhone + Beacons) Walk the pilot route with the `gridBayes` flag off and on after EP-06 is merged. Record each walk and replay it with the new metrics. Report the reliability table. Do not state a result before the walk exists. Capture real iPhone recordings covering junctions, walking away and a wrong-aisle lock for the field calibration check.
- [ ] 7.2 (Mensch: acceptance of D7a is not met for `trilateration`; the team decides `P_target`, the largest degraded share and the spread constants before this change can be archived. Team entscheidet über `P_target` und passt die Schwellen nur nach der Tuningregel des Designs an; jede Änderung als Delta der Anforderung „Navigation quality parameters have documented defaults“.)

- [ ] 7.3 (Mensch) Review the held-out benchmark and the real recordings against the provisional aisle expected calibration error and radius coverage criteria. Enable the aisle flag for field use only after both pass for the same strategy and pipeline revision.

## 8. Verification and hand-over

- [ ] 8.1 Run `swift test` for all IndooroKit test targets and the field script tests. All green.
- [ ] 8.2 Run `npx -y @fission-ai/openspec@1.3.1 validate use-aisle-confidence-in-navigation --strict`.
- [ ] 8.3 Update `BASELINE.md` and `docs/engineering/status` with the new replay metrics (no field values without a walk).
- [ ] 8.4 Record the open points in the PR: names from EP-05, `P_target`, device walk not done, and the unmet acceptance (design D7a, team decision on the trilateration spread constants).
- [ ] 8.5 Archive the change only after the device check (group 7) is done or explicitly moved to a follow-up change.
