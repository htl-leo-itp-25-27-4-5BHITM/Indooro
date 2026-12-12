## Context

Verified state (paths relative to `backend/indooro_server/src/main/java/at/htl`):

- `resource/mobile/MobileStoreResource` is `@PermitAll`, path `/api/mobile/stores`; `getCurrentLayout` builds an `EntityTag` from `MobileStoreService.LayoutWithEtag.etag()`, sets `Cache-Control: no-cache`, answers 304 through `LayoutEtag.matches` (handles `*`, lists, `W/`).
- `admin/service/MobileStoreService.getCurrentLayoutWithEtag(UUID)` returns the active layout wrapped in `MobileDtos.MobileLayoutResponse(storeId, layoutId, source, fallback, layout)` or the bundled default layout (`source` `DEFAULT`, `fallback` true). Unknown or non-ACTIVE stores throw `NotFoundException`. It does not check `StoreEntity.released` (only `listStores` does).
- Beacon assignments: `BeaconAssignmentRepository.listActiveByStoreId(UUID)`; `BeaconEntity` has `beaconCode`, `uuid` (32 hex), `major`, `minor` (nullable for UUID-only registrations), `status` (`RecordStatus`). `BeaconIdentityUtil.normalizeUuid` gives the lowercase 32-hex form.
- Catalogue: `model/Product` has `id`, `name`, `price` (Double), `layoutCode`, `storeId`, `storeCode`. A public read with a store code returns only documents whose `storeCode` equals it (`OpenSearchService.applyReadScope`/`applyStoreFilter`). `admin/readiness/StoreProductSource` pages with `search_after` on `id`, `PAGE_SIZE` 500, `MAX_PAGES` 20, but drops `price` and also loads the global catalogue; it is shared with EP-15 (their task 2.4 extends it), so this change does not edit it.
- Public API errors are mapped by `resource/admin/ApiWebApplicationExceptionMapper` and `ApiThrowableExceptionMapper`.
- `config/MobileRateLimitFilter` limits POST routes only.
- iOS: `Packages/IndooroKit/Sources/IndooroPersistence/LayoutCacheStore.swift` stores one raw layout response per store; `IndooroPositioning/LayoutRepository.swift` falls back to it after a failed request; no ETag use on the client.
- Tests: `src/test/java/at/htl/resource/mobile/MobileLayoutEtagTest.java` shows the pattern (`@QuarkusTest`, `@InjectMock MobileStoreService`, RestAssured); `StoreIsolationOpenSearchIntegrationTest` shows the OpenSearch integration pattern (skips locally when unreachable, fails when `CI=true`); `ResourceAnnotationCoverageTest` checks resource annotations.

## Goals / Non-Goals

**Goals**
- One versioned, per-store set of data that a client can store and use without network: layout, the store's beacon identities, a catalogue excerpt.
- A cheap delta check (one small request, `304` when nothing changed) and download of only the changed parts.
- Versions the client can verify itself (hash of the received bytes).
- No personal data, no write access, no change to existing routes.

**Non-Goals**
- Client code (Swift or other), offline search ranking, UI. Follow-up change in the `swift` lane.
- Images, recipes, upsell data, the store directory (`/api/mobile/stores`), or a global beacon-to-store map.
- Making the catalogue complete above 10 000 products (it is flagged `truncated`).
- Push notifications, background sync, delta of single products (the delta is per part).

## Decisions

### 1. Three parts, fixed names, one manifest

Part names are `layout`, `beacons`, `catalogue` (lowercase, fixed order in that sequence). Alternative: one big package body. Rejected: a changed price list would force the client to re-download the layout, and the layout is the largest, rarely changing part. Alternative: more parts (one per category). Rejected: no evidence it pays off; the format id allows adding parts later (`/1` readers ignore unknown parts they were not asked for).

Manifest body (`format` constant `indooro-offline-store-package/1`):

```json
{
  "format": "indooro-offline-store-package/1",
  "storeId": "<uuid>",
  "packageVersion": "<64 hex>",
  "parts": [
    {"name": "layout",    "version": "<64 hex>", "bytes": 0, "count": null,  "truncated": false},
    {"name": "beacons",   "version": "<64 hex>", "bytes": 0, "count": 3,     "truncated": false},
    {"name": "catalogue", "version": "<64 hex>", "bytes": 0, "count": 205,   "truncated": false}
  ]
}
```

`count` is `null` for the layout. `packageVersion` = SHA-256 hex of the UTF-8 text `"indooro-offline-store-package/1\nlayout:<v>\nbeacons:<v>\ncatalogue:<v>\n"`. The manifest has no timestamp, so it is a pure function of the data and its `ETag` (quoted `packageVersion`) is stable.

### 2. Version = SHA-256 of the exact served bytes

Each part is serialised once to canonical JSON (decision 3); `version` is the hex SHA-256 of those bytes; the part response carries `ETag: "<version>"` and the same bytes. The client can verify `sha256(body) == version` and compare versions with the manifest. Alternative: reuse `LayoutEtag.ofActiveLayout` (hash of `layoutId:activatedAt`) as the layout version. Rejected: EP-14 enriches the mobile layout at read time from the beacon registry, so the same `layoutId` can serve different bytes; a content hash is correct in both worlds and costs one hash over a document of at most a few hundred kilobytes (size measured in task 5.3, not assumed).

The existing layout route and its ETag are untouched; both ETags for the same layout may differ, and clients must not mix them.

### 3. Canonical JSON

`CanonicalJson.toBytes(JsonNode)`: copy the tree with object fields sorted by key (`String.compareTo`, Unicode code unit order), arrays keep their order, compact output, UTF-8, no trailing newline. Numbers are written as Jackson reads them from the stored `jsonb` or the Java value; the same input always gives the same bytes in one JVM version. Cross-JVM-version bit identity of floating point text is not claimed; a version change after a server upgrade only causes one extra download.

### 4. Layout part

Body = `MobileLayoutResponse` as returned by `MobileStoreService.getCurrentLayoutWithEtag(storeId).layout()`, serialised with the application `ObjectMapper` and canonicalised. Same fields as the layout route (`storeId`, `layoutId`, `source`, `fallback`, `layout`), so the existing decoder (`LayoutRepository.decodeMobileLayout`) can read it. A store without an active layout yields `source: DEFAULT`, `fallback: true`: the package then contains the default layout and the client can show the same warning as online. Store rule is the layout route's: unknown or inactive store gives 404; `released` is not checked (same as the layout route; open question 1).

### 5. Beacons part

```json
{"storeId": "<uuid>", "beacons": [{"beaconCode": "B-01", "uuid": "<32 hex>", "major": 1, "minor": 2}]}
```

Source: `BeaconAssignmentRepository.listActiveByStoreId(storeId)` filtered to `beacon.status == ACTIVE`, UUID normalised with `BeaconIdentityUtil.normalizeUuid` (entries whose UUID does not normalise are skipped and counted in the server log, not in the body), sorted by `uuid`, `major` (nulls first), `minor` (nulls first), `beaconCode`. `major` and `minor` are `null` for UUID-only registrations. No radio settings: they do not exist in the registry yet (AD-8, EP-14); EP-14 adds them as additive fields. This part lets an offline client resolve a heard beacon to this store; it does not tell which of many stores the shopper is in (open question 2).

### 6. Catalogue part

```json
{"storeId": "<uuid>", "storeCode": "<code>", "truncated": false,
 "products": [{"id": 1, "name": "...", "price": 1.99, "layoutCode": "520/1/1/1"}]}
```

Scope: documents whose `storeCode` equals the store's `storeCode` exactly (what the app's `storeCode` query parameter returns today). Global (legacy) products without a store are not included; a store without own products gets an empty list (`count` 0). Alternative: also include the global catalogue. Rejected: the public read route does not return it for a store code either, so an offline copy must not show products the online app would not show.

`StoreCatalogueExcerptReader` (new class, same package as the service) queries the index directly with a `term` filter on `storeCode`, `search_after` on `id` ascending, `PAGE_SIZE` 500, `MAX_PAGES` 20 (the same limits as `StoreProductSource`, so at most 10 000 products). When page 20 is full, one further request with size 1 after the last `search_after` decides: a hit sets `truncated: true`, no hit leaves it false (exactly 10 000 documents are complete). Alternative: extend `StoreProductSource`. Rejected: it is shared with EP-15 and has the global-catalogue behaviour baked in. Duplicated paging code is about 30 lines; if EP-15 later introduces a shared full-document reader, a follow-up can merge them (open question 4).

Products are sorted by `id` (the reader's sort); documents with a null `id` or blank `name` are skipped and counted in the server log. `price` is passed through as stored (`Double`, may be `null` if stored so; the client shows no price then). No other index fields are exposed.

### 7. Cache for the catalogue part

`CatalogueExcerptCache`: map `storeId` to `(builtAt, bytes, version, count, truncated)`; time to live `indooro.offline-package.catalogue-cache-seconds` (default 30), at most `indooro.offline-package.cache-max-stores` (default 20) entries (oldest evicted); one in-flight build per store (concurrent callers wait for the same result). Layout and beacons are read from PostgreSQL on every request (cheap, indexed lookups) and are not cached. Worst-case memory is 20 stores times the largest catalogue part (measured in task 5.3).

Consequence: after a catalogue change the manifest can lag by up to the time to live. The client therefore treats the manifest as "at least this fresh"; this is stated in the spec.

### 8. Routes, headers and errors

- `GET /api/mobile/stores/{storeId}/offline-package/manifest` and `GET .../offline-package/parts/{part}` with `part` in `layout|beacons|catalogue`; `If-None-Match` handled with `LayoutEtag.matches` (same semantics: `*`, lists, weak prefix); `Cache-Control: no-cache` (revalidate always); `Content-Type: application/json`.
- 404: unknown store, non-ACTIVE store, unknown part name (`Teil nicht gefunden.`).
- 503 with `Retry-After: 30` for the manifest and the catalogue part when OpenSearch is unreachable (`IOException` or `OpenSearchException` from the reader). The layout and beacons parts answer normally. Error bodies come from the existing mappers.
- Operation ids: `getOfflinePackageManifest`, `getOfflinePackagePart`.
- No `Vary`/compression change: `application.properties` sets no HTTP compression today; hash is over the identity bytes and stays valid if a proxy compresses.

### 9. Client rules (normative in the spec, implemented by the follow-up change)

1. Store the package only as a set: download the manifest, fetch every part whose `version` differs from the stored copy, verify `sha256(body)` equals the part `version` and the part's `ETag`, and replace the stored set only when all parts of that manifest are present and verified.
2. If a part's version differs from the manifest (data changed between the two requests), discard it and fetch the manifest again, at most 3 times.
3. Show the age of the stored package; never present a `truncated` catalogue as complete.

### 10. Privacy and logging

The routes read public store data only. No device id, location or user data is accepted. Access logging is the platform default; the change adds no request-body or IP logging. The server log lines named above carry store ids and counts only.

## Risks / Trade-offs

- Manifest polling load: mitigated by the cache and by `304` (no body); no GET rate limit exists (open question 5).
- Catalogue above 10 000 products is truncated; real stores of the pilot may be larger (unknown, FACTS: no real retailer data yet). Mitigation: the flag, and a later paged part format under `/2`.
- Memory of the cache: bounded by `cache-max-stores`.
- Duplicate paging code next to `StoreProductSource`: accepted, see decision 6.
- Layout size: the layout document has no server-side size limit that this change relies on; part size is reported in the manifest (`bytes`).

## Migration

None: additive routes, no data change, no migration. Rollback: remove the resource; no client depends on it until the follow-up change ships.

## Open Questions (for the team, not decided here)

1. Should the package routes require `released = true` (like the store list) or follow the layout route (no check, as proposed)?
2. Offline store detection needs beacon identity to store across stores. Provide a separate small "beacon directory" route (all active assignments: uuid, major, minor, storeId) or rely on the stored last store? Not part of this change.
3. Which cache time to live is acceptable for catalogue changes (30 s proposed)?
4. After EP-15 lands a shared full-document store reader, merge `StoreCatalogueExcerptReader` into it?
5. Should GET routes of the mobile family get a rate limit (`MobileRateLimitFilter` handles POST only)?
6. Is the 10 000-product limit enough for the pilot store? Needs the real catalogue size (a team task).
