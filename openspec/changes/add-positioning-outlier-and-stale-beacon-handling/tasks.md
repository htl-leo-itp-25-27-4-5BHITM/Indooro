## 0. Preconditions

- [ ] 0.1 Check that `fix-positioning-pipeline-defects` (EP-04) is merged into `eng/integration`: `grep -n "fix-positioning-pipeline-defects" docs/engineering/backlog.yaml` shows `status: merged`, and `grep -n "TimeConstantFilter\|PositionDisplay" -r swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation | head` finds both. If not merged, stop: this change edits the same four files and is written against the post-EP-04 text. Adjust names in this change's design (not in EP-04) if they differ.
- [ ] 0.2 Record the starting state: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` is green; write the test counts into the PR description. On Linux this needs the Swift toolchain (`swift --version`); if it is missing and cannot be installed, mark the swift lane closed and stop.
- [ ] 0.3 Confirm the helper names used below: `grep -n "public" Sources/IndooroNavigationTestKit/SeededRandom.swift Sources/IndooroNavigationTestKit/TestLayouts.swift` shows `SplitMix64(seed:)`, `nextUnit()`, `nextGaussian(sigma:)`, `TestLayouts.demoSupermarket(beaconSpacing:)`. Adapt the test code, not the helpers.
- [ ] 0.4 Create branch `eng/add-positioning-outlier-and-stale-beacon-handling` from `eng/integration`; commit per group and push often.

## 1. Tests first (red)

- [ ] 1.1 `Tests/IndooroNavigationTests/StaleClockTests.swift`: scenarios of the requirement "Measurement age is validated against clock steps" (backward step expires all, sample stamped 0.1 s after the tick is fresh with age 0, 1.9 s fresh and 2.0 s expired on a monotonic clock) against `BeaconMeasurementStore` (`@testable import IndooroNavigation`, pattern of `BeaconMeasurementStoreTests.swift`).
- [ ] 1.2 `Tests/IndooroNavigationTests/OutlierGateTests.swift`: scenarios "One isolated spike" (3.0 then 9.5 then 3.1 m, assert the value reaching `measurement(beaconName:source:)`), "Persistent step", "Walking speed is never gated" (both 0.35 s and 1.0 s cadence), "First reading and expired measurement", "Pending spike ages out", for both sources, with the flag on; plus one test that the flag off accepts 9.5 m directly.
- [ ] 1.3 `Tests/IndooroNavigationTests/SolverRejectionTests.swift`: scenarios of "Solver rejects one inconsistent beacon only with redundancy" using `BeaconPositionSolver(bounds:config:)` as in `LayoutAndGraphTests.swift` (line 30): five beacons plus 8 m spike, exactly three beacons, clean data identical on/off, reduced solution not clearly better (construct near-collinear beacons; if no construction gives the case, derive the input by a seeded search in the test and fix the found numbers as literals), tie by lowest name.
- [ ] 1.4 `Tests/IndooroNavigationTests/PositioningRobustnessPropertyTests.swift`: properties P1 to P8 of design D5 with `SplitMix64` seeds and 200 cases each. P5 bound and P1 bounds start as literals marked `// provisional` and are tightened or loosened only with a `BASELINE.md` entry (group 5).
- [ ] 1.5 Add the new config fields as stubs in `Sources/IndooroNavigation/StabilizedNavigationConfig.swift` (`outlierRejection` false, the other eight values of design D1 to D3) so the tests compile; they fail at runtime. `swift test --filter 'StaleClockTests|OutlierGateTests|SolverRejectionTests|PositioningRobustnessPropertyTests'` is red for the right reasons.

## 2. Clock-step-safe staleness (design D3)

- [ ] 2.1 `Sources/IndooroNavigation/BeaconMeasurementStore.swift`: `hasFreshMeasurement` and `expireStaleMeasurements` use the age window `[-clockSkewToleranceSeconds, staleMeasurementSeconds)`; `activeMeasurements` clamps `ageSeconds` to zero or more; clock-expired names are collected for diagnostics. `swift test --filter StaleClockTests` green; `swift test --filter BeaconMeasurementStoreTests` still green.
- [ ] 2.2 Check the other readers of `lastSeenAt`: `grep -n "lastSeenAt\|ageSeconds" -r Sources/IndooroNavigation Sources/IndooroPositioning` and confirm each either uses the store functions or clamps (the RSSI freshness score in `PositioningPipeline.processRSSIWindow` already clamps to 0...1). Record the result in the PR description.

## 3. Spike gate and solver rejection (design D1, D2)

- [ ] 3.1 `Sources/IndooroNavigation/BeaconMeasurementStore.swift`: `pending` state per `BeaconSourceKey`, `isSpike` as a pure static function, gate applied in `recordRanging` and `recordRSSI` before the filter, filter reset on confirmation, pending cleared in `expireStaleMeasurements`, `clearMeasurements` and `syncBeacons`. `swift test --filter OutlierGateTests` green.
- [ ] 3.2 `Sources/IndooroNavigation/BeaconPositionSolver.swift`: leave-one-out step after the regular solve, per-beacon residual helper, `droppedBeaconName` on `BeaconPositionEstimate`, minimum of three measurements, tie by lowest beacon name. `swift test --filter SolverRejectionTests` green; `swift test --filter LayoutAndGraphTests` still green.
- [ ] 3.3 `Sources/IndooroNavigation/PositioningPipeline.swift`: `PositioningDiagnostics`, `lastTickDiagnostics` filled each tick (gated, dropped, clock-expired), reset at the start of each tick. `PositioningTick` unchanged. Add a pipeline-level test in `OutlierGateTests` that a spiked tick sequence reports the diagnostics.
- [ ] 3.4 `swift test --filter PositioningRobustnessPropertyTests` green (P1 to P8). Any property that fails shows a real defect: fix the code, not the property; a loosened bound needs a `BASELINE.md` entry.

## 4. Replay metrics and scenarios

- [ ] 4.1 `Sources/IndooroNavigation/NavigationReplay.swift`: `ReplayMetrics.gatedMeasurements`, `droppedBeaconTicks`, `clockExpiredMeasurements`, appended to `==`; filled from `lastTickDiagnostics`; `ReplayTick` and the CSV unchanged (`FieldExportTests` stays green).
- [ ] 4.2 `Tests/IndooroNavigationTests/NavigationReplayTests.swift`: add the scenarios `walkOutliersGated` (the recording of `testIsolatedOutliersAddNoJumpsAndNoReroute` with `outlierRejection` on: 0 reroutes, `projectedJumps` and `maxProjectedStepMeters` not worse than the flag-off run, `gatedMeasurements > 0`), `walkCleanGated` (clean recording with the flag on: metrics equal to the flag-off run except nothing is gated), `allBeaconsStep` (all beacons step by 6 m at one tick: the position recovers within `outlierConfirmations` ticks plus the stale age, 0 reroutes), `clockBackStep` (recording with a timestamp step of −30 s: beacons expire, position recovers after the step, no NaN). Existing scenarios keep their expectations and run unchanged.
- [ ] 4.3 After EP-04 is merged: run the four new scenarios with `filterKind = .kalman` and `.timeConstant` and print the `REPLAY` reports (pattern of `report(_:_:)` in `NavigationReplayTests.swift`).

## 5. Baseline note and docs

- [ ] 5.1 `swift/indooro-EinkaeuferFinal/NavigationFixtures/BASELINE.md`: add a section "Outlier and stale handling (simulated)" with the flag-off and flag-on table of the replay scenarios (jumps, max step, reroutes, gated count, dropped ticks), the P5 bound found in 1.4, and the sentence "synthetic fixtures; regression values, not field evidence". Do not change existing rows.
- [ ] 5.2 `swift/indooro-EinkaeuferFinal/TESTING.md`: list the four new test classes and how to rerun a property test with a printed seed.
- [ ] 5.3 Do not edit `openspec/specs/mobile-positioning-navigation/spec.md` directly: the ADDED requirements are applied by archive.

## 6. Local and device (not required to merge)

- [ ] 6.1 Optional: `indooroApp/Managers/BeaconManager.swift` after `positioningPipeline.tick(...)` (line about 615): write `lastTickDiagnostics` into the existing `appendDebugLog` with `minInterval` 5 when it is not empty; no UI string. (Lokal: macOS/Xcode)
- [ ] 6.2 `xcodebuild build` Debug and Release as in `.github/workflows/ios.yaml`, and the root package `swift test`. (Lokal: macOS/Xcode)
- [ ] 6.3 Walk with the debug recorder, shield or move one beacon for 10 s, confirm in the log that it is gated or dropped and that the dot does not jump. No accuracy figure is claimed from this. (Gerät: iPhone + Beacons)
- [ ] 6.4 Decide the default of `outlierRejection` and the four open questions of design.md. (Mensch: Team-Entscheidung, nach dem ersten Benchmark-Baseline von EP-09)

## 7. Verification and hand-over

- [ ] 7.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` green (all targets), the new test classes listed in the PR description with their case counts.
- [ ] 7.2 `npx -y @fission-ai/openspec@1.3.1 validate add-positioning-outlier-and-stale-beacon-handling --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
- [ ] 7.3 Update the status of this change in `docs/engineering/backlog.yaml` and tick the tasks; short status note in the PR (groups merged, replay table, open local tasks), pushed on branch `eng/add-positioning-outlier-and-stale-beacon-handling`.

## 8. Archive

- [ ] 8.1 Confirm all tasks are done or moved to a follow-up (the default flip, if not decided).
- [ ] 8.2 `npx -y @fission-ai/openspec@1.3.1 archive add-positioning-outlier-and-stale-beacon-handling` after `fix-positioning-pipeline-defects` is archived. (Mensch: Reihenfolge der Archivierung)
