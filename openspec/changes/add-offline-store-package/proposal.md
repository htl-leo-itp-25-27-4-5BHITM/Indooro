## Why

The shopper app is meant to work inside a store where mobile coverage is often poor, but the server gives it no cheap way to check "is my offline copy still current?" and no copy of the data other than the layout. Verified today:

- The layout is the only store data with revalidation: `GET /api/mobile/stores/{storeId}/layout/current` (`MobileStoreResource.getCurrentLayout`) answers `304` on a matching `If-None-Match` (ETag = SHA-256 of `layoutId:activatedAt`, `LayoutEtag.ofActiveLayout`). The iOS client does not use it: `grep -rn "If-None-Match\|etag" swift/indooro-EinkaeuferFinal --include=*.swift` finds nothing, so every start downloads the layout again (`LayoutRepository.loadStoreLayout`), and the offline copy (`LayoutCacheStore`, one raw file per store) is only a fallback after a failed request.
- Beacon data for one store is not available as a unit. The app reads `GET /api/mobile/stores/beacon-identities` (all UUIDs of all stores, `BeaconRepository.listActiveAssignedMobileUuids`) and `GET /api/mobile/stores/by-beacon` (one lookup per beacon). Without network the app cannot resolve a beacon identity to a store (`StoreDetectionService`).
- Product data is online only. `GET /api/products` returns at most 500 documents (`ProductResource.getAllProducts` clamps `size` to 1..500, no paging) and `GET /api/products/search` needs OpenSearch. There is no store-wide catalogue download, so search, shelf lookup and routing to a product cannot work offline (the app has `ProductSearchStoreTests.testOfflineShowsConnectionTextWithoutRetry`, i.e. offline shows only a connection message).
- The three data kinds are fetched by different routes at different times; there is no single version that says "this set of layout, beacons and catalogue belongs together".
- Audit `docs/engineering/audit/03-backend-and-digitalization.md` section 1.3 documents the mobile fetch path; findings `PERF-26` and `PERF-29` (cited by the layout route in `openspec/specs/shared-api/openapi.yaml`) are the origin of the layout ETag.

## What Changes

- New public read routes under `/api/mobile/stores/{storeId}/offline-package` (same route family and the same anonymous boundary as the layout route):
  - `GET .../offline-package/manifest`: format id, store id, `packageVersion`, and one entry per part (`layout`, `beacons`, `catalogue`) with `version` (SHA-256 of the exact served bytes), `bytes`, `count` and, for the catalogue, `truncated`. ETag = `packageVersion`; `If-None-Match` answers `304` (the cheap "delta check").
  - `GET .../offline-package/parts/{part}`: one part as canonical JSON bytes (sorted keys, compact), ETag = part version, `304` on match. A client downloads only parts whose `version` differs from its stored copy.
- Part contents: `layout` is the body of the existing layout route (`MobileLayoutResponse`) so the app decoder works unchanged; `beacons` lists the active beacons assigned to the store (`beaconCode`, normalised `uuid`, `major`, `minor`); `catalogue` lists the store's own products (`id`, `name`, `price`, `layoutCode`) up to the 10 000-document limit of the existing store reader, with an explicit `truncated` flag.
- Bounded cost: the catalogue part is built from OpenSearch by paging and kept in a small in-memory cache with a short time to live and a store limit, so manifest polling does not scan the index every time.
- Failure behaviour: if OpenSearch is down, the manifest and the catalogue part answer `503` with `Retry-After`; the layout and beacons parts do not depend on it.
- Contract: `openspec/specs/shared-api/openapi.yaml` gets both routes and their schemas, consumer `none` until a client uses them, and generated types are refreshed.
- Documentation of the client rules (verify hash, replace the stored package only as a whole set) in the new capability spec.

## Capabilities

### New Capabilities

- `mobile-offline-store-package`: versioned per-store package (layout, beacons, catalogue excerpt) with manifest, part routes, ETag and delta check, limits and failure behaviour.

### Modified Capabilities

- None. The existing layout route and its requirement "Mobile current-layout route is public" (`store-layout-management`) stay unchanged; the new routes are added to the "fixed set of anonymous routes" of `ios-backend-integration` only by the client change that starts using them (see Impact).

## Impact

- Backend, new files only: `backend/indooro_server/src/main/java/at/htl/resource/mobile/MobileOfflinePackageResource.java`, new package `at.htl.service.offline` (`OfflinePackageService`, `OfflinePackageBuilder`, `CanonicalJson`, `StoreCatalogueExcerptReader`, `CatalogueExcerptCache`, DTO records). It reads through `MobileStoreService.getCurrentLayoutWithEtag`, `BeaconAssignmentRepository.listActiveByStoreId` and `StoreRepository` without changing them. Config keys in `application.properties` (`indooro.offline-package.*`).
- No Flyway migration, no new dependency, no change to `OpenSearchService`, `StoreProductSource`, `MobileStoreService`, `LayoutEtag` or the layout route.
- Contract: `openspec/specs/shared-api/openapi.yaml` and generated types (`npm run contract:types`). `api/openapi` and generated types follow the "one change at a time" rule of `backlog.yaml` lane notes.
- Depends on: nothing hard. Soft EP-14 (beacon registry becomes the identity source, enriches the mobile layout at read time: the layout part uses a content hash of the served body, so it follows automatically), soft EP-15 and EP-21 (catalogue fields; a `productKey` would be added to the catalogue part by EP-21, additive), soft EP-20/EP-16 (layout versions; no coupling). Lane `backend-shopper` (defined by EP-38 on its branch; if that change is dropped the first merged shopper change adds the lane). Shares `openapi.yaml` with every contract change.
- Cloud class 1: unit and resource tests on Linux, OpenSearch service container for the integration test (as `StoreIsolationOpenSearchIntegrationTest`).
- NOT in this change: any iOS or Android code (client store, atomic replace, offline search, UI "Stand vom ..."): a follow-up change in the `swift` lane, to be queued as an idea by the orchestrator (suggested id `add-ios-offline-store-package-client`); recipes, upsell data and images (not part of the package); a cross-store beacon-to-store directory for offline store detection (open question); push or background refresh; compression settings; per-device quotas or rate limiting of GET routes; any change to the `released` rule of the store list.
