## Why

The idea "detect which store the shopper enters from beacon identities and select it" is mostly built. This change keeps only the gap (checked against the code on `eng/integration`, EP-73):

- Built and kept: public routes `GET /api/mobile/stores/by-beacon` and `GET /api/mobile/stores/beacon-identities` (spec `mobile-store-detection`); iOS ranging constraints for all store-detection UUIDs, lookup with RSSI floor -95 dBm, de-duplication and 15 s failure cooldown, layout load on result (`BeaconManager.handleDetectedStoreBeacon`, `applyDetectedStore`, `refreshStoreDetectionBeaconsIfNeeded`; portable copy `StoreDetectionService` in `Packages/IndooroKit/Sources/IndooroPositioning`, not wired into the app yet); manual store picker (`BeaconManager.loadStoreLayout(storeId:)`, `StoreMapPage`); persisted last store (`rememberLastSelectedStore`). Foreground only: the app asks `requestWhenInUseAuthorization` (`BeaconManager.swift` line 2111, Info.plist key in `MCindooroApp.xcodeproj/project.pbxproj`) and has no region monitoring, no background mode.
- The gap is the decision, not the lookup. `handleDetectedStoreBeacon` accepts one single reading of -95 dBm (a beacon heard through a wall, from the car park or from the neighbour store) and `applyDetectedStore` then switches the store and loads its layout immediately (source `beacon`, even over a store the shopper picked by hand when mode is `version`). There is no confirmation, no rule when two stores are heard at once, no rule for switching away from the current store, no notion of leaving, and the rule lives inside a 2 400 line `ObservableObject` where it cannot be tested on Linux (AD-7). The audit of the positioning pipeline and `mobile-store-detection` scenario "Beacon lookup is ambiguous" ask for "do not switch to a guessed store", which is not implemented.
- Dropped from the idea: region monitoring and background entry detection. That needs `Always` location permission, a background mode and a privacy notice, so it is a team decision (TD-16), not part of this change. No permission string, entitlement or Info.plist key changes here.
- Boundaries: EP-05 (strategy interface, wires `BeaconManager` to `PositionEstimating`; this change does not touch positioning); EP-41 (offline package; its cross-store beacon-to-store directory for offline detection is an open question there; this tracker takes a resolved store id, so a later offline directory can feed it unchanged); EP-14 / TD-1 (beacon registry identity; the tracker uses an opaque `beaconKey` string and a store id, so identity rules can change without touching it); `add-arrival-suggestion` (archived, within-store shelf prompt, unrelated).

## What Changes

- New pure Swift decision core `StoreEntryTracker` in `IndooroNavigation` (Foundation only, Linux testable): feeds on `StoreEntryObservation` (store id from the existing lookup, beacon key, RSSI, timestamp) and answers with `StoreEntryDecision` (`none`, `entered`, `switched`, `left`, `suggested`). Rules: confirmation by N readings inside a window above an enter threshold, rival margin when two stores are heard, switch rule, leave after silence, manual pin (manual choice is never overridden, only suggested). Injected time, no timers, no I/O, deterministic.
- `BeaconManager` uses it: the lookup stays as is (RSSI floor, de-duplication, cooldown) and only fills an in-memory map beacon key to store id; layout activation with source `beacon` happens only on `entered` or `switched`; `suggested` publishes a hint the picker can show; manual selection pins the tracker.
- Defaults (`confirmCount` 3, window 10 s, enter -85 dBm, rival margin 6 dB, leave 120 s, switch silence 30 s) are placeholders and are labelled "not measured"; they are tuned in a tagged device task, never presented as field results.
- No backend, API, contract, permission or Info.plist change. Nothing is stored or sent: the tracker keeps a few readings in memory only; the existing lookup request is the only network traffic and is not increased (it can only shrink).

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `mobile-store-detection`: MODIFIED "iOS applies store lookup results to the layout" (activation waits for confirmation); ADDED requirements for the entry decision rules, manual pin and the in-memory-only guarantee.

## Impact

- Swift lane `swift` (`swift/indooro-EinkaeuferFinal`): new `Packages/IndooroKit/Sources/IndooroNavigation/StoreEntry/StoreEntryConfig.swift`, `StoreEntryTracker.swift`; new tests `Packages/IndooroKit/Tests/IndooroNavigationTests/StoreEntryTrackerTests.swift`; changed `indooroApp/Managers/BeaconManager.swift` (`handleDetectedStoreBeacon`, `applyDetectedStore`, `clearDetectedStore`, `loadStoreLayout(storeId:)`). The second copy `swift/indooro-/` is a legacy tree and is not touched. `Package.swift` is not changed (the file goes into the existing portable target).
- Dependencies: none hard. Soft EP-05 (both edit `BeaconManager.swift`; start after it or rebase), soft EP-41 and EP-14 (see boundaries). Shared files that can conflict: `BeaconManager.swift` (EP-04, EP-05, EP-07 and others in the swift lane; one writing session at a time).
- Cloud class 2: core and tests run on Linux; the `BeaconManager` wiring, the macOS suites and the walk past a real entrance are tagged `(Lokal: macOS/Xcode)` and `(Gerät: iPhone + Beacons)`.
- Team decision: TD-16 (background entry detection needs Always permission; privacy). It does not block this change.
- NOT in this change: region monitoring, `requestAlwaysAuthorization`, background modes, push or local notifications on entry, GPS or geofence use, any backend or contract change, offline beacon-to-store directory (EP-41 follow-up), moving `StoreDetectionService` into the app (modernize-ios-client-architecture), threshold values from measurements (needs recordings, `establish-pilot-field-measurement`).
