## Why

The app finds the store of a heard beacon only online: `GET /mobile/stores/by-beacon` (live path `BeaconManager.handleDetectedStoreBeacon`, flagged path `StoreDetectionService` with `APIStoreDetectionBackend`). A non-404 failure is only logged (`StoreDetectionService.lookup`, `catch` branch) and the next sample retries, so inside a store without usable data nothing happens: no store is detected, no layout is chosen, although the app may hold a verified offline package of exactly that store (EP-74).

Verified in the code (2026-12-07):

- EP-74 stores the `beacons` part per store (`OfflinePackageStore`, file `beacons.json`, verified by hash) but nothing reads it. Its proposal lists "use of the `beacons` part" as split off to this change.
- The `beacons` part is `{storeId, beacons: [{beaconCode, uuid (32 lowercase hex), major|null, minor|null}]}` (`api/openapi/indooro-mobile.yaml` `OfflineBeaconEntry`; `OfflinePackageBuilder.beacons`): only ACTIVE beacons of that store, `major`/`minor` `null` for UUID-only registrations. It has no store name.
- The store summary is NOT in the package. `StoreByBeaconResponse` needs a `MobileStoreSummary` (`id`, `storeCode`, `name`, `city`); the layout part has only `storeId`, the catalogue part only `storeId` and `storeCode`; the manifest has the store id. A name for the UI cannot be derived from the stored parts, and `OfflinePackageStore` keeps no other store data.
- Server resolution (`MobileStoreService.resolveBeacon`): exact identity `uuid:major:minor` among ACTIVE beacons first; without an exact match only a UUID-only registration answers ("a beacon with another major or minor must not be picked"); nothing found gives 404. The offline rule must mirror this.
- `matchedBeacon.beaconId` of `StoreByBeaconResponse` is a server database id that the package does not contain. No code outside tests reads it (`grep -rn "matchedBeacon\|\.beaconId" indooroApp Packages`), so a documented placeholder is safe.
- Portability: `StoreDetectionBackend`, `BeaconIdentity` and `StoreDetectionService` live in `IndooroPositioning` (Apple only, absent from the Linux `coreOnly` set in `Package.swift`). `IndooroOfflinePackage` and `IndooroModels` (which holds `StoreByBeaconResponse`, `MobileStoreSummary`) are portable and tested by the `swift-linux.yaml` job. The resolution logic therefore goes into `IndooroOfflinePackage`; only a 30-line adapter is Apple-only.
- EP-73 (`add-store-entrance-detection`, `StoreEntryTracker`) decides activation from lookup results; an offline answer is just another lookup result and must pass the same gate.

## What Changes

- Portable (`IndooroOfflinePackage`, Linux CI): `OfflineStoreSummary` (Codable copy of the store summary) and a sidecar file `store.json` in each stored set, written with `OfflinePackageStore.saveStoreSummary` and carried over by `replaceSet` (client data like `meta.json`, not part of the verified set). `OfflineBeaconIndex`: built in memory from the verified `beacons` parts, resolves `(uuid, major, minor)` with the server rules, a recency rule when several packages contain the beacon, an age limit (provisional 30 days), and exposes the UUID set. `OfflineStoreDetectionFallback`: online first; the offline answer is used only after a connectivity failure (same classes as EP-74 search: offline, timeout and other transport errors, 502/503/504) or after a provisional online deadline of 4 s; never after 404, 400, 409 or a decoding error; an offline miss rethrows the original error so behaviour without a package is unchanged.
- Apple (`IndooroPositioning`, `(Lokal: macOS/Xcode)`): `OfflineAwareStoreDetectionBackend: StoreDetectionBackend` wrapping `APIStoreDetectionBackend` with the fallback, `detectionUUIDs()` falls back to the UUIDs of the index. `Package.swift`: `IndooroPositioning` depends on `IndooroOfflinePackage`.
- App wiring (`(Lokal: macOS/Xcode)`): the live path `BeaconManager.handleDetectedStoreBeacon` uses the same fallback on a connectivity failure and feeds the result into `applyDetectedStore` (and so into the EP-73 entry decision); the coordinator of EP-74 saves the store summary next to each synced package and rebuilds the index after each sync.
- No server, contract or data-format change: the alternative of adding a store summary to the `beacons` part is recorded as an open question.

## Capabilities

### New Capabilities

none

### Modified Capabilities

- `ios-offline-store-package` (capability of the unarchived change `add-ios-offline-store-package-client`, not yet in `openspec/specs/`): ADDED requirements for the stored store summary and the offline beacon resolution.
- `mobile-store-detection`: ADDED requirements for the fallback order and for privacy of offline detection. No existing requirement is modified, so there is no collision with the MODIFIED requirement "iOS applies store lookup results to the layout" and the ADDED requirements of `add-store-entrance-detection` (EP-73), which stay as they are.

## Impact

- Swift new (portable): `Sources/IndooroOfflinePackage/OfflineStoreSummary.swift`, `OfflineBeaconIndex.swift`, `OfflineStoreDetectionFallback.swift`, tests under `Tests/IndooroOfflinePackageTests/`. Edited (portable): `OfflinePackageStore.swift` (sidecar write, read, carry-over in `replaceSet`), `OfflinePackageText.swift` only if a string is needed (none planned: no new UI text).
- Swift Apple: `Sources/IndooroPositioning/OfflineAwareStoreDetectionBackend.swift`, `Package.swift` (dependency of `IndooroPositioning`; shared with EP-75, EP-76), `indooroApp/Managers/BeaconManager.swift`, `indooroApp/Managers/OfflinePackageCoordinator.swift` (EP-74 task 4.2, may not exist yet).
- API/contract: none. Migrations: none. Dependencies: none new.
- Dependencies by EP id: hard EP-74 (`OfflinePackageStore`, sync engine and layout choice are merged in `IndooroOfflinePackage`; its app wiring `indooroApp/Managers/OfflinePackageCoordinator.swift`, EP-74 task 4.2, tagged `(Lokal: macOS/Xcode)`, is NOT built yet). Soft EP-73 (entry decision, merged), EP-14 (beacon identity unification may add fields; additive), EP-75 and EP-76 (`Package.swift`), EP-114 (audit of beacon moves; unrelated code, same domain event).
- Staging of the dependency (decided in review): the portable core and the Apple adapter (tasks groups 1 to 4) need only the merged EP-74 core and run now; only the app wiring (group 5) needs the unbuilt coordinator. `status: ready` therefore stays correct for the cloud work; group 5 starts only after EP-74 task 4.2 exists. Until then the feature is inert (nothing writes `store.json`), which is safe: packages without a summary are not used.
- Cloud class 2: the whole resolution and its tests run on Linux; Xcode build, adapter tests, wiring and a device check are tagged.
- Size: core about 350 lines, tests about 450, adapter and wiring about 120.
- NOT in this change: choosing between several stores by signal strength (EP-73 does); a cross-store beacon directory from the server; any new UI text or label; background detection; geofencing; Android; changing `by-beacon`; adding fields to the package format; persisting readings.
