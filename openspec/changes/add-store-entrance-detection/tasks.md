## 0. Preconditions

- [x] 0.1 Confirm lane `swift`: no other swift-lane change is in progress; if EP-05 (`add-positioning-strategy-interface`) is in progress or merged, rebase on `eng/integration` first (both edit `indooroApp/Managers/BeaconManager.swift`). Create branch `eng/add-store-entrance-detection` from `eng/integration`.
- [x] 0.2 Re-read `swift/indooro-EinkaeuferFinal/indooroApp/Managers/BeaconManager.swift` (`handleDetectedStoreBeacon`, `applyDetectedStore`, `clearDetectedStore`, `loadStoreLayout(storeId:)`, `loadStoreLayout(for:identityKey:source:)`, `selectCurrentServerLayout`) and `Packages/IndooroKit/Sources/IndooroPositioning/StoreDetectionService.swift`; note renamed members in the design.
- [x] 0.3 Baseline: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && INDOORO_CORE_ONLY=1 swift test --filter IndooroNavigationTests` is green (Linux or macOS).

## 1. Tests first (core)

- [x] 1.1 Create `Packages/IndooroKit/Tests/IndooroNavigationTests/StoreEntryTrackerTests.swift` with the scenarios of the spec: three readings confirm (`entered` exactly once), readings 8 s apart, weak readings (-92), non-negative RSSI ignored, two stores heard equally (`none`), rival leads by the margin (`entered` for the leader), switch after 40 s silence, neighbour store while current is fresh (`none`), switch when the candidate leads by the margin, `left` after 130 s then `none`, pinned store gives `suggested` once, pinned store is never `left`, unpin keeps the current store, `reset`, timestamp going backwards is clamped, a jump of 10 000 s forward gives one `left`, determinism (the same observation list twice gives the same decision list).
- [x] 1.2 Add a seeded property test in the same file (`SplitMix64` from `IndooroNavigationTestKit`, 200 random observation sequences over 3 stores): decisions never contain `switched` or `left` while pinned; `entered` is never returned while a store is current; `currentStoreId` equals the last `entered` or `switched` target unless `left` or `reset` happened.

## 2. Core implementation

- [x] 2.1 Create `Packages/IndooroKit/Sources/IndooroNavigation/StoreEntry/StoreEntryConfig.swift` (`StoreEntryConfig` with the defaults of design D2, each with the comment "provisional, not measured").
- [x] 2.2 Create `Packages/IndooroKit/Sources/IndooroNavigation/StoreEntry/StoreEntryTracker.swift` (`StoreEntryObservation`, `StoreEntryDecision`, `StoreEntryTracker` per design D2 and D3; Foundation only, no timers, no I/O).
- [x] 2.3 Run `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && INDOORO_CORE_ONLY=1 swift test --filter StoreEntryTrackerTests`; all green. Run `INDOORO_CORE_ONLY=1 swift test` for the full portable set.

## 3. App wiring (Lokal)

- [ ] 3.1 (Lokal: macOS/Xcode) In `BeaconManager.swift` add `private var storeEntryTracker = StoreEntryTracker()` and an in-memory `[String: UUID]` mapping beacon key to store id (not persisted); add a method that feeds ranged and advertised store beacons with a known mapping (using the same -95 floor value only for the lookup; the tracker ignores non-negative RSSI).
- [ ] 3.2 (Lokal: macOS/Xcode) Change `applyDetectedStore`: register the mapping, feed the observation and act on the decision (`entered` or `switched`: set `detectedStore`, `activeStoreBeaconIdentityKey`, load layout with source `.beacon`, keep the pilot-build `suggestedPilotStore` branch; `suggested`: set new `@Published var suggestedStoreSwitch: MobileStoreSummary?`; `left`: clear `detectedStore` only). Call `tick(now:)` from the existing positioning tick.
- [ ] 3.3 (Lokal: macOS/Xcode) `loadStoreLayout(storeId:)` calls `pin(storeId)`; `selectCurrentServerLayout()` calls `pin(nil)`; 404 handling and cooldown stay unchanged; `clearDetectedStore` also calls `reset()` only when no store is pinned.
- [ ] 3.4 (Lokal: macOS/Xcode) Run the app target tests: `xcodebuild test -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO` (use the scheme and destination listed in `swift/indooro-EinkaeuferFinal/TESTING.md`); existing store-detection tests stay green. Verify by `git diff` that no `Info.plist`, `project.pbxproj` or entitlement line changed.

## 4. Device check and tuning

- [ ] 4.1 (Gerät: iPhone + Beacons) Walk toward and past an entrance with two stores' beacons reachable (or one store and a test beacon with an unknown UUID): the store is activated after a few seconds, not by a single weak reading; record the observed delay in the PR as `measured on device, n = <walks>`, not as a result for the team.
- [ ] 4.2 (Mensch: Team-Entscheid) Decide thresholds from recordings (`establish-pilot-field-measurement`), banner for `suggested`, and TD-16 (background detection). Until then the defaults stay "provisional".

## 5. Final verification

- [x] 5.1 `npx -y @fission-ai/openspec@1.3.1 validate add-store-entrance-detection --strict` passes.
- [x] 5.2 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && INDOORO_CORE_ONLY=1 swift test` green on Linux; `git diff --stat` shows only the files named in the proposal.
- [x] 5.3 Update `docs/engineering/CHANGE-BACKLOG.md` status line only if the team asks; do not tick tasks tagged Lokal, Gerät or Mensch without the real result. — entfällt beim Abschluss: Team hat keine Anpassung verlangt
