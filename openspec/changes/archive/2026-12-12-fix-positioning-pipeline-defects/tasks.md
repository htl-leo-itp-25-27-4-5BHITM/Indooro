## 0. Preconditions

- [x] 0.1 Check that `stabilize-ios-navigation-pipeline` code is on `main` (its tasks 1 to 11 and 13.x except 13.6 are done): `git log --oneline origin/main | head` and `grep -c "\[x\]" openspec/changes/stabilize-ios-navigation-pipeline/tasks.md`. Its delta is archived before this change is archived (see 10.3).
- [x] 0.2 Check the starting state: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` is green (402 tests, 2 skipped on macOS at audit time) and `cd .. && swift test` is green. Record the counts in the PR description. (Lokal: macOS/Xcode, or Linux once `port-navigation-core-to-linux` is merged: `git log --oneline origin/main | grep -i linux`.)
- [x] 0.3 Check whether `port-navigation-core-to-linux` (EP-01) is merged. If not, rebase on it before touching `SyntheticRecording.swift` (the duplicate under `Tests/IndooroNavigationCoreTests/` is deleted there). Command: `ls swift/indooro-EinkaeuferFinal/Positioning/Engine 2>&1` must say "No such file" after EP-01.
- [x] 0.4 Check which of `define-spatial-store-model` (EP-02) and `unify-beacon-registry-identity` (EP-14) are merged: `ls openspec/specs/spatial-store-model openspec/changes/archive | grep -i "spatial\|registry"`. Groups 1 to 7 do not need them; group 8 needs EP-02.

- [ ] 0.5 (Mensch: offen beim Abschluss) Before proceeding, confirm `stabilize-ios-navigation-pipeline` is archived. Compare the full blocks (requirement text and scenarios) for `Positioning pipeline parameters have documented defaults`, `RSSI samples are windowed and filtered per beacon`, and `iBeacon ranging measurements are stabilized` in `openspec/specs/mobile-positioning-navigation/spec.md` against the archived stabilize delta from which this change copied its starting text. If any block differs, or the archive is missing, stop and report the blocker. _Status: the stabilize delta is not archived; per CLOUD-ROUTINE 2b the blocks were compared instead, differences are listed in the PR under "Deviations" (the three blocks differ exactly by the additions of this change). Stays open until the humans archive in order._

## 1. Regression tests first (red)

- [x] 1.1 `Tests/IndooroNavigationTests/PositionAgeOutTests.swift`: build a pipeline on `TestLayouts.demoSupermarket(beaconSpacing: 8)`, feed 10 s of clean ranging from `SyntheticRecording`, then silence all beacons for 8 s; assert tick states `live` then `lastKnown` until 6.0 s then `unknown`. Fails to compile now (type missing): add only the type stub `PositionDisplay` so the tests fail at runtime.
- [x] 1.2 `Tests/IndooroPositioningTests/BeaconIdentityMatchingTests.swift`: cases from the spec scenarios (fallback inside same UUID, foreign UUID with colliding minor, layout beacon without UUID, name path with unmatched iBeacon identity, exact match wins, fallback order both/minor/major). Uses `BeaconCatalog(elements:)` with fixture elements.
- [x] 1.3 `Tests/IndooroPositioningTests/IBeaconMeasuredPowerTests.swift`: frame with byte 0xC5 gives −59; 24-byte frame gives nil; byte 0x00 and byte 0x7F are parsed but flagged invalid by the reference-RSSI function.
- [x] 1.4 `Tests/IndooroNavigationTests/ReferenceRSSITests.swift`: precedence table (layout value, byte, advertised level, default) and `rssiDistance` for −59 dBm reference at −59 dBm RSSI equals 1.0 m.
- [x] 1.5 `Tests/IndooroNavigationTests/TimeConstantFilterTests.swift`: step response 63.2 % after one `tau`, rate independence (1 × 2.0 s versus 4 × 0.5 s within 0.01 dB), first sample initialises, `reset()`, `dt` clamp at the stale age, determinism. Expected values from the spec scenarios (−76.32 dB, 3.45 m).

## 2. Position ages out (D1)

- [x] 2.1 `Nav/StabilizedNavigationConfig.swift`: add `positionHoldSeconds: TimeInterval = 6.0 // provisional` to `BeaconPositioningConfig`.
- [x] 2.2 `Nav/PositioningPipeline.swift`: add `PositionDisplay` and `PositioningTick.display`; track `lastLiveAt`/`lastLivePoint`; edge rule resets estimator (`PoseFusionService.reset(to: nil)`) and `clearSolverSeed()` once; clear state in `clearSolverSeed`-adjacent reset paths. `swift test --filter PositionAgeOutTests` green.
- [x] 2.3 `Nav/NavigationReplay.swift`: `ReplayMetrics.unknownSeconds` and `maxLastKnownSeconds`, included in `==`; `ReplayTick.display`; extend the CSV only if `FieldExportTests` pins the header (then add the column at the end and update the test).
- [x] 2.4 Add the scenario `blackoutAgesOut` to `NavigationReplayTests` (20 s blackout, expect `unknownSeconds` about 14 s within one tick, `maxLastKnownSeconds <= 6.0`, 0 reroutes, first solution after the blackout equals the solved point, i.e. recovery without crawl); keep `longBlackout` expectations (`lowConfidenceToggles == 2`). _Note: `unknownSeconds` is about 12 s, not 14 s (20 s minus the 2 s stale age minus the 6 s hold); the test asserts 12 s +/- 1 s. On the non-circular fixtures `longBlackout` toggles low confidence a different number of times; the exact `== 2` expectation is kept on the legacy generator (`testOriginalStrictThresholdsStillHoldOnTheLegacyGenerator`)._
- [x] 2.5 `Pos/PositioningEngine.swift` (`handle(tick:)` around line 285): map `.lastKnown` to status `.searching` with the last point as `displayedPoint`, `.unknown` to `.searching` with nil; extend `PositioningEngineTests`.
- [ ] 2.6 `indooroApp/Managers/BeaconManager.swift` `publish(_:)`: switch on `tick.display`; `.unknown` sets `userPosition = nil` and `rawUserPosition = nil` (main thread; `MapView.swift:34` draws `userPosition ?? rawUserPosition`), `isTrusted` false for non-live; status text „Position unbekannt - Standort setzen oder QR-Code scannen“ via the existing status message path used by `untrustedPositionBanner` (`StoreMapPage.swift:774`). (Lokal: macOS/Xcode)
- [ ] 2.7 Verify the UI states with the simulator and the mock API: start tracking, stop beacons (debug mode „Ohne Ortung“ is not enough: use the recorder-driven replay or a test hook), check that the dot disappears and the banner text is shown. (Lokal: macOS/Xcode)

## 3. Identity matching (D6)

- [x] 3.1 `Pos/BeaconCatalog.swift`: add `BeaconMatch` and `match(_:)` with the restricted fallback; keep `explicitName(for:)` and `rangingName(for:)` as wrappers; add `acceptsNamePath(identity:)`. `swift test --filter BeaconIdentityMatchingTests` green.
- [x] 3.2 `Pos/PositioningEngine.swift`: use `match` for ranged beacons and `acceptsNamePath` before the name sample (line about 221); unmatched counter exposed on the engine for debug.
- [ ] 3.3 `indooroApp/Managers/BeaconManager.swift`: delete the private `matchingBeaconName(for:)`/`matchingBeaconName(uuid:major:minor:)` copies, call `BeaconCatalog(beacons: beacons).match(...)`; add `unmatchedBeaconCounts` and write the top five into `appendDebugLog`; apply `acceptsNamePath` in `didDiscover` (the frame with an unmatched iBeacon identity returns before the name path). (Lokal: macOS/Xcode)
- [x] 3.4 Extend `FieldExportTests`/`walk_report.py` expectations only if they depend on fallback matches: `grep -n "scan" scripts/field/walk_report.py` and run `python -I -m unittest discover scripts/field`. No change expected; record the result.

## 4. Measured power and reference RSSI (D7)

- [x] 4.1 `Pos/IBeaconAdvertisement.swift`: add `parse(_:)` returning identity and `measuredPowerDBm` (Int8 at index 24, valid −100...−20); `identity(fromManufacturerData:)` calls `parse`. Tests 1.3 green.
- [x] 4.2 `IndooroModels/LayoutData.swift`: optional `measuredPowerDbm: Int?` (`CodingKeys` key `measuredPowerDbm`); decoding tests in `LayoutDecodingTests` (absent, null, integer). `IndooroBeacon` gets `referenceRSSIDBm: Double?`; `BeaconCatalog(elements:)` fills it.
- [x] 4.3 `Nav/PositioningPipeline.swift`: pure `ReferenceRSSI.select(layout:advertisedByte:advertisedLevel:default:)`; `processRSSIWindow` uses it with the per-beacon dictionary from `BeaconMeasurementStore.syncBeacons` (extend its signature with an optional reference list; existing call sites keep compiling). Tests 1.4 green.
- [ ] 4.4 `BeaconManager.didDiscover` and `PositioningEngine.ingest`: pass the byte of the parsed frame into `RSSISampleBuffer.record(... txPower:)` (precedence 2 over the advertised level 3). Replace the private `DetectedStoreBeacon.init(manufacturerData:)` by the shared parser. (Lokal: macOS/Xcode)
- [x] 4.5 Recorder/replay: `measurement` lines already carry `txPower?`; confirm in `RecordingMetadataTests` that a recorded measured power replays with the same reference RSSI (round trip test).

## 5. Non-circular fixtures (D9)

- [x] 5.1 `Tests/IndooroNavigationTests/SyntheticRecording.swift`: add `SignalTruth` (reference −65 dBm, exponent 2.3, per-beacon offsets N(0, 1.5 dB) from the seeded `SplitMix64`, fast fading N(0, 3.5 dB), 0.5 s packets, 10 % loss, −95 dBm sensitivity), ranging aggregated per 1 s window; keep the old generator selectable as `.legacyCircular` only for the baseline comparison in 5.4.
- [x] 5.2 `SyntheticFixtureConstantsTests`: guard test (constants differ from `StabilizedNavigationConfig.default.beacon`), ranging-rate test (55 to 65 lines per beacon per 60 s).
- [x] 5.3 Re-run all `NavigationReplayTests` scenarios on the new generator, fix scenario parameters only where the generator semantics changed (sigma in dB instead of metres), keep intent; every threshold change is listed in a table in the PR description. _Note: thresholds changed on the new fixtures are listed with old and new values in BASELINE.md and the PR; the original strict values are kept as a test on the legacy generator._
- [x] 5.4 `NavigationFixtures/BASELINE.md`: new section „Fixtures ohne Zirkularität“ with old and new values for lag, jumps, stand jitter, reroutes per scenario and the text „Regressionswerte, keine Feldgenauigkeit“.
- [x] 5.5 If the duplicate `Tests/IndooroNavigationCoreTests/SyntheticRecording.swift` still exists (EP-01 not merged), apply the same change there or delete the duplicate in favour of the package copy and note it in the PR.

## 6. Time-constant filter (D2)

- [x] 6.1 `Nav/TimeConstantFilter.swift` (new) and `BeaconPositioningConfig.distanceFilterTimeConstantSeconds = 2.0 // provisional`, `filterKind` (`.timeConstant` default, `.kalman` legacy). Tests 1.5 green.
- [x] 6.2 `Nav/BeaconMeasurementStore.swift`: per (beacon, source) filter selection by `filterKind`; RSSI path filters dB then converts, ranging path filters `10·log10(accuracy)`; `expireStaleMeasurements` resets. Keep `BeaconMeasurementStoreTests` green for `.kalman`; add the same cases for `.timeConstant`.
- [x] 6.3 Replay A/B: run `NavigationReplayTests` scenarios with both kinds, print `REPLAY` reports for both, and write the comparison (lag, jumps, stationary jitter, reroutes) into `NavigationFixtures/BASELINE.md`. Decide the default only from this table; if `.timeConstant` is worse on `stationary60s` jitter, change `tau` and record why.
- [x] 6.4 Update the audit-derived lag note in `NavigationFixtures/BASELINE.md`: the 5 s and 15 s figures are arithmetic, not measurements.

## 7. Permanent spec and docs

- [x] 7.1 `openspec/specs/mobile-positioning-navigation/spec.md`: do NOT edit directly; the delta in this change is applied by archive. Verify header equality: `grep -n "^### Requirement: Blue Dot requires\|^### Requirement: Layout beacons are matched\|^### Requirement: Routes recalculate\|^### Requirement: Positioning quality targets" openspec/specs/mobile-positioning-navigation/spec.md` shows four hits.
- [x] 7.2 `swift/indooro-EinkaeuferFinal/TESTING.md`: document the new test classes and the unmatched-beacon debug line; `docs/NAVIGATION_REVIEW.md` status table: mark D1, D6, D7 as fixed with commit ids once merged.
- [ ] 7.3 `docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md` section 6 or 7: add the check „unmatched beacons list is empty or explained“ and „measured power of the beacons read from the frame“ to the post-session checklist. (Mensch: Protokoll-Eigner bestaetigt Wortlaut)

## 8. Shelf access cell (D13), after `define-spatial-store-model`

- [x] 8.1 Read the merged EP-02 spec and Swift API; add the shelf access-cell lookup and use it in `NavigationSessionCore.makeRoute` (destination node) and the tour planner. Names verified against the merged code, not assumed. _Linux part done and tested: `ShelfAccessCells` (access cell per spatial-store-model, conformance vectors), `NavigationStop.routeTarget` used by `NavigationSessionCore.makeRoute` and the tour planner, and `ShoppingStop.routeTarget` (IndooroModels). The EP-02 change defines the model as Python reference and vectors only (no Swift API existed), so the Swift derivation is added here. App wiring: see 8.1a._
- [ ] 8.1a Verify the `indooroApp/Managers/ShoppingListManager.swift` wiring (stop target resolution uses `ShoppingStop.routeTarget`): written but not built; and list a shelf without access cell as unreachable in the app (not done, see PR "Found, not fixed", design D6). (Lokal: macOS/Xcode)
- [x] 8.2 `Tests/IndooroNavigationTests/AccessCellRouteTests.swift`: access angle selects the south side, shelf without access cell is unreachable (`UnreachableShelfTests` pattern), centre point stays the map point.
- [x] 8.3 `Tests/IndooroNavigationTests/RouteEndpointDeterminismTests.swift`: 20 requests with differently ordered node insertion give the same node pair. Skip with `XCTSkip("EP-01 tie-break not merged")` until `port-navigation-core-to-linux` is merged, then remove the skip.

## 9. Verification and hand-over

- [x] 9.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` and `cd .. && swift test` green; on Linux the same after EP-01. _Status: IndooroKit `swift test` green on Linux (swift:6.2-noble, 383 tests, 2 skipped, 0 failures) after merging eng/integration; the root package `swift test` is macOS-only and green in the macOS CI run on 46f65ea8._
- [x] 9.2 `npx -y @fission-ai/openspec@1.3.1 validate fix-positioning-pipeline-defects --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
- [ ] 9.3 `xcodebuild build` Debug and Release as in `.github/workflows/ios.yaml`. (Lokal: macOS/Xcode)
- [ ] 9.4 Device check: walk 5 minutes with beacons and the debug recorder; cover one aisle without beacons for more than 8 s; confirm the dot disappears and returns without crawling, list the unmatched beacons seen, confirm measured-power bytes in the debug log. (Gerät: iPhone + Beacons)
- [x] 9.5 Update task checkboxes, write a short status note in the PR description (which groups merged, replay table, open device check), small logical commits pushed often on branch `eng/fix-positioning-pipeline-defects`.

## 10. Archive

- [x] 10.1 Confirm all tasks are done or explicitly moved to a follow-up change. _Status: all remaining open tasks are tagged (Lokal/Geraet/Mensch) or 0.5 (stays open per CLOUD-ROUTINE 2b); they are not follow-up moves but wait for the humans._
- [x] 10.2 Re-run `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 10.3 Archive only after `stabilize-ios-navigation-pipeline` is archived (move its outstanding field tasks to a follow-up first if needed): `npx -y @fission-ai/openspec@1.3.1 archive fix-positioning-pipeline-defects`. (Mensch: Reihenfolge der Archivierung bestaetigen)
