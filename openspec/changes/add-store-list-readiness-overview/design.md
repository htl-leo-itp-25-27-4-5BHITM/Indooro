## Context

Verified state:

- `StoreAdminService.listStores(query, regionId, status, hasActiveLayout, sort, page, size)`: HQL built with `s.status`, `adminAccessService.effectiveRegionFilter` and `effectiveStoreFilter` (this is the role scope: `admin` all, `region-manager` own region, `store-manager` own store), `storeRepository.listPageIds`, `countWhere`, then a fixed number of queries per page (`listWithRegionByIds`, `beaconAssignmentRepository.countActiveByStoreIds`, `layoutVersionRepository.listStoreIdsWithActiveLayout`). `toSummaryResponse(store, beaconCount, hasActiveLayout)` builds `StoreDtos.StoreSummaryResponse(id, storeCode, name, city, latitude, longitude, status, region, activeBeaconCount, hasActiveLayout, released)`.
- `StoreReadinessService.evaluate(storeId, radius)`: `requireStoreAccess`, store, beacons, ACTIVE version via `layoutVersionRepository.findActiveByStoreId`, products via `StoreProductSource.loadStoreProducts` (OpenSearch, `MAX_PAGES = 20`, `IOException` -> 503), pure `StoreReadinessEvaluator`. `radius == null` means the default radius of the store's profile (`StoreEntity.readinessProfile`, default `market`).
- `StoreReadinessResource` (`@RolesAllowed({"admin","region-manager","store-manager"})`) is the only caller of `evaluate`; `StoreAdminService.releaseStore` will also call it after EP-16.
- `StoresPage.tsx`: query state in the URL (`readStoreQuery`, `storeQueryString`, `storeApiPath`), filters in a GET form, `DataTable` with a Layout pill, German UI.
- After EP-16 the report has `stage`, `reachedStage`, `blockingCount`, `warningCount`, `infoCount`, `status` (`ReadinessDtos.ReadinessReport` extended).

## Goals / Non-Goals

**Goals:**
- One glance at the store list tells the stage of every store in scope, filterable by stage and by "has blocking findings".
- The list request keeps a fixed query count and never touches OpenSearch.
- Role scope of the list is unchanged; nobody sees a store's readiness outside their scope.
- Honest about age: a cached value is labelled with its time and marked stale or unknown.

**Non-Goals:** recomputation jobs, finding details, stage history, a new page, changing stage rules.

## Decisions

### 1. Cached snapshot, not live aggregate

Alternatives: (a) evaluate every store of the page live: up to 20 x (20 catalogue pages + coverage) per list load, and a down catalogue would make the whole list answer 503; rejected. (b) Scheduled job that recomputes all stores: new moving part (scheduler, load at night, failure handling) and still stale between runs; deferred, noted as follow-up. (c) Snapshot written whenever a default-radius report is computed, plus an explicit bounded refresh: chosen; no new infrastructure, cost only where someone already pays for an evaluation.

### 2. Table `store_readiness_snapshot`

Migration `V<next>__store_readiness_snapshot.sql` (next free number at merge time; V27 is the latest as of 2026-12-07, EP-16 adds one too). Columns: `store_id uuid primary key references `stores(id)``, `stage varchar(32) not null`, `reached_stage varchar(32) not null`, `status varchar(16) not null` (RED/YELLOW/GREEN), `blocking_count int not null`, `warning_count int not null`, `info_count int not null`, `layout_version_id uuid null`, `released boolean not null`, `computed_at timestamptz not null`. Check constraints list the allowed stage and status values. Index on `(stage)`. The store table is `stores` (`StoreEntity`). Upsert by primary key; last writer wins (both writers computed from current data, so a race only swaps two near-identical rows).

### 3. What is recorded and when

`ReadinessSnapshotService.record(ReadinessReport report, boolean released)` maps `stage`, `reachedStage`, `status`, the three counts, `report.layoutId` (null without active layout) and the store's `released`. `StoreReadinessService.evaluate` calls it only when `requestedRadius == null` (a custom radius is an exploratory view, not the store's state). It runs in its own transaction (`@Transactional(REQUIRES_NEW)` on the snapshot bean), wrapped in try/catch: log at WARN, never rethrow. A report that fails (503, 404, 403) records nothing and leaves the old snapshot.

### 4. List response and staleness

`StoreSummaryResponse.readiness` (nullable) `{stage, reachedStage, status, blockingCount, warningCount, infoCount, computedAt, stale, staleReasons[]}`. `staleReasons` values: `AGE`, `LAYOUT_CHANGED`, `RELEASE_CHANGED`. Computed in a pure function `SnapshotStaleness.evaluate(snapshot, currentActiveVersionId, currentReleased, now, maxAge)`. `currentActiveVersionId` comes from one extra grouped query for the page ids (`LayoutVersionRepository.listActiveVersionIds(Collection<UUID>)` returning `Map<UUID, UUID>`), the snapshot rows from one `listByStoreIds(Collection<UUID>)`. Total additional queries per page: 2, independent of page size. Max age from `indooro.readiness.snapshot.max-age` (ISO duration, default `PT24H`).

Known limit, stated in the UI text and the runbook line: beacon assignment changes and product changes do not change `layoutVersionId`, so a snapshot can be wrong before it ages out. The age display is the honest mitigation; the refresh button the remedy. Not solved by hooking every mutation (many write paths, high coupling).

### 5. Filters

`readinessStage`: unknown value answers 400 `Ungültige Bereitschaftsstufe.`. Values `NONE..RELEASED` filter by `r.stage` of the snapshot; `UNKNOWN` filters stores without snapshot (`not exists`). Both use an `exists`/`not exists` subquery in the existing HQL, next to the `hasActiveLayout` clause. `readinessBlocking=true`: `exists (... r.blockingCount > 0)`; `false`: `exists (... r.blockingCount = 0)`. Filters act on cached values (documented in the OpenAPI description) and are combined with the existing scope filters by AND, so scope can never be widened by a filter. Sorting by readiness is not offered (open question).

### 6. Refresh endpoint and role scope

`POST /api/stores/readiness-overview/refresh`, new resource class `StoreReadinessOverviewResource`, `@RolesAllowed({"admin","region-manager","store-manager"})` (the same set as the readiness resource). A literal path segment wins over `/{storeId}` in JAX-RS, checked by a resource test. Body `storeIds` 1 to 10 distinct ids else 400. For each id in order: `adminAccessService` store-access check (the same call `StoreReadinessService.evaluate` makes; a `ForbiddenException` becomes result `forbidden`, a missing store `not_found`); a snapshot younger than 5 minutes gives `skipped`; else `StoreReadinessService.evaluate(id, null)` (which records) gives `refreshed`; a 503 gives `failed` and the loop continues. The call is synchronous and sequential: worst case 10 evaluations, accepted because it is an explicit operator action; the UI disables the button while it runs. Role rule: refresh writes only a cache and exposes nothing the caller cannot already read through `GET /readiness`, so every role with store access may call it. When EP-49 adds `store-viewer`, the method-level role list of this resource follows the readiness resource (viewer included); if the team wants viewers excluded because of load, that is open question 2.

### 7. Audit (EP-48) and history

The snapshot is a derived cache, not a decision; refresh is not audited. Stage transitions over time are not stored here: the snapshot overwrites. A history of stage changes belongs to EP-48/EP-20 and the release override audit of EP-16. The list shows only "now".

### 8. Admin UI

`StoreSummary` type gets `readiness`. Column "Bereitschaft": a pill with the stage label from a map in `storeReadinessOverview.ts` (`NONE` "Keine Stufe", `DATA_COMPLETE` "Daten vollständig", `ROUTABLE` "Routenfähig", `COVERAGE_PLANNED` "Abdeckung geplant", `FIELD_VERIFIED` "Feld geprüft", `RELEASED` "Freigegeben"), color by `status`, second line "n blockierend, m Warnungen", third line "Stand vor 3 Std." with "veraltet" when `stale`; `readiness == null` shows "nicht berechnet". Never shows "Feld geprüft" for anything but the backend stage (no client-side derivation; AD-9 stays with EP-16). `StoreQuery` gets `stage` and `blocking` (URL params `stage`, `blocking`), `storeApiPath` maps them to `readinessStage` and `readinessBlocking`; invalid URL values fall back to empty like `layout`. Button "Bereitschaft aktualisieren" posts the ids of the loaded page (first 10) and reloads; the result line reports counts ("7 aktualisiert, 3 übersprungen, 0 fehlgeschlagen"). Table gets one more column; the mobile column classes (`col-mid`) are reused so the narrow layout hides it before Layout.

## Risks / Trade-offs

- Stale or missing snapshots at rollout: all stores show "nicht berechnet" until someone opens a readiness page or refreshes. Runbook line; optional first-fill by the refresh button page by page.
- Filter on cached stage can hide a store that changed since; the stale marker is the signal, filter description says "Stand der letzten Berechnung".
- Write on a read endpoint (`GET /readiness` records a snapshot): small side effect, isolated in its own transaction and swallowed on failure; a read-only DB replica setup would log warnings (none exists here).
- Refresh of 10 stores can take long if the catalogue is slow; no timeout beyond the HTTP one; the per-store `failed` result keeps the rest.
- Enum drift: if EP-16 renames a stage, the check constraint and the UI map fail loudly in tests (task 1.3 compares against `ReadinessStage.values()`).

## Migration Plan

Additive table and optional fields. Deploy backend, then admin-ui (it tolerates `readiness` missing). Rollback: redeploy the previous image; the table is unused by it. No data backfill.

## Test Strategy

- Linux cloud: `SnapshotStalenessTest` (pure: age, layout changed, release changed, null layout, exactly at max age), `ReadinessSnapshotServiceTest` (mapping from a report, write failure swallowed), `StoreAdminServiceTest` additions (filters `readinessStage`, `UNKNOWN`, `readinessBlocking`, role scope for region-manager and store-manager, fixed query count with 20 stores), `StoreReadinessOverviewResourceTest` (routing wins over `/{storeId}`, 400 for 0 and 11 ids, per-store results `refreshed`, `skipped`, `forbidden`, `failed`), `StoreReadinessResourceTest` (snapshot recorded for default radius, not for `?radius=`), admin-ui `storeReadinessOverview.test.ts` and `StoresPage.test.ts` (query round trip, labels, "nicht berechnet", "veraltet").
- Local (Mensch): none required; optional look at the page with the local stack.
- Devices: none.

## Definition of Done

- The list answers with a constant number of additional queries (2) for 1 and for 20 stores (test counts statements or asserts the batch methods are used).
- A store-manager never receives readiness for another store, with or without filters.
- A custom-radius readiness call does not change the snapshot.
- OpenAPI and generated types updated; `openspec validate add-store-list-readiness-overview --strict` green.

## Open Questions

- Is a scheduled nightly refresh wanted (needs a scheduler decision), or is manual refresh plus write-through enough?
- May `store-viewer` (EP-49) trigger the refresh, given it costs an OpenSearch scan? Implemented: yes, rate-limited by the 5-minute skip.
- Should the list be sortable by stage (needs the snapshot join in `ORDER BY`; `UNKNOWN` first or last)?
- Maximum age default 24 h: acceptable for the pilot?
