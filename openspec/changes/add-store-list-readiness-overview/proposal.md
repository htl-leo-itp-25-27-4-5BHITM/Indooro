## Why

An operator who looks after many stores cannot see which store is ready for what. Verified:

- `GET /api/stores` (`StoreAdminResource.listStores` -> `StoreAdminService.listStores`) returns `StoreSummaryResponse` with only `activeBeaconCount`, `hasActiveLayout` and `released`. The admin UI `StoresPage.tsx` shows a "Layout" pill (Aktiv/Fehlt) and nothing about readiness. To learn the readiness of 40 stores the operator opens 40 detail pages.
- The readiness report exists only per store: `GET /api/stores/{storeId}/readiness` (`StoreReadinessResource`) -> `StoreReadinessService.evaluate`. `StoreDetailPage` shows it for one store (`StoreSetupSection`, `add-store-setup-checklist`). The queue idea EP-57 (store setup dashboard) was dropped as covered by `StoreDetailPage`; this change is the remaining cross-store gap.
- `add-staged-store-readiness` (EP-16, AD-11) adds `stage`, `reachedStage`, `blockingCount`, `warningCount`, `infoCount` to the report, but also only per store ("single-store only", its design decision 7).
- The report is expensive: `StoreReadinessService.evaluate` loads assigned beacons, the active layout and the store's products by scanning OpenSearch (`StoreProductSource.loadStoreProducts`, up to `MAX_PAGES = 20` pages), then computes coverage (and, after EP-12, reachability). Running it for each of the 20 stores of a list page on every list load would add up to 20 catalogue scans and a CPU-heavy evaluation to a request that today needs a fixed small number of SQL queries (see the comment "Fixed query count per page" in `StoreAdminService.listStores`).

## What Changes

- New table `store_readiness_snapshot` (one row per store): the last computed default-radius report reduced to `stage`, `reachedStage`, `status`, `blockingCount`, `warningCount`, `infoCount`, `layoutVersionId`, `released`, `computedAt`. Nothing else (no findings, no evidence).
- Write-through: every default-radius evaluation (`StoreReadinessService.evaluate` with `radius == null`) records its snapshot after the report is built. A failed snapshot write is logged and never fails the report.
- `StoreSummaryResponse` gets an optional `readiness` object (`stage`, `reachedStage`, `status`, counts, `computedAt`, `stale`), `null` when no snapshot exists. `stale` is computed from three cheap facts: age above a configured limit (default 24 h), snapshot `layoutVersionId` differs from the store's current ACTIVE version, or snapshot `released` differs from the store's flag.
- `GET /api/stores` gets two filters on the cached values: `readinessStage` (one of `NONE|DATA_COMPLETE|ROUTABLE|COVERAGE_PLANNED|FIELD_VERIFIED|RELEASED|UNKNOWN`, `UNKNOWN` = no snapshot) and `readinessBlocking` (boolean: `blockingCount > 0`). The list never evaluates readiness itself.
- New `POST /api/stores/readiness-overview/refresh` with `{ "storeIds": [uuid, ...] }` (1 to 10 ids): evaluates and records the snapshot for each store the caller has access to, skips ids whose snapshot is younger than 5 minutes, and answers per store `refreshed`, `skipped` (fresh), `forbidden`, `failed` (catalogue unavailable). Bounded, sequential, no background job.
- Admin UI `StoresPage.tsx`: column "Bereitschaft" (stage label, counts, "Stand vor 3 Std.", marker "veraltet" or "nicht berechnet"), a stage filter and a "nur mit blockierenden Befunden" filter, and a button "Bereitschaft aktualisieren" that refreshes the stores of the current page (at most 10, first ten) and reloads the list. German texts. Links the cell to the store's readiness page.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-platform-management`: the store list shows and filters the cached readiness stage; refresh endpoint; scope rules (all ADDED; the existing requirement "Store and beacon lists support filters" stays unchanged).

## Impact

- Backend (new or changed): `admin/entity/StoreReadinessSnapshotEntity.java`, `admin/repository/StoreReadinessSnapshotRepository.java`, `admin/readiness/ReadinessSnapshotService.java` (record, staleness, refresh), `admin/readiness/StoreReadinessService.java` (call after evaluate), `admin/service/StoreAdminService.java` (`listStores`: two filters, one grouped snapshot lookup, one active-version lookup), `admin/repository/LayoutVersionRepository.java` (active version ids for a set of stores), `admin/dto/StoreDtos.java` (`readiness` on `StoreSummaryResponse`), `resource/admin/StoreAdminResource.java` (two query params), new `resource/admin/StoreReadinessOverviewResource.java`, migration `V<next>__store_readiness_snapshot.sql`, `application.properties` key `indooro.readiness.snapshot.max-age`, `openspec/specs/shared-api/openapi.yaml`.
- Admin UI: `admin-ui/src/StoresPage.tsx`, `StoresPage.test.ts`, a small helper `admin-ui/src/storeReadinessOverview.ts` (labels, age text) with test, generated `api/generated/schema.d.ts`.
- API: additive (optional response field, two optional query params, one new POST path).
- Dependencies: hard `add-staged-store-readiness` (EP-16): `stage`, `reachedStage` and the counts of the report must exist (task 0.1 stops otherwise). Queue row said "EP-16, EP-57"; EP-57 was dropped, so the dependency is EP-16 only. Soft: `add-store-staff-roles` (EP-49: `store-viewer` and `store-editor` see the column within their store; refresh rule in design decision 6), `add-admin-audit-log` (EP-48: refresh is not audited, see design decision 7), `add-layout-publish-workflow` (EP-52) and `add-layout-save-concurrency-and-history` (EP-20): they change the active version, which only makes snapshots stale, handled by the staleness rule.
- Lane: primary `layout` (the backend part is a readiness consumer and shares `ReadinessDtos`, `StoreReadinessService`, `openapi.yaml` and the Flyway folder with EP-16, so the same lane serialises them). Secondary `admin-ui` for `StoresPage.tsx` only (task group 3); no other admin-ui change competes for that file except possibly EP-55 (accessibility), soft conflict.
- Shared files that can conflict: `StoreAdminService.java`, `StoreDtos.java`, `StoresPage.tsx`, `openapi.yaml`, Flyway folder, `StoreReadinessService.java`.
- Cloud class 1 (Postgres-free unit tests for staleness and mapping; resource tests with Quarkus test profile as for `StoreReadinessResourceTest`).
- Not in this change: a materialised or scheduled recomputation job, reading findings or evidence in the list, per-store history of stages (EP-48/EP-20), notifications, an export, a dashboard page (EP-57 stays dropped), changing readiness rules or stage definitions (EP-16), the mobile API.
