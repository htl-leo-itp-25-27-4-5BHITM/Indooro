## Context

EP-74 left a verified per-store set on disk: `manifest.json`, `layout.json`, `beacons.json`, `catalogue.json`, `meta.json` (`confirmedAt`). Online detection resolves a heard beacon with `by-beacon`; EP-73 gates activation with `StoreEntryTracker` (confirm count, rival margin). Two code paths exist: the live `BeaconManager.handleDetectedStoreBeacon` and the flagged `StoreDetectionService` with `StoreDetectionBackend`.

## Goals / Non-Goals

Goals: resolve a heard beacon to a store from stored packages when the server cannot answer; keep every rule testable on Linux; never produce a wrong store silently; send nothing new off the device.
Non-goals: see proposal "NOT in this change".

## Decisions

### D1 Where the logic lives

Pure logic in `IndooroOfflinePackage` (Foundation and `IndooroModels` only, scanned by `OfflineSourceScanTests`). It uses its own `OfflineBeaconKey(uuid: UUID, major: UInt16, minor: UInt16)` instead of `BeaconIdentity` (Apple-only). The Apple adapter maps `BeaconIdentity` to the key. Alternative: move `StoreDetectionBackend` and `BeaconIdentity` to a portable target. Rejected: wider change in the swift lane for 30 lines of mapping.

### D2 The store summary

The package has no name. Decision: a sidecar `store.json` per store directory holding `OfflineStoreSummary` (`id`, `storeCode`, `name`, `city`, optional `address`, `street`, `zipCode`, `country`, `latitude`, `longitude`; schema number 1), written from the `MobileStoreSummary` the app already has (store list, by-beacon answer, picker). It is client data like `meta.json`: not in the manifest, not hash-verified. `replaceSet` copies an existing `store.json` into the staging directory so a package update does not lose it; eviction removes the whole directory. A summary whose `id` differs from its directory is ignored. A package without summary is not used for detection (a store with an invented name is worse than no detection) and is counted in the index (`skippedWithoutSummary`) for tests. Because the coordinator saves the summary on every sync run, including `upToDate`, packages synced before this change get a summary at the next sync.
Alternatives: (a) add `store` to the `beacons` part on the server: cleaner, but changes the part hash, the contract, the backend and needs a contract-lane slot; kept as open question 1. (b) Fetch `GET /mobile/stores` and cache it: needs the network again at the moment it is missing. (c) Use `storeCode` from the catalogue part as the name: wrong UI text.

### D3 Matching rules (mirror the server)

Normalised key: `uuid` as `UUID`, `major`, `minor`. Package entries: `uuid` is parsed with `BeaconUUIDNormalizer.uuid(from:)` (32 hex without hyphens parses); entries with an unparsable uuid, a `major` or `minor` outside 0...65535, or exactly one of `major`/`minor` `null` are skipped. Then:
1. Exact entries (`uuid`, `major`, `minor` all equal) across all usable packages.
2. Only when step 1 finds nothing in any package: UUID-only entries (`major` and `minor` `null`) with the same uuid.
3. Nothing: `.notFound`.
A beacon with other major or minor is never matched through its UUID (server rule, BUG-09). The beacons part lists ACTIVE beacons only, so inactive ones are absent by construction.
`identityKey` of the result is `<32 hex>:<major>:<minor>` for an exact entry and `<32 hex>` for a UUID-only entry (`BeaconIdentityUtil.toIdentityKey`). `matchedBeacon.beaconId` is the placeholder UUID `00000000-0000-0000-0000-000000000000` (`OfflineStoreMatch.unknownBeaconId`), documented, because the package does not carry the database id and no caller reads it. Alternative: make `beaconId` optional in `IndooroModels`: touches a public model for no reader; open question 3.

### D4 Several packages contain the same beacon

By the server invariant a beacon is assigned to one store at a time. Two packages containing it means a beacon was moved and at least one package is stale. Rule: among the candidates of the winning step (D3), the package with the latest `confirmedAt` wins; equal or both unknown is `.ambiguous`, which counts as no answer (never guess). Reasoning: `confirmedAt` is the last time the server confirmed that package; a later confirmation shows the later state. Alternative: strongest signal wins. Rejected: signal strength says which store is near, not which store owns the beacon; EP-73 already weighs readings per store.
The rule is a pure function over `(storeID, confirmedAt)`; the test fixtures cover older/newer/equal/unknown.

### D5 Age

A package whose `confirmedAt` is older than `maxAge` (provisional 30 days, a planner's guess, NOT measured and no source yet, injected in `OfflineDetectionConfig`) or unknown is not used. A `confirmedAt` in the future (clock change) counts as age 0. The cut-off exists because beacons are re-assigned rarely but silently (admin action; EP-114 audits it) and a package that was never refreshed cannot show it. The age is checked at resolve time with an injected `now`, so a long-running app does not keep an expired package. Unknown time is excluded because a wrong store is worse than none here (the layout choice of EP-74 can still use such a package for layout display). Open question 2: the value.

### D6 Fallback order

`OfflineStoreDetectionFallback.lookup(key)` (async, closures injected: `online`, `offline`, `isConnectivityFailure`, `deadline`, `sleep`):
1. Start the online lookup.
2. Online answers (match or `nil` = 404): return it; the offline data is never consulted (the server is authoritative).
3. Online throws: if `isConnectivityFailure(error)` and the index resolves a match, return it; otherwise rethrow the original error (so `StoreDetectionService` keeps its "no cooldown, retry on next sample" behaviour and `BeaconManager` its "log only"). An offline miss is never reported as `nil`/404, because 404 clears the detected store and loads the default layout.
4. Online is still running after `deadline` (provisional 4 s, a planner's guess, NOT measured and no source yet; the endpoint timeout is 15 s): if the index resolves a match, return it and cancel the online task; if not, keep waiting for the online result.
Connectivity failure, same set as the EP-74 search rule: `APIError.offline`, `.transport(_)` (including timeout), `.http(502|503|504)`. Not: `.http(404)` (handled as answer), `.http(400|409|other 4xx)`, `.decoding`, `.cancelled`. The mapping from `APIError` is the only Apple-only part and is tested on macOS.
Alternative: offline first (instant). Rejected: stale data would win over a reachable server.

Live path (`BeaconManager`): `performRequest` maps `APIError` to `URLError` (offline, transport) and `LayoutLoadingError.httpStatus`/`invalidResponse` (private enum) before the callback, so the classifier there works on these mapped errors: `URLError` with a connectivity code and `httpStatus(502|503|504)`; `httpStatus(404)` is the "answer nil" case. The same `OfflineStoreDetectionFallback` is used (deadline included), with the existing request as `online` closure.

### D6b Dependency on the EP-74 coordinator

Groups 1 to 4 of `tasks.md` use only merged EP-74 code. The coordinator that owns the store and the sync at app level (EP-74 task 4.2, `(Lokal: macOS/Xcode)`, unticked at planning time, file absent) is needed only for group 5: it must call `saveStoreSummary` and rebuild the index. If it is still absent when group 5 is reached, group 5 stays open and is listed in the PR; groups 1 to 4 and 6 are unaffected. Alternative: set `ready-after-deps` until the coordinator exists. Rejected: the coordinator is a tagged local task that the cloud routine never builds, so the change would never be picked although its portable part is fully testable on Linux.

### D7 Interplay with EP-73

The offline result is delivered through the same entry points (`StoreDetectionEvent.detected`, `BeaconManager.applyDetectedStore`), so the tracker still needs `confirmCount` readings and respects the rival margin and a pinned store. Pending/active/cooldown de-duplication stays in front. After the store is applied, `loadStoreLayout` already falls back to the package layout (EP-74), so the chain beacon, store, layout works without network. A later online answer for the same beacon replaces nothing special: it is a normal lookup result.

### D8 Index lifetime and cost

`OfflineBeaconIndex.build(store:, now:)` reads per stored store only `manifest.json` (validated) and `beacons.json` (hash checked with `verifiedPart`, the small part), plus `meta.json` and `store.json`; not the catalogue (about 1 MB each). Built at start and after every sync run of the coordinator; held in memory; a lookup is a dictionary access. A set whose manifest or beacons hash fails is left out of the index (and the next `loadVerified` discards it as before). At most 5 stores (`maxStores`), so the index is small.

### D9 Privacy

No new network request, no new upload: the offline path reads local files only. Readings, keys and the index stay in memory and are not persisted; the only new file content is the public store summary the server already sent (`store.json`, no shopper data, excluded from backup like the rest of the directory). No new log line contains uuid, major, minor or position in release builds. The EP-73 rule "SHALL NOT issue more store lookups than before" is kept: an offline answer replaces a failed lookup, it does not add one.

## Data shapes

`OfflineStoreSummary` JSON: `{"schema":1,"id":"<uuid>","storeCode":"...","name":"...","city":"...","address":null,...}`.
`OfflineBeaconResolution`: `.match(OfflineStoreMatch)`, `.notFound`, `.ambiguous`. `OfflineStoreMatch`: `store: MobileStoreSummary`, `beaconCode`, `identityKey`, `confirmedAt`.

## Risks

- Stale package of a store the beacon left: bounded by D4 and D5; residual risk when only one package contains it and it is younger than 30 days. EP-73 gating and the manual store picker remain.
- UUID-only registration of a UUID shared by many beacons of another store: only used when no exact entry exists anywhere, same as online.
- Thresholds (30 days, 4 s) are provisional and not measured.

## Migration

None. Existing stored sets have no `store.json`; they gain it at the next sync of that store. Until then they are skipped.

## Open questions for the team

1. Should the server add the store summary to the `beacons` part (or the manifest) so every package is self-describing? Needs a contract-lane slot and changes the part hash.
2. Maximum package age for detection (30 days proposed) and the treatment of unknown age (excluded proposed).
3. Make `MatchedBeaconSummary.beaconId` optional instead of the placeholder UUID?
4. Online deadline before using offline data (4 s proposed) versus waiting for the 15 s timeout.
