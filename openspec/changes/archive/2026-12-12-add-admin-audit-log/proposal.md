## Why

The idea of this row was "who changed layout, catalogue, beacons, release state: append-only audit log with admin view". Most of it exists; verified against the code, the open gap is narrower:

- **Exists.** Table `audit_logs` (V1, `actor_subject` V16, index V18) with entity type, entity id, action, actor role/label/subject, German summary and `before_json`/`after_json`; `AuditLogService.log` / `logByAdmin` / `currentActor`; entries for `REGION`, `STORE` (create, update, archive, `RELEASE`, `WITHDRAW`), `BEACON` (create, update, archive, `ASSIGN`, `RELEASE`), `LAYOUT` (create, activate), `LAYOUT_UNDERLAY`, `LEGACY_LAYOUT`, `PRODUCT`, `PRODUCT_CATALOG` (`BULK_IMPORT`), `CATEGORY`, `RECIPE*`, `RECIPE_TAG`, `USER_ACCESS` (EP-15 adds import-session steps, EP-20 adds `LAYOUT/RESTORE`). Admin views: `GET /api/admin/logs?limit=` (role `admin`, newest N <= 100, no filter, no paging; used by `Dashboard.tsx` and `DiagnosticsPage.tsx`) and `GET /api/stores/{storeId}/audit` (any role with store access) in the store detail "Änderungsverlauf".
- **The store history is almost empty.** `StoreAdminService.getStoreAudit` calls `auditLogRepository.listByEntity("STORE", storeId)`. Beacon entries carry the beacon id, layout entries the layout version id, catalogue imports `PRODUCT_CATALOG` with the store id, products a name-based id (`AuditEntityIds.product`), so none of them appears in the history of the store they changed. The list is also unbounded. Nobody can answer "who changed anything in store X last week" without SQL.
- **No scope.** `audit_logs` has no store or region column, so a region or store manager cannot be given an audit view of their own scope; `/api/admin/logs` is therefore admin-only.
- **Not append-only.** Nothing prevents an UPDATE or DELETE of an audit row (`AuditLogEntity` extends `AuditableEntity` with `@PreUpdate`; no database guard). `UnderlayPostgresIT` itself deletes audit rows.
- **Coverage is by convention.** `AdminResource` index operations (`createProductIndex`, `deleteProductIndex`, `reindexProducts`, `activateProductIndex`) change the catalogue search state and write no audit entry. Nothing fails when a new admin mutation forgets to audit.

## What Changes

- New nullable columns `audit_logs.store_id` and `audit_logs.region_id` (no foreign key, so history survives deletes), index `(store_id, created_at DESC, id DESC)` and `(region_id, created_at DESC, id DESC)`, backfill of existing rows where the store is certain (see design).
- Database guard: a trigger rejects UPDATE of any `audit_logs` row and DELETE unless the transaction sets `indooro.audit_purge = 'on'` (reserved for a later, explicit retention job; not used by the application in this change).
- `AuditLogService`: overloads that take an `AuditScope` (store id, region id; `AuditScope.of(StoreEntity)`), all existing call sites that know their store pass it. The catalogue index operations get audit entries (`SEARCH_INDEX`).
- New read API `GET /api/admin/audit-events` (filters `storeId`, `regionId`, `entityType`, `action`, `actor`, `from`, `to`; keyset paging with `limit` <= 100 and an opaque `cursor`) and `GET /api/admin/audit-events/{id}` (before/after snapshots, each capped at 64 KiB). Roles: `admin` sees everything, `region-manager` the entries of the own region, `store-manager` the entries of the own store. Entries without scope and `USER_ACCESS` entries are admin only.
- `GET /api/stores/{storeId}/audit` now reads by `store_id` (beacon, layout, underlay, catalogue entries appear), newest 200. Response shape unchanged.
- Admin UI: page "Änderungsprotokoll" (`/admin/audit/`, all three roles) with filters, paging and a detail drawer for before/after; the store detail history links to it with the store filter.
- Guard test: every JAX-RS mutation method under the admin and legacy write resources is listed in a checked-in map (entity type, or exemption with reason); a new mutation without an entry fails the build.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `backend-core`: MODIFIED "Admin mutations are transactional and audited" (scope columns, audit readable by scope, not only `admin`); ADDED requirements for append-only storage and for the mutation coverage guard.
- `admin-platform-management`: MODIFIED "Audit logs are admin-visible operational history"; ADDED requirements for the scoped audit event API and the audit page.

## Impact

- Backend: `admin/entity/AuditLogEntity.java`, `admin/repository/AuditLogRepository.java`, `admin/service/AuditLogService.java`, new `admin/service/AuditScope.java`, `admin/service/AuditEventService.java`, `admin/dto/AuditEventDtos.java`, new `resource/admin/AuditEventResource.java`, one-line scope arguments in `StoreAdminService`, `RegionAdminService`, `StoreLayoutAdminService`, `LayoutUnderlayService`, `BeaconAdminService`, `AccessAssignmentService` (explicitly unscoped), `AdminProductResource`, `ProductResource`, `AdminResource` (new entries). `StoreAdminService.getStoreAudit`.
- Migration: one Flyway file, "next free number at merge time" (latest on main is `V20__store_released.sql`; EP-14, EP-15, EP-16, EP-18 also add one, TD-7).
- API: `openspec/specs/shared-api/openapi.yaml` (two operations, schemas `AuditEventPage`, `AuditEvent`, `AuditEventDetail`), generated types via `npm run contract:types`. Contract file: one change at a time. `listAuditLogs` and `getStoreAudit` keep their shape.
- Admin UI: `admin-ui/src/AuditLogPage.tsx`, `auditLog.ts` + `auditLog.test.ts`, `routes.ts`, `routes.test.ts`, `main.tsx`, `StoreDetailPage.tsx` (link), `scripts/candidate-paths.mjs`, Playwright `tests/browser/audit-log.spec.ts`.
- Dependencies by EP id: none hard. Soft EP-15 (adds `PRODUCT_CATALOG` session entries: they must pass the store scope; the guard map lists them), EP-20 (`LAYOUT/RESTORE`), EP-16 (release override reason), EP-45 (`OFFER` entries must pass the store scope and be listed in the coverage map), EP-47 (retention: this change deletes nothing and defines the `indooro.audit_purge` switch only). Shared files that can conflict: `StoreLayoutAdminService.java`, `AdminProductResource.java`, `StoreAdminService.java`, `openapi.yaml`, `Flyway` numbering, `routes.ts`.
- Lane `backend-platform` (defined once in `backlog.yaml` by EP-46; this change only extends its path list with the audit classes). It touches `admin-ui/src/AuditLogPage.tsx` and route files, which are not in the `layout` or `editor` lane.
- Cloud class 1: JUnit with mocks and reflection, `node --test`, Playwright with a mocked API. The trigger and the backfill are checked by an explicit PostgreSQL IT tagged `(Lokal: PostgreSQL)` (CI has no database, as for `UnderlayPostgresIT`).
- NOT in this change: retention, purge or export of audit rows (EP-47 owns retention periods; export is open question 3); tamper evidence beyond the trigger (hash chain, external sink); auditing reads or failed logins; auditing mobile or anonymous requests; changing the content of `before_json`/`after_json` of existing writers (layout snapshots stay large); the Diagnose page and `/api/admin/logs` (unchanged); store staff roles (EP-49); Keycloak events.
