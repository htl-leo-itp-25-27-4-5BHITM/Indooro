# mobile-offline-store-package Specification

## Purpose
Defines the anonymous offline store package: a manifest plus three canonical, hash-verified parts (layout, beacons, catalogue) per store, their caching and failure behaviour, and the rules for a client that stores the package. Backend: `backend/indooro_server/src/main/java/at/htl/resource/mobile/MobileOfflinePackageResource.java` and `.../service/offline/`; client library only: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroOfflinePackage`.
## Requirements
### Requirement: Store offline package manifest
The system SHALL expose `GET /api/mobile/stores/{storeId}/offline-package/manifest` as an anonymous read route. The response body SHALL contain `format` (constant `indooro-offline-store-package/1`), `storeId`, `packageVersion` and a `parts` array with exactly the entries `layout`, `beacons` and `catalogue` in this order, each with `name`, `version`, `bytes`, `count` (null for `layout`) and `truncated`. `packageVersion` SHALL be the hex SHA-256 of the UTF-8 text `indooro-offline-store-package/1\nlayout:<v>\nbeacons:<v>\ncatalogue:<v>\n` built from the part versions. The response SHALL carry a strong `ETag` equal to the quoted `packageVersion` and `Cache-Control: no-cache`, and SHALL contain no timestamp.

> **Status 2026-12-12 — PARTLY MET:** the backend routes are implemented (`MobileOfflinePackageResource`, `OfflinePackageService`) and answer 404 only for unknown or non-ACTIVE stores; the `released` flag is not checked (documented in the `OfflinePackageService` javadoc), so an unreleased store is served. No spec states this. The iOS app does not call the routes (see "Clients store the package as a verified set"). Tracked: none.

#### Scenario: Manifest of an active store
- **GIVEN** an active store with an active layout, three assigned beacons and 205 products
- **WHEN** a client requests the manifest
- **THEN** the response is 200 with three parts, `count` 3 for `beacons` and 205 for `catalogue`, and an `ETag` equal to `packageVersion`

#### Scenario: Nothing changed since the last manifest
- **GIVEN** a client holds the `packageVersion` of the current data
- **WHEN** it requests the manifest with `If-None-Match` set to that value (quoted, weak, in a list, or `*`)
- **THEN** the response is 304 without body and with the current `ETag`

#### Scenario: Identical data gives an identical manifest
- **GIVEN** the layout, beacons and catalogue of a store did not change
- **WHEN** the manifest is requested twice, also after the cache expired
- **THEN** both responses have the same body bytes and the same `ETag`

#### Scenario: Unknown or inactive store
- **GIVEN** a store id that is unknown or whose status is not ACTIVE
- **WHEN** the manifest is requested
- **THEN** the response is 404

### Requirement: Offline package parts are canonical and verifiable
The system SHALL expose `GET /api/mobile/stores/{storeId}/offline-package/parts/{part}` for `part` in `layout`, `beacons` and `catalogue`. The body SHALL be canonical JSON (object keys sorted, arrays in their defined order, compact, UTF-8). The part `version` named in the manifest SHALL be the hex SHA-256 of exactly these body bytes, and the response SHALL carry a strong `ETag` equal to the quoted version and `Cache-Control: no-cache`. A matching `If-None-Match` SHALL answer 304 without body. An unknown `part` SHALL answer 404.

#### Scenario: Client verifies a part
- **GIVEN** a manifest that lists version V for `beacons`
- **WHEN** the client downloads `parts/beacons` and computes SHA-256 over the body
- **THEN** the result equals V and the response `ETag` is the quoted V

#### Scenario: Only the changed part differs
- **GIVEN** a store whose beacon assignment changed but whose layout and catalogue did not
- **WHEN** the manifest is requested again
- **THEN** the `version` of `layout` and `catalogue` is unchanged, the `version` of `beacons` and the `packageVersion` differ

#### Scenario: Unknown part name
- **GIVEN** an active store
- **WHEN** a client requests `parts/recipes`
- **THEN** the response is 404

#### Scenario: Key order does not change the version
- **GIVEN** two layout documents with the same content but object keys stored in a different order
- **WHEN** the `layout` part is built for each
- **THEN** both parts have the same bytes and the same version

### Requirement: Layout part equals the layout route
The `layout` part SHALL contain the same fields and values as the response of `GET /api/mobile/stores/{storeId}/layout/current` for the same store and moment (`storeId`, `layoutId`, `source`, `fallback`, `layout`). A store without an active layout SHALL yield `source` `DEFAULT` and `fallback` true, as the layout route does. The existing layout route and its ETag SHALL NOT change.

#### Scenario: Active layout
- **GIVEN** a store with an active layout version
- **WHEN** the `layout` part is requested
- **THEN** its JSON content equals the layout route body for that store apart from key order

#### Scenario: Store without active layout
- **GIVEN** an active store without an active layout version
- **WHEN** the `layout` part is requested
- **THEN** `source` is `DEFAULT`, `fallback` is true and `layoutId` is null

#### Scenario: Layout content changes behind the same layout id
- **GIVEN** the served layout JSON of a store changes while `layoutId` stays the same (for example read-time enrichment)
- **WHEN** the manifest is requested again
- **THEN** the `layout` part version differs

### Requirement: Beacons part lists the active beacons of the store
The `beacons` part SHALL contain `storeId` and a `beacons` array with one entry per active beacon that has an active assignment to the store, with `beaconCode`, the normalised lowercase 32-character hexadecimal `uuid`, `major` and `minor` (null for UUID-only registrations). The array SHALL be sorted by `uuid`, then `major`, then `minor` (null first), then `beaconCode`. Archived or inactive beacons, beacons of other stores and released assignments SHALL NOT appear. The part SHALL contain no radio settings.

#### Scenario: Assigned and archived beacons
- **GIVEN** a store with two active assigned beacons, one archived assigned beacon and one beacon of another store
- **WHEN** the `beacons` part is requested
- **THEN** exactly the two active assigned beacons are listed, sorted as specified

#### Scenario: UUID-only registration
- **GIVEN** an active assigned beacon without major and minor
- **WHEN** the `beacons` part is requested
- **THEN** its entry has `major` null and `minor` null and sorts before entries of the same UUID with numbers

#### Scenario: Hyphenated UUID in the registry
- **GIVEN** a beacon stored with a hyphenated or upper-case UUID
- **WHEN** the `beacons` part is requested
- **THEN** its `uuid` is the lowercase form without hyphens

### Requirement: Catalogue part contains the store's own products within a limit
The `catalogue` part SHALL contain `storeId`, `storeCode`, `truncated` and a `products` array with `id`, `name`, `price` and `layoutCode` of every product document whose `storeCode` equals the store's code, sorted by `id` ascending, at most 10 000 products. Products of other stores and global products without a store code SHALL NOT be included. Documents without `id` or with a blank `name` SHALL be skipped. When more than 10 000 matching documents exist, `truncated` SHALL be true and the part SHALL contain the 10 000 with the lowest ids. The manifest entry SHALL repeat `count` and `truncated`.

#### Scenario: Store with its own catalogue
- **GIVEN** a store whose code matches 205 product documents and another store with 40 documents
- **WHEN** the `catalogue` part is requested
- **THEN** exactly the 205 products are returned, sorted by id, with `truncated` false

#### Scenario: Store without own products
- **GIVEN** a store whose code matches no document while global legacy products exist
- **WHEN** the `catalogue` part is requested
- **THEN** `products` is empty, `count` in the manifest is 0 and `truncated` is false

#### Scenario: More products than the limit
- **GIVEN** a store with 10 001 matching documents
- **WHEN** the `catalogue` part is requested
- **THEN** it contains 10 000 products, `truncated` is true and the manifest entry says `truncated` true

#### Scenario: Exactly the limit
- **GIVEN** a store with exactly 10 000 matching documents
- **WHEN** the `catalogue` part is requested
- **THEN** it contains 10 000 products and `truncated` is false

#### Scenario: Invalid documents
- **GIVEN** a matching document without id and one with a blank name
- **WHEN** the `catalogue` part is requested
- **THEN** both are skipped and the others are returned

### Requirement: Catalogue reads are bounded and cached
The system SHALL build the catalogue part by paging the search index with at most 500 documents per request and at most 20 full-page requests plus one probe request of one document per build, and SHALL reuse a built part for the same store for a configurable time to live (default 30 seconds), with at most a configurable number of cached stores (default 20) and at most one concurrent build per store. Layout and beacons parts SHALL be read from the database on every request.

#### Scenario: Repeated manifest requests
- **GIVEN** a cached catalogue part younger than the time to live
- **WHEN** the manifest is requested 10 times
- **THEN** the search index is queried only for the first build

#### Scenario: Concurrent first requests
- **GIVEN** no cached catalogue part for a store
- **WHEN** five requests for the catalogue part arrive at the same time
- **THEN** one build runs and all five receive the same bytes

#### Scenario: Cache store limit
- **GIVEN** the cache holds the maximum number of stores
- **WHEN** a further store's catalogue part is built
- **THEN** the oldest entry is evicted and the number of entries does not exceed the maximum

### Requirement: Search index failure does not block layout and beacons
When the search index cannot be reached, the manifest and the `catalogue` part SHALL answer 503 with a `Retry-After` header of 30 seconds, and SHALL NOT return a manifest with a made-up or empty catalogue entry. The `layout` and `beacons` parts SHALL still be served.

#### Scenario: Index unreachable
- **GIVEN** the search index is not reachable
- **WHEN** a client requests the manifest and the `catalogue` part
- **THEN** both answer 503 with `Retry-After: 30`

#### Scenario: Layout during index outage
- **GIVEN** the search index is not reachable
- **WHEN** a client requests the `layout` part and the `beacons` part
- **THEN** both answer 200

### Requirement: Offline package routes are anonymous and contain no personal data
The offline package routes SHALL be reachable without login like the layout route, SHALL accept no request body and no device or user identifiers, and SHALL expose only data that the public layout, product and beacon routes expose for the same store.

#### Scenario: Anonymous request
- **GIVEN** no credentials
- **WHEN** a client requests the manifest of an active store
- **THEN** the response is 200, not 401

#### Scenario: Write method
- **GIVEN** an active store
- **WHEN** a client sends `POST` or `PUT` to the manifest route
- **THEN** the response is 405

### Requirement: Clients store the package as a verified set
A client that uses the offline package SHALL replace its stored copy only when every part of one manifest has been downloaded or is unchanged, and every downloaded part's SHA-256 equals the manifest `version` and the response `ETag`. It SHALL refetch the manifest when a part's `ETag` differs from the manifest (at most 3 times), SHALL show the age of the stored package, and SHALL NOT present a catalogue with `truncated` true as complete.

> **Status 2026-12-12 — NOT WIRED:** the `IndooroOfflinePackage` module exists in IndooroKit but nothing in `swift/indooro-EinkaeuferFinal/indooroApp` references it, so the app never downloads or stores a package and shows no package age. Tracked: `add-ios-offline-store-package-client`, `add-ios-offline-store-detection-from-stored-packages`.

#### Scenario: Part changed between manifest and download
- **GIVEN** a manifest lists version A for `catalogue` and the data changes before the part is downloaded
- **WHEN** the part response carries version B
- **THEN** the client discards it, fetches the manifest again and keeps its previous stored package meanwhile

#### Scenario: Download interrupted
- **GIVEN** the layout part was downloaded and verified, the catalogue download fails
- **WHEN** the client finishes the attempt
- **THEN** the previously stored package stays in use unchanged

### Requirement: Catalogue part shows relocated products at their current place
The `catalogue` part SHALL be built from the shopper view of each product document (`ProductAvailability.shopperView`, the rule of the public product reads): a product with availability `RELOCATED` and a non-blank `relocatedLayoutCode` SHALL carry that code as `layoutCode`; a `RELOCATED` product without target SHALL carry its home `layoutCode`; products without availability data SHALL be serialised exactly as before, so their entries, the part version and the `packageVersion` do not change. Applying the view SHALL NOT add or remove entries or change their order, `count` or `truncated`. The part SHALL NOT contain `availabilityReason`, `relocatedLayoutCode` or `availabilityUpdatedAt`. How `UNAVAILABLE` products are shipped (keep, drop, optional `availability` property) is not specified here; it is decided by TD-26 and a follow-up change.

#### Scenario: Relocated product
- **GIVEN** a store product with `layoutCode` `330/2/1/1`, availability `RELOCATED` and `relocatedLayoutCode` `330/5/2/1`
- **WHEN** the `catalogue` part is built
- **THEN** its entry has `layoutCode` `330/5/2/1` and the same `id`, `name` and `price`

#### Scenario: Relocated product without target
- **GIVEN** a product with availability `RELOCATED` and no `relocatedLayoutCode`
- **WHEN** the `catalogue` part is built
- **THEN** its entry has the home `layoutCode`

#### Scenario: Product without availability data keeps its bytes
- **GIVEN** a store whose products have no availability fields
- **WHEN** the `catalogue` part is built before and after this change
- **THEN** the bytes, the part version and the `packageVersion` are identical

#### Scenario: Relocation changes the part version
- **GIVEN** a cached package of a store and a product that is then marked `RELOCATED` with a target
- **WHEN** the catalogue part is built again after the cache time to live
- **THEN** the catalogue part version and the `packageVersion` differ from before, while the layout and beacons part versions are unchanged

#### Scenario: Relocation does not add or remove entries
- **GIVEN** a store with three products, one `RELOCATED` with target, one `RELOCATED` without target, one available
- **WHEN** the `catalogue` part is built
- **THEN** it has three entries sorted by id and the manifest `count` is 3

