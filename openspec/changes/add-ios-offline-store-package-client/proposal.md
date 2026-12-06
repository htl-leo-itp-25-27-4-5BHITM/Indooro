## Why

`add-offline-store-package` (EP-41, backend, `ready`) adds `GET /api/mobile/stores/{storeId}/offline-package/manifest` and `.../parts/{part}` (parts `layout`, `beacons`, `catalogue`; version = SHA-256 of the served bytes). Its proposal excludes every client ("NOT in this change: any iOS or Android code (client store, atomic replace, offline search, UI "Stand vom ...")") and suggests this follow-up. Without it the routes are unused and the app still cannot search or route offline. Verified in the code:

- Layout offline copy: `LayoutCacheStore` (`IndooroPersistence/LayoutCacheStore.swift`) keeps one raw layout response per store and is only a fallback after a failed request (`LayoutRepository.loadStoreLayout`; the live path in `BeaconManager.loadStoreLayout` and `applyOfflineStoreLayoutIfAvailable` does the same). No `If-None-Match`/ETag use exists.
- Product data is online only. `ProductSearchStore.load` sends `ProductCollectionEndpoint` and shows the error text from `PilotHTTP.message(for:)` when offline (`ProductSearchStoreTests.testOfflineShowsConnectionTextWithoutRetry`). `searchProducts(layoutCodePrefixes:)` filters a fetched list by layout code prefix; there is no local catalogue.
- Routing needs no network once the layout is loaded: `ShoppingStopResolver.resolve` (`indooroApp/Managers/ShoppingListManager.swift`) maps `ShoppingListItem.layoutCode` to shelves of the loaded layout, `TourPlanner` orders them. What is missing offline is the layout of a store the app has not opened recently, and the product catalogue.
- Age display exists only for the layout cache: `BeaconManager.activeLayoutDescription` = "<Store> • Offline-Kopie vom <date>" (`offlineCopyDateFormatter`, `de_AT`).
- `Product` (`IndooroModels/Product.swift`) has `price: Double` (not optional); the package catalogue may carry a `null` price (EP-41 design decision 6).
- Package layout: `IndooroKit` builds on Linux only the targets `IndooroModels`, `IndooroNavigation`, `IndooroUpsell` (`coreOnly`); AD-7 requires pure logic in portable targets so cloud sessions can test it. `IndooroPersistence` and `IndooroNetworking` are Apple only.
- No SHA-256 implementation exists in `swift/` that works on Linux (CryptoKit is Apple only; the package has no crypto dependency).

## What Changes

- New portable target `IndooroOfflinePackage` (Foundation and `IndooroModels` only; builds and tests on Linux): wire types and validation of the manifest and the three parts (format id, 64-hex versions, recomputed `packageVersion`), a pure SHA-256 (`OfflineSHA256`, NIST vectors), the file store `OfflinePackageStore` (set-wise atomic replace through a staging directory, whole-set verification on load, corrupt set discarded, at most 5 stores, oldest evicted), the sync engine `OfflinePackageSyncService` (actor, transport protocol, manifest check, download of changed parts only, verify-then-replace, at most 3 attempts on version drift), the local catalogue search `OfflineCatalogueSearch`, the layout source choice `OfflineLayoutChoice`, and the age text `OfflineStandText` ("Stand vom ..."). German texts are in one file.
- `IndooroNetworking` (Apple only, new file `OfflinePackageEndpoints.swift`): `OfflinePackageManifestEndpoint`, `OfflinePackagePartEndpoint`, and `APIClientOfflinePackageTransport` that maps `APIError` to the transport errors of the core (404, 503, offline, other). No change to `Endpoint.swift` (no conditional request: the manifest is small and compared by `packageVersion`, see design D4), so no conflict with the `headers` change of EP-75.
- App wiring `(Lokal: macOS/Xcode)`: a coordinator that runs the sync after a store layout was applied and when the app becomes active (at most every 15 minutes per store, silent on failure); `BeaconManager.applyOfflineStoreLayoutIfAvailable` uses the newest valid layout (package or `LayoutCacheStore`); `ProductSearchStore` answers from the stored catalogue when the online request fails for lack of connection and a package exists; the "Stand vom" label in the layout description and in the search feedback; a note when the catalogue is `truncated`.
- Contract: the two routes get consumer `ios` in `openspec/specs/shared-api/openapi.yaml` and the Swift copy is regenerated (contract lane, own task group after EP-41 is merged). Specs: new capability `ios-offline-store-package`; `ios-backend-integration` gets the two routes in its fixed route list (MODIFIED).

## Capabilities

### New Capabilities

- `ios-offline-store-package`: sync, verification, storage, offline search, layout source choice and age display of the per-store package in the iOS app.

### Modified Capabilities

- `ios-backend-integration`: the fixed list of consumed routes gains `GET /mobile/stores/{storeId}/offline-package/manifest` and `GET /mobile/stores/{storeId}/offline-package/parts/{part}`.

## Impact

- Swift, new: `Packages/IndooroKit/Sources/IndooroOfflinePackage/*.swift` (about 9 files), `Tests/IndooroOfflinePackageTests/*.swift`, `Sources/IndooroNetworking/OfflinePackageEndpoints.swift`, `Tests/IndooroNetworkingTests/OfflinePackageEndpointTests.swift`, app `indooroApp/Managers/OfflinePackageCoordinator.swift`. Edited: `Package.swift` (portable library product, target and test target), `indooroApp/Managers/BeaconManager.swift` (offline layout choice, description, one trigger call), `indooroApp/Managers/ProductSearchStore.swift` (offline fallback), `indooroApp/Views/Components/ProductSearchFeedback.swift` (label), `indooroApp/Views/Main/ContentView.swift` (scene phase trigger), `swift/indooro-EinkaeuferFinal/TESTING.md`.
- Contract: `openspec/specs/shared-api/openapi.yaml` and the regenerated `api/openapi/indooro-mobile.yaml` (symlinked as `IndooroNetworking/openapi.yaml`): consumer flag only. One contract change at a time.
- Dependencies by EP id: hard EP-41 (routes, formats; implementation cannot start before it is merged). Soft EP-79 (list refresh by ids: online only; offline the stored place is used, stated there), EP-75 and EP-76 (same shared files `Package.swift`; whoever merges second rebases), EP-14 and EP-21 (the catalogue part may gain fields; additive, unknown keys are ignored), EP-44 (availability is not part of the package; an offline copy can list a product that is unavailable, stated in the UI note and in design D8).
- Shared files that can conflict (lane `swift`, one writing change at a time): `Package.swift`, `BeaconManager.swift`, `ProductSearchStore.swift`, `ContentView.swift`.
- Cloud class 2: the whole core and its tests run on Linux; Xcode build, adapter tests, UI wiring and a device check are tagged `(Lokal: macOS/Xcode)` or `(Gerät: iPhone)`.
- Size: core about 600 lines, tests about 700 lines, wiring about 250 lines. Split into two sessions: session 1 is the Linux part (task groups 0 to 2, about 1300 lines of mostly mechanical code and tests, over the usual 900 because SHA-256, store and sync engine belong together), session 2 the Apple part (groups 3 to 5, tagged `Lokal: macOS/Xcode`) done by a human or a macOS session. A larger follow-up is split off: offline store detection from stored packages (queue idea EP-89).
- NOT in this change: offline store detection or any use of the `beacons` part beyond storing and verifying it (EP-89); Android; background fetch or push; compression; a conditional request (`If-None-Match`); recipes, upsell data, images; mirroring the server search relevance (EP-42); product availability or relocation offline (EP-44); a cross-store beacon directory (open question of EP-41); any backend change; any legal text.
