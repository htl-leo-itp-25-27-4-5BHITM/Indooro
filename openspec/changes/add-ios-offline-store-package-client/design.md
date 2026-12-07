## Context

Server side (EP-41, `openspec/changes/add-offline-store-package/design.md`, decisions 1 to 10; merged on `eng/integration`, contract `getOfflinePackageManifest` / `getOfflinePackagePart` and schemas `OfflinePackageManifest*`, `OfflineBeaconsPart`, `OfflineCataloguePart` in `openspec/specs/shared-api/openapi.yaml`): manifest `{format: "indooro-offline-store-package/1", storeId, packageVersion, parts: [{name, version, bytes, count, truncated}]}`; `packageVersion` = SHA-256 hex of the text `"indooro-offline-store-package/1\nlayout:<v>\nbeacons:<v>\ncatalogue:<v>\n"`; each part is canonical JSON whose `version` is the SHA-256 of the served bytes; layout part = `MobileLayoutResponse` (`storeId`, `layoutId`, `source`, `fallback`, `layout`); beacons part `{storeId, beacons: [{beaconCode, uuid, major, minor}]}`; catalogue part `{storeId, storeCode, truncated, products: [{id, name, price, layoutCode}]}` (at most 10 000 products); errors 404 (unknown or inactive store, unknown part), 503 with `Retry-After: 30` for the manifest and the catalogue part when OpenSearch is down; the manifest may lag the catalogue by up to the cache time to live (30 s); the normative client rules (spec of EP-41, "Client rules"): replace the stored set only as a whole after verifying every part; re-fetch the manifest on version drift, at most 3 times; show the age; never present a truncated catalogue as complete.

Client side (verified): see proposal "Why". Two layout loading paths exist: the actor `LayoutRepository` (`IndooroPositioning`, behind a flag) and the live `BeaconManager.loadStoreLayout` with `LayoutCacheStore`. This change wires the live path and leaves `LayoutRepository` unchanged (it can adopt `OfflineLayoutChoice` later).

## Goals / Non-Goals

Goals: a store the person used recently opens, searches and routes without network; stored data is verified and replaced as a set; the person sees how old it is; all logic is deterministic and tested on Linux with a fake transport (AD-7).

Non-goals: see proposal "NOT in this change".

## Decisions

### D1. Portable target `IndooroOfflinePackage`

Alternatives: put the code into `IndooroPersistence` (Apple only, untestable in the cloud), into `IndooroModels` (mixes storage and sync with plain types), into the app target (untestable without Xcode). Chosen: new target, dependencies `IndooroModels` only, Foundation only (no `URLSession`, `CryptoKit`, `os.Logger`). Tools version 6.0, default Swift language mode like `IndooroModels`; engine state in an `actor`. Same pattern as EP-75 (`IndooroListSync`).

### D2. Wire types and validation

`OfflineManifest`, `OfflineLayoutPart` (kept as the raw bytes; decoded by the existing decoder in the app), `OfflineBeaconsPart`, `OfflineCataloguePart` with `Decodable`, unknown keys ignored (beacon `uuid` in the beacons part is lowercase 32-character hex without hyphens per OpenAPI `OfflineBeaconEntry`, `major` and `minor` may be `null`; the client normalises before comparing with ranged beacons). Manifest validation (`OfflineManifestValidator`), all failures are typed errors, nothing is repaired:
- `format` equals `indooro-offline-store-package/1`, else `.unsupportedFormat(String)` (the client then keeps its stored set and does not download).
- `storeId` equals the requested store (case-insensitive UUID compare), else `.storeMismatch`.
- `parts` contains `layout`, `beacons`, `catalogue` exactly once each; every `version` is 64 lowercase hex; `bytes` is non-negative and `count` is a non-negative integer for `beacons` and `catalogue` but `null` for `layout` (OpenAPI `OfflinePackageManifestPart.count` is `integer|null`; a `null` for `layout` is valid, not an error); unknown extra parts are ignored.
- `packageVersion` equals the SHA-256 of the canonical text above computed by the client (cheap integrity check of the manifest itself; protects against a proxy that mixes two manifests). Mismatch: `.manifestInconsistent`.
Catalogue products with a missing or blank `name` or `layoutCode`, or an `id` that is not an integer, are dropped (counted in `OfflineCataloguePart.skippedCount`); a `null` price is kept as `price: nil` in `OfflineProduct` and excluded from search results (decision D6), counted in `withoutPriceCount`.

### D3. SHA-256 without a dependency

`OfflineSHA256.hex(of: Data) -> String`: the standard FIPS 180-4 algorithm in pure Swift (about 70 lines). Alternatives: `CryptoKit` (not on Linux; tests would need a stub hasher and would not test real verification), `swift-crypto` (new dependency: pinning, supply chain, build time; refused for about 70 lines). Tested with the NIST vectors (empty string, `abc`, the 448-bit message, one million `a`) and, in an Apple-only test, compared with CryptoKit on random data `(Lokal: macOS/Xcode)`. A `protocol OfflineHasher` allows the Apple app to inject CryptoKit later if profiling shows need; the default is the pure implementation. Performance budget: hashing 2 MB must take under 500 ms on an iPhone (measured in a local task, not assumed; the catalogue part is at most about 1 MB for 10 000 products by EP-41's own estimate, which task 0.4 re-checks).

### D4. Manifest check without a conditional request

The manifest is a few hundred bytes. The client sends a plain `GET` and compares `packageVersion` with the stored one. A conditional request (`If-None-Match` and `304`) would save almost nothing, needs a `headers` property on `Endpoint` (EP-75 adds the same, a shared-file conflict) and a 304 branch (`APIClient` maps non-2xx to `APIError.http`). Deferred; can be added when the manifest grows.

### D5. Sync algorithm (`OfflinePackageSyncService.sync(storeID:) async -> OfflineSyncOutcome`)

```
for attempt in 1...3:
  manifest = validated(transport.manifest(storeID))               // errors -> outcome, stored set untouched
  stored   = store.loadManifest(storeID)                           // only the small manifest.json, no hashing
  if stored?.packageVersion == manifest.packageVersion and store.isComplete(storeID):
       store.touchConfirmed(storeID, now); return .upToDate
  changed  = parts where stored version differs or the part file is missing
  for part in changed: data = transport.part(storeID, part)
       if sha256(data) != manifest.version(part): continue outer loop (data changed between the requests)
       if part is not structurally readable (decode check of D2): return .failed(.partUnreadable(part))
  staging  = unchanged parts copied from the stored set (hash re-checked) + downloaded parts + manifest.json written last
  store.replaceSet(storeID, staging, confirmedAt: now); return .updated(changedParts)
return .failed(.inconsistent)                                      // 3 attempts used
```
Outcome values: `.upToDate`, `.updated([part])`, `.notAvailable` (404: the server has no package or the store is gone; the stored set stays), `.offline` (transport failure), `.serverBusy(retryAfter)` (503), `.failed(reason)`. A failure never deletes or changes the stored set. The service is an actor and keeps one in-flight sync per store (a second call awaits the first). The caller discards the outcome when the store is no longer the active one (requirement "Stale responses never overwrite newer state" of `ios-backend-integration`); the service itself only writes the set of the store it was called for, so a late result cannot corrupt another store.

### D6. Storage and atomic replace

Root: `Application Support/OfflinePackages/` (excluded from backup, like `LayoutCacheStore`). Per store a directory `<store-uuid-lowercase>/` with `manifest.json`, `layout.json`, `beacons.json`, `catalogue.json` (the exact verified bytes) and `meta.json` (`confirmedAt` ISO 8601, `schema: 1`; client data, not part of the verified set). Replace: write the complete set into `<store>.staging-<uuid>/`, then swap with two renames on one volume (`FileManager.replaceItemAt` fails for directories on Linux): the old store directory is moved to `<store>.old-<uuid>`, the staging directory becomes the store directory, the old one is deleted; if the store directory does not exist yet, a single `moveItem`. A crash leaves either the old set or the new set: `OfflinePackageStore.cleanUp()` at start first restores a set that was put aside when the store directory is missing, then deletes leftover `*.staging-*` and `*.old-*` directories. Load (`loadVerified`): reads the four files, recomputes the three part hashes and `packageVersion`, compares with `manifest.json`; any mismatch deletes the set and returns `nil` (corrupt data is never used). Eviction: more than 5 stored stores (`maxStores`, provisional) removes the one with the oldest `confirmedAt`; the store being replaced is never evicted. Failure of any file operation is a typed error, never a trap; `meta.json` missing gives `confirmedAt == nil` and the label "Stand unbekannt".

### D7. Layout source choice

`OfflineLayoutChoice.choose(cacheSavedAt: Date?, packageConfirmedAt: Date?, packageValid: Bool) -> .package | .layoutCache | .none`: the package when valid and not older than the cache copy, else the cache, else none. A package layout part is the same shape as the cached response (EP-41 decision 4), so `BeaconManager.applyOfflineStoreLayout(data:savedAt:store:source:)` is called with the package bytes unchanged. `confirmedAt` of the package is used as the "saved at" date shown to the person. The online path is untouched: a successful `loadStoreLayout` still saves to `LayoutCacheStore`, so the cache stays at least as fresh as the last online use.

### D8. Offline catalogue search

`OfflineCatalogueSearch(products:)` and `search(query:limit:) -> [OfflineProduct]`, pure and deterministic. Normalisation: Unicode lower-casing, diacritics folded (`ä` to `a`), `ß` to `ss`, punctuation to spaces, tokens by whitespace. A product matches when every query token is a prefix of some word of the normalised name, or (token length at least 3) a substring of the name (compound words such as "Vollmilch" for "milch"). Rank: all tokens equal to whole words first, then matches at the start of the name, then the rest; ties by name, then id (stable, total order). Empty or whitespace query returns nothing. `limit` default 50 like the online call. Products without price are excluded (the app model `Product.price` is not optional); the result carries `excludedWithoutPrice` so the UI can say so. Limits stated to the person and in the spec: the offline search is simpler than the server search (no synonyms, no typo tolerance, no EP-42 relevance), may show products that are no longer sold (the package can be hours old; availability is not in the package), and a truncated catalogue is incomplete. The same type serves `searchProducts(layoutCodePrefixes:)` through `products(withLayoutCodePrefixes:)` with the existing rule (`layoutCode == prefix || hasPrefix(prefix + "/")`).

When it is used: only when the online request failed with a connectivity error (`APIError.transport` of the offline class, timeout) or with 502, 503, 504, and a verified package of the active store exists. A 4xx or a decoding error is shown as before. Online results always win.

### D9. "Stand vom" text

`OfflineStandText.text(confirmedAt: Date?, timeZone: TimeZone) -> String`: "Offline-Paket vom 06.12.2026, 14:30" with the fixed pattern `dd.MM.yyyy, HH:mm` in the injected time zone (the device zone in the app), not the locale style of `offlineCopyDateFormatter`, so the text is identical on Linux and iOS and testable, "Offline-Paket, Stand unbekannt" when `nil`, and a second line "Katalog unvollständig: mehr als 10 000 Produkte." when `truncated`. Search feedback line: "Offline-Suche: Ergebnisse können von der Online-Suche abweichen." No relative time ("vor 3 Std.") so the text never changes while shown. All strings in `OfflinePackageText.swift`; the app uses them; VoiceOver reads the same text.

### D10. Triggers and cost

`OfflinePackageCoordinator` (`@MainActor`) calls `sync` for the active store (a) after `BeaconManager` applied a store layout from the server, (b) when the scene becomes active with an active store. Minimum interval per store 15 minutes (provisional, `OfflineSyncSchedule`, pure, injected time), no sync while the previous failed with `serverBusy` before its `retryAfter`, none for the default (no-store) layout. Download volume per changed package at most the manifest `bytes` sum (layout plus about 1 MB catalogue); no cellular restriction in this change (Open Question 2). No sync in the background.

### D11. Contract and decoding

Hand-written wire types, as in EP-75 D3: the portable target cannot use the generated `Components.Schemas`. A macOS-only test decodes the same fixtures with the generated types and compares field by field. Fixtures are copied from the EP-41 OpenAPI examples. The route consumer flag moves from `none` to `ios` in a small separate group (contract lane).

## Risks / Trade-offs

- The catalogue may be stale by hours and shows no availability: offline results can be wrong. Mitigation: label, one line of text, online wins.
- Disk use: up to five stores about 2 MB each. Mitigation: `maxStores`; provisional.
- Hash cost on load: every use recomputes three hashes. Mitigation: load once per store activation and keep the verified value in memory; measured locally.
- Two layout paths in the app (`LayoutRepository`, `BeaconManager`): only the live path is wired; the other keeps working unchanged.
- EP-14 changes the layout part bytes at read time: versions are content hashes, so a change only causes one extra download.
- Stale sync result after a store change: handled by the active-store check and by writing only the requested store's directory.

## Migration

Additive. A new directory under Application Support; existing `LayoutCache` stays. First start after the update has no package and behaves as today. Rollback: remove the target and the calls; the directory is ignored.

## Open Questions for the team (not decided here)

1. Which stores should be stored (the last used only, favourites, all in a region)? Provisional: every store the person activates, at most 5.
2. Should the download be limited to Wi-Fi or ask once for cellular data?
3. Is a 15-minute minimum interval acceptable, or should the sync run only when the manifest was never checked today?
4. May the app show offline search results without a hint when the package is younger than a threshold (for example 1 hour)?
5. Should `Product.price` become optional so that products without a price can be searched offline?
