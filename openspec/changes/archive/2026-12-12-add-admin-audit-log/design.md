## Context

Verified facts (paths relative to `backend/indooro_server/src/main/java/at/htl/`):

- `admin/entity/AuditLogEntity` (table `audit_logs`): `entityType` (40), `entityId` (UUID, not null), `action` (40), `actorRole`, `actorLabel`, `actorSubject` (120), `summary` (TEXT), `beforeJson`/`afterJson` (jsonb), `id`, `createdAt`, `updatedAt` from `AuditableEntity`. Indexes: `idx_audit_logs_entity (entity_type, entity_id, created_at DESC)` (V1), `idx_audit_logs_created_at (created_at DESC)` (V18).
- `admin/service/AuditLogService`: `log` (actor from `currentActor()`, `SYSTEM` without identity), `logByAdmin(CurrentAdminUser, ...)`, `getRecentLogs(limit)` (1..100). Writes join the caller's transaction (`@Transactional`). Catalogue writers (`AdminProductResource`, `ProductResource`, `CategoryResource`) catch audit failures and log them because OpenSearch is not part of the PostgreSQL transaction; PostgreSQL writers (stores, beacons, layouts) fail with the mutation.
- `admin/repository/AuditLogRepository`: `listByEntity(type, id)` (unbounded), `listRecent(limit)`.
- `StoreAdminService.getStoreAudit` -> `listByEntity("STORE", storeId)` after `requireStoreAccess`; `StoreAdminResource` `GET /api/stores/{storeId}/audit` (`getStoreAudit`).
- `resource/admin/AdminLogResource`: `GET /api/admin/logs` (`listAuditLogs`, `@RolesAllowed("admin")`).
- Call sites and the entity id they use: `StoreAdminService` `STORE`/store id; `RegionAdminService` `REGION`/region id; `StoreLayoutAdminService` `LAYOUT`/layout version id (store known); `LayoutUnderlayService` `LAYOUT_UNDERLAY`/store id; `BeaconAdminService` `BEACON`/beacon id (`ASSIGN` response and `RELEASE` assignment carry `storeId`); `AccessAssignmentService` `USER_ACCESS`/assignment id (snapshots contain Keycloak subject and e-mail); `AdminProductResource` `PRODUCT_CATALOG`/store id and `PRODUCT`/`AuditEntityIds.product(id)` (market code only in the summary); `ProductResource` (legacy) `PRODUCT`, `PRODUCT_CATALOG`-like bulk with `AuditEntityIds.productBulk(marketKey)`; `CategoryResource` `CATEGORY`; `RecipeService` `RECIPE*`; `LayoutService` `LEGACY_LAYOUT`.
- `AdminResource` (`/api/admin/index/create|reindex|activate`, `DELETE /api/admin/index`) has `requireAdmin` and no audit call.
- `AdminAccessService`: `requireStoreAccess(storeId)`, `requireRegionAccess`, `effectiveRegionFilter`, `effectiveStoreFilter`, `currentUser().assignment()` with `region`/`store`.
- Tests run without Flyway (`%test.quarkus.flyway.migrate-at-start=false`); SQL is checked only by explicit ITs against PostgreSQL (`UnderlayPostgresIT`, which today runs `DELETE FROM audit_logs ...`). `ResourceAnnotationCoverageTest` shows the reflection pattern over `target/classes`.

## Goals / Non-Goals

Goals:
1. Every audit entry that belongs to a store or region says so, so one query answers "what changed in this store".
2. A scoped read API with filters and stable paging; region and store managers see their own scope.
3. The table cannot be edited or emptied by application code or by a stray SQL statement.
4. A new admin mutation without an audit entry (or a written exemption) fails the build.

Non-goals: retention and export, hash chains or external sinks, auditing reads, rewriting existing snapshots, changing `/api/admin/logs`.

## Decisions

### D1 Scope columns on `audit_logs`

`store_id UUID NULL`, `region_id UUID NULL`, set at write time, no foreign key (a hard-deleted store must not break or erase history; stores are archived today, so this is defence). Indexes `idx_audit_logs_store (store_id, created_at DESC, id DESC)` and `idx_audit_logs_region (region_id, created_at DESC, id DESC)`, both `WHERE ... IS NOT NULL`.

Alternatives: (a) join per entity type at read time (beacon -> assignment -> store changes over time, layout row fine, product impossible, deleted rows lose the link): rejected; (b) encode store in `entity_type` or `summary` and parse: rejected; (c) separate `audit_scopes` link table: more joins for one value: rejected.

Backfill (same migration, one UPDATE per rule, only where the store row exists, `ON` conditions use text comparison for JSON ids so a bad value cannot fail the migration):
- `entity_type='STORE'`: `store_id = entity_id`.
- `'REGION'`: `region_id = entity_id`.
- `'LAYOUT'`: store of `layout_versions.id = entity_id`.
- `'LAYOUT_UNDERLAY'`, `'PRODUCT_CATALOG'`: `entity_id` is the store id.
- `'BEACON'` and action `ASSIGN`: `after_json->>'storeId'`; `RELEASE`: `before_json->>'storeId'`.
- Afterwards `region_id` for every row with `store_id` from `stores.region_id` (the store's region at migration time; stores can change region later, the entry keeps the region it was written under).
- Everything else stays NULL (global: `CATEGORY`, `RECIPE*`, `LEGACY_LAYOUT`, `USER_ACCESS`, `PRODUCT` rows whose market is only in the summary text; no text parsing).

### D2 `AuditScope` and write API

`record AuditScope(UUID storeId, UUID regionId)` with `NONE`, `of(StoreEntity)` (store id and `store.region.id`), `ofRegion(UUID)`. `AuditLogService.log(...)` and `logByAdmin(...)` get overloads with a leading or trailing `AuditScope` parameter; the existing signatures stay and delegate with `NONE` so a missed call site compiles but is caught by D5. Call sites with the store at hand pass `AuditScope.of(store)`: `StoreAdminService` (all), `StoreLayoutAdminService`, `LayoutUnderlayService`, `AdminProductResource` (`ResolvedStore` provides id; region looked up once through `StoreRepository.findById`), `BeaconAdminService` `ASSIGN`/`RELEASE` (assignment store) and `UPDATE`/`ARCHIVE`/`CREATE` (store of the active assignment if present, else NONE). `RegionAdminService` uses `ofRegion`. `AccessAssignmentService` uses NONE on purpose: its snapshots hold the Keycloak subject and e-mail, so those entries stay admin only.

### D3 Append-only trigger

```
CREATE FUNCTION audit_logs_guard() RETURNS trigger AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN RAISE EXCEPTION 'audit_logs is append-only'; END IF;
  IF TG_OP = 'DELETE' AND coalesce(current_setting('indooro.audit_purge', true), '') <> 'on'
     THEN RAISE EXCEPTION 'audit_logs is append-only'; END IF;
  RETURN OLD;
END $$ LANGUAGE plpgsql;
CREATE TRIGGER trg_audit_logs_guard BEFORE UPDATE OR DELETE ON audit_logs
  FOR EACH ROW EXECUTE FUNCTION audit_logs_guard();
```

The migration itself runs the backfill UPDATE BEFORE the trigger is created. `RETURN OLD` for DELETE with the switch on. A superuser or table owner can still drop the trigger; this is a guard against mistakes and application bugs, not against a database administrator (stated in the spec). `UnderlayPostgresIT` and any other IT that deletes audit rows sets `SET LOCAL indooro.audit_purge = 'on'` in the same transaction; the retention job of EP-47 may do the same.

Alternatives: revoke UPDATE/DELETE from the application role (the role is not defined in the repository, `k8s/` and `docker-compose.yml` use one role for Flyway and runtime; changing roles is infrastructure): rejected; `ON DELETE` rules: weaker and hidden.

### D4 Read API

`GET /api/admin/audit-events`, operationId `listAuditEvents`, tag `admin-logs`, `@RolesAllowed({"admin","region-manager","store-manager"})`.

Query: `storeId`, `regionId`, `entityType` (exact, upper case, <= 40), `action` (exact), `actor` (case-insensitive prefix of `actorLabel`, <= 120), `from`, `to` (ISO instants, `from` inclusive, `to` exclusive, `from` < `to`, else 400), `limit` (default 25, 1..100), `cursor`.

Scope (computed first, never from the request): `admin` no restriction; `region-manager` forced `region_id = own region`; `store-manager` forced `store_id = own store`. A requested `storeId`/`regionId` outside scope answers 403 through `requireStoreAccess` / `requireRegionAccess` (same behaviour as the other admin lists via `effectiveRegionFilter`/`effectiveStoreFilter`). Unscoped rows (both ids NULL) are returned to admin only; rows with `entity_type='USER_ACCESS'` to admin only even if a future writer sets a scope.

Order: `created_at DESC, id DESC`. Cursor: base64url of `<createdAt micros>:<uuid>`; the query is `(created_at, id) < (:t, :id)`; a malformed cursor is 400. `nextCursor` is null on the last page. Rows written during paging never duplicate or skip older rows (keyset). One extra row is fetched to decide `nextCursor`.

Response `AuditEventPage { entries: AuditEvent[], nextCursor: string|null }`, `AuditEvent { id, createdAt, entityType, entityId, action, summary, actorRole, actorLabel, storeId, regionId }`. `actorSubject` is not returned by the list.

`GET /api/admin/audit-events/{id}` returns `AuditEventDetail` = `AuditEvent` + `actorSubject` (admin only, else null) + `before`, `after` (JSON or null), `beforeTruncated`, `afterTruncated`. A snapshot above 64 KiB serialized is replaced by `null` with the flag set (layout snapshots can be large; the full text stays in the database). 404 for an unknown id and for an id outside the caller's scope (no existence leak).

`GET /api/stores/{storeId}/audit`: `requireStoreAccess`, then `store_id = :storeId order by created_at desc, id desc limit 200`, same `AuditLogResponse`. Entries written before the migration and not backfilled are not shown there (only unscoped ones).

`/api/admin/logs` is unchanged (admin, newest N).

### D5 Coverage guard

`AdminMutationAuditCoverageTest` scans `target/classes` like `ResourceAnnotationCoverageTest`, collects every method with `@POST`, `@PUT`, `@PATCH` or `@DELETE` in `at.htl.resource.admin` and in the classes directly in `at.htl.resource` (`AdminResource`, `CategoryResource`, `ExportResource`, `ImportResource`, `LayoutResource`, `ProductResource`) and compares `class#method` with the checked-in resource `src/test/resources/audit-coverage.properties`: `Class#method=ENTITY_TYPE` or `Class#method=EXEMPT: reason`. Missing entry, entry without a method, and `EXEMPT` without a reason fail. It proves that the author thought about auditing, not that the call runs; the behaviour tests of each writer remain (`CatalogMutationAuditTest` pattern). Initial exemptions: `ExportResource#exportBelegplanPdf` and `ImportResource#convertPdfToJson` (convert a document, no state change). The mobile package (`at.htl.resource.mobile`, anonymous upsell events) is not scanned.

### D6 Index operations

`AdminResource` writes `SEARCH_INDEX` entries (`CREATE`, `DELETE`, `REINDEX`, `ACTIVATE`) with entity id `AuditEntityIds.searchIndex()` (name based like the catalogue ids), summary with the index name where the call has one, no snapshots. Like the catalogue writers, an audit failure is logged and does not change the response.

### D7 Admin UI

Route `/admin/audit/` (nav "Änderungsprotokoll", roles admin, region-manager, store-manager), candidate path `audit` in `candidate-paths.mjs`. Page: filter bar (store select limited to the caller's stores via the existing store list API, entity type, action, actor, from, to), table (time, entity type, action, summary, actor, store), "Mehr laden" with the cursor, row opens a detail panel with before/after rendered as escaped, pretty-printed text and the truncation notice. Pure module `auditLog.ts` (query string building, cursor handling, label mapping of entity types and actions to German) with node tests. Store detail history gets a link "Alle Änderungen" to `/admin/next/audit/?storeId=...`.

## Data shapes

See D4. `AuditEventDtos` records mirror the OpenAPI schemas, `Instant` serialised as ISO-8601 like the rest of the admin API.

## Error cases

400 invalid `from`/`to`/`limit`/`cursor`/`entityType` length; 401/403 as for all admin routes; 403 for a `storeId`/`regionId` outside scope; 404 for detail outside scope. A write without scope is valid (global entries).

## Risks

- A missed call site writes an entry without scope: the store history misses it silently. Mitigation: D5 map names the entity type; service tests per writer assert the scope argument; open question 2 asks for a stricter rule.
- The trigger breaks tests or tools that delete audit rows (one known IT). Mitigation: `indooro.audit_purge`, documented in the migration comment and tasks.
- Region of an entry is the region at write time; moving a store later leaves old entries under the old region. Accepted; stated in the spec.
- The backfill touches every audit row once; the table is small today (pilot), no batching.
- `GET /api/stores/{id}/audit` now returns more entry types; the store detail renders `entityType` and `action` already.

## Migration

One file, number assigned at merge time: add columns, backfill, indexes, create function and trigger (in this order). Rollback: drop trigger, function, indexes, columns (`DROP TRIGGER` first). Old application versions keep working with the new columns (nullable) but would fail on DELETE or UPDATE of audit rows, which they never do.

## Open questions for the team

1. Should the audit rows ever be purged (retention period, who may set `indooro.audit_purge`)? Depends on EP-47 and legal wording.
2. Should a write without scope for a store-bound entity type be a hard error (fail fast) instead of a global entry?
3. Is a CSV export of the audit view required for the pilot evaluation? Not included.
4. May region and store managers see `actorLabel` of other users in their scope (current behaviour of the store history: yes)?
5. Should failed audit writes for catalogue operations block the operation (today: log only, by design because OpenSearch is not transactional)?
