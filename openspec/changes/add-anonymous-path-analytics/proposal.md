## Why

Store managers have no evidence of where shoppers actually walk, so shelf placement, aisle layout and beacon planning are decided without it. The program wants an aggregated heat map of walked cells per store, but only if it cannot identify a person or a device.

Evidence (verified in the code base):

- No such data exists. The only shopper telemetry is `POST /api/mobile/upsell/events` (`MobileUpsellResource.recordEvent`, entity `UpsellEventEntity`, table `upsell_events`). It stores an event type, product ids, a store and a hashed `session_hash` (`UpsellSuggestionService.hashOptional`). That pattern must not be reused for paths: a session hash over a series of positions is a pseudonymous track.
- The 1 m cell grid is the shared spatial frame (AD-4, `openspec/changes/define-spatial-store-model`, layout `gridSize` validated in `LayoutDocumentValidator`), so cell coordinates are a natural, coarse unit that needs no new identity.
- Retention today covers upsell data only (`DataRetentionJob`, `DataRetentionService`); new store-wide data needs its own bounded lifetime, and the program row EP-47 (`add-privacy-and-retention-controls`) is still an idea.
- The mobile rate limit (`MobileRateLimitFilter`) keys on the client address in memory only and stores nothing, which is the property this change needs for abuse control.

## What Changes

- New capability `path-analytics` (backend only). New Java package `at.htl.analytics` with:
  - an anonymous ingest route `POST /api/mobile/path-analytics/stores/{storeId}/walks`. The body is one finished walk as a set of 1 m cells, nothing else. No session id, device id, timestamp, user agent, or position order. The server adds the walk to counters and discards it; no per-walk row exists.
  - counters per store, ISO week (UTC) and cell: the number of walks that touched the cell at least once, plus the number of walks per store and week.
  - an admin read route `GET /api/stores/{storeId}/path-analytics/heatmap?from=&to=` (roles admin, region-manager, store-manager, `requireStoreAccess`) that returns only closed weeks, and per week only cells whose count is at least k (default 10, never below 5). Suppression is applied per week before any summing, so ranges cannot be subtracted to expose a small count.
  - a scheduled purge of counters older than a configured number of weeks (default 26).
  - a dedicated rate limit for the ingest route (own filter, same `RateLimiter` class).
- Flyway migration (next free number at merge time) for two counter tables.
- OpenAPI operations in `openspec/specs/shared-api/openapi.yaml`, regenerated contract types.
- Defines the lane `backend-platform` in `docs/engineering/backlog.yaml` (first change that uses it).

## Privacy and architecture check

No architecture decision (AD-1 to AD-12) concerns shopper path data; AD-4 only supplies the 1 m cell grid. Two existing statements do apply: `openspec/specs/project-overview/spec.md` says a change that stores customer identities or live customer positions server-side is new scope and not part of the MVP, and `docs/specs/TSD.md` (NFR-07) lists "keine Positionen im Backend". This change stores no identity and no position of a person (only weekly per-cell counters), but it does collect data from shopper devices, so whether that is acceptable is a human and legal decision, recorded as team decision `TD-14`. Backlog status is `blocked-team`; implementation MUST NOT start before TD-14 is answered, and the answer (including any change to the `project-overview` scope text) is recorded first.

## Capabilities

- New: `path-analytics`.
- Related, not modified: `shared-api` (operations added through the contract files, no requirement text changes), `store-layout-management` (read only: grid size).

## Impact

- New files: `backend/indooro_server/src/main/java/at/htl/analytics/**`, `backend/indooro_server/src/main/resources/db/migration/V<next>__path_analytics.sql`, tests under `src/test/java/at/htl/analytics/**`, `docs/pilot-readiness/operations/PATH_ANALYTICS.md` (technical data description, no legal text).
- Edited shared files: `backend/indooro_server/src/main/resources/application.properties` (new `indooro.analytics.*` keys), `openspec/specs/shared-api/openapi.yaml` and generated types (contract rule: one change at a time), `docs/engineering/backlog.yaml` (lane).
- Does not edit `MobileRateLimitFilter`, `MobileStoreResource` or `DataRetentionJob` (lanes `backend-shopper` and EP-47). Reads the layout grid through `MobileStoreService.getCurrentLayoutWithEtag` (layout lane, read only).
- Dependencies: none hard. Soft EP-47: it may later fold the purge into a shared retention job and own the data inventory; this change ships its own purge so it is complete alone. No new library.
- Cloud class 1 (all tests run on Linux with the Postgres test setup of the backend). The producer in the app (collecting visited cells, sending the walk) is NOT in this change: it is a separate `swift` lane change, to be queued, and is `(Lokal: macOS/Xcode)`. Until it exists the endpoint receives no data.
- Not in this change: admin-ui heat map page (separate idea, `admin-ui` lane), any iOS code, per-person or per-device analytics, dwell time, time-of-day or hour buckets, funnels, product-level analytics, legal texts (privacy notice, consent wording, legal basis) which are a team task, deployment or infrastructure changes.
