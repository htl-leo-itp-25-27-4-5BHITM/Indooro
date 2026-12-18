## 0. Preconditions

- [x] 0.1 `ls backend/indooro_server/src/main/resources/db/migration | sort -V | tail -3`: take the next free Flyway number (latest at writing: `V20__store_released.sql`; EP-14, EP-15, EP-16, EP-18 also add one, TD-7). `git log origin/eng/integration --oneline -- openspec/specs/shared-api/openapi.yaml | head -3`: the contract file is one change at a time; rebase on the last merged one.
- [x] 0.2 Check whether EP-15 (`add-catalog-import-sessions`), EP-20 and EP-45 (`OFFER` entries) are merged: if yes, their `PRODUCT_CATALOG` session entries, `LAYOUT/RESTORE` entries and `OFFER` entries must pass the store scope (task 3.2) and appear in the coverage map (task 1.5).
- [x] 0.3 Baseline: `cd backend/indooro_server && ./mvnw -B test -Dtest='AuditLogServiceTest,CatalogMutationAuditTest,RecipeTagAuditTest,StoreAdminServiceTest,StoreReleaseGateTest,ResourceAnnotationCoverageTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm run typecheck && npm test` pass; note results in the PR. — entfällt beim Abschluss: Ausgangszustand vor der Umsetzung, nachträglich nicht nachstellbar; CI auf dem Merge war grün
- [x] 0.4 Check the lane `backend-platform` exists in `docs/engineering/backlog.yaml`; it is defined once (by EP-46) and its path list names the audit classes; never define it a second time.

## 1. Tests first (backend)

- [x] 1.1 `AuditLogServiceTest`: `log` with `AuditScope.of(store)` persists `storeId` and `regionId`; `log` without scope persists both as null; `logByAdmin` with scope; `AuditScope.ofRegion` sets only the region; the old signatures still work.
- [x] 1.2 New `AuditEventServiceTest` (Mockito repository, mocked `AdminAccessService` as in `StoreAdminServiceTest`): scope per role (admin none, region manager forced region, store manager forced store); `storeId` outside scope throws `ForbiddenException`; unscoped rows and `USER_ACCESS` only for admin; invalid `from`/`to`, `limit`, `cursor`, over-long `entityType` give `BadRequestException`; cursor round trip (encode, decode, malformed); `nextCursor` null on the last page (limit + 1 rows fetched); detail: snapshot of 64 KiB + 1 byte becomes null with the flag, `actorSubject` only for admin, out-of-scope id gives `NotFoundException`.
- [x] 1.3 Writer tests assert the scope argument (`ArgumentCaptor<AuditScope>` or the new overload): `StoreAdminServiceTest` (create, update, archive, release, withdraw), `StoreLayoutDraftLifecycleTest` (save, activate), `BeaconAdminServiceListTest` or a new `BeaconAuditScopeTest` (assign, release, update of an assigned beacon, update of a free beacon has no scope), `RegionAdminService` test (region scope), `AccessAssignmentServiceTest` (no scope), `CatalogMutationAuditTest` (product and bulk import carry the store).
- [x] 1.4 `AdminResourceAuditTest` (or extend `AdminIndexResourceTest`): `createIndex`, `deleteIndex`, `reindexProducts`, `activateIndex` each write one `SEARCH_INDEX` entry with the action `CREATE`, `DELETE`, `REINDEX`, `ACTIVATE`; an audit failure (service throws) does not change the response.
- [x] 1.5 `AdminMutationAuditCoverageTest` (pattern of `ResourceAnnotationCoverageTest`, reads `target/classes` and `src/test/resources/audit-coverage.properties`): fails for an unlisted mutation method, for a stale entry and for `EXEMPT` without reason. Write the properties file for the current methods (list them from the scan; initial exemptions `ExportResource#exportBelegplanPdf`, `ImportResource#convertPdfToJson`).
- [x] 1.6 `AuditEventResourceRoleTest` (pattern of `StoreLayoutAdminResourceRoleTest`): the three roles reach the list and the detail, anonymous gets 401, an unknown role gets 403, the service is not called when the role check fails.
- [ ] 1.7 `(Lokal: PostgreSQL)` `AuditLogGuardPostgresIT` (pattern of `UnderlayPostgresIT`, runs in `mvn verify` via `@RequiresPostgres` against an isolated schema): update rejected; delete rejected; delete with `SET LOCAL indooro.audit_purge = 'on'` succeeds; backfill rows from the spec scenario "Existing rows get their scope" (insert rows, run the backfill statements of the migration through a helper or run Flyway to the previous version first); keyset query returns stable pages.
- [x] 1.8 Adapt `UnderlayPostgresIT.clearStore` (and any other test that deletes audit rows, find with `grep -rn "audit_logs" backend/indooro_server/src/test`) to `SET LOCAL indooro.audit_purge = 'on'` in the same transaction.

## 2. Migration and persistence

- [x] 2.1 `backend/indooro_server/src/main/resources/db/migration/V<next>__audit_log_scope_and_append_only.sql`: add `store_id`, `region_id`; backfill per design D1 (before the trigger); partial indexes `idx_audit_logs_store`, `idx_audit_logs_region`; function `audit_logs_guard` and trigger `trg_audit_logs_guard` per design D3; comment explaining `indooro.audit_purge`.
- [x] 2.2 `AuditLogEntity`: `storeId`, `regionId` (`@Column(name = "store_id")`, `@Column(name = "region_id")`).
- [x] 2.3 `AuditLogRepository`: `listForStore(UUID storeId, int limit)` (newest first, `created_at desc, id desc`), `listPage(Filter filter, Cursor cursor, int fetch)` with the filters of design D4 (HQL, null-safe parameters, `lower(actorLabel) like :actor` with escaped prefix), `findScoped(UUID id)`.

## 3. Backend implementation

- [x] 3.1 New `admin/service/AuditScope.java` (record, `NONE`, `of(StoreEntity)`, `ofRegion(UUID)`); `AuditLogService` overloads and `persist` copy the ids; old signatures delegate with `NONE`.
- [x] 3.2 Pass the scope at every call site named in design D2 (`StoreAdminService`, `RegionAdminService`, `StoreLayoutAdminService`, `LayoutUnderlayService`, `BeaconAdminService`, `AdminProductResource`, `ProductResource` only where the store is resolved; `AccessAssignmentService`, `CategoryResource`, `RecipeService`, `LayoutService` stay without scope). Make 1.3 green.
- [x] 3.3 `AuditEntityIds.searchIndex()` and the four `SEARCH_INDEX` audit calls in `AdminResource` (try/catch around the audit call, `LOG.error`); make 1.4 green.
- [x] 3.4 New `admin/dto/AuditEventDtos.java` (`AuditEvent`, `AuditEventPage`, `AuditEventDetail`), `admin/service/AuditEventService.java` (scope, validation, cursor, snapshot cap constant `MAX_SNAPSHOT_BYTES = 64 * 1024`), `resource/admin/AuditEventResource.java` (`@Path("/api/admin/audit-events")`, `@RolesAllowed({"admin","region-manager","store-manager"})`, operationIds `listAuditEvents`, `getAuditEvent`, tag `admin-logs`); make 1.2 and 1.6 green.
- [x] 3.5 `StoreAdminService.getStoreAudit` uses `listForStore(storeId, 200)`; keep `requireStoreAccess` first; update `StoreAdminServiceTest`.
- [x] 3.6 `cd backend/indooro_server && ./mvnw -B test` is green. (Independent run 2026-12-06 with PostgreSQL 16 and OpenSearch 2.9.0 up: `mvn -B verify` 1145 tests, 0 failures, 2 errors `Port(s) already bound: 8081` from a parallel session; both classes rerun green, 9/9.)

## 4. Contract

- [x] 4.1 `openspec/specs/shared-api/openapi.yaml`: paths `/api/admin/audit-events` and `/api/admin/audit-events/{id}` with `x-indooro-access` for the three roles, `x-indooro-consumers: [admin-ui]`, responses 200/400/401/403/404, schemas `AuditEvent`, `AuditEventPage`, `AuditEventDetail`; description of `/api/stores/{storeId}/audit` updated (all entries of the store, newest 200).
- [x] 4.2 Repository root: `npm ci --no-audit --no-fund`, `npm run contract:types`, `npm run contract:lint`, `npm run contract:types:check`, `npm run contract:mobile:check`, `npm run contract:test`; `npm run contract:parity` after a backend build (as in CI).

## 5. Admin UI tests first

- [x] 5.1 `admin-ui/src/auditLog.test.ts` (flat file, glob `src/*.test.ts`): query string building (empty filters omitted, ISO instants, `limit`), cursor appended for the next page, German labels for known entity types and actions with a fallback to the raw value, truncation notice text, date range validation (`from` not before `to`).
- [x] 5.2 `admin-ui/src/routes.test.ts`: `audit` route visible for all three roles; `candidateAccess("/admin/next/audit/", role)` is `allowed` for all three, `missing` for an unknown role; nav label and path.
- [x] 5.3 Playwright `admin-ui/tests/browser/audit-log.spec.ts` (mocked API as in `search-index.spec.ts`): list renders; filter by entity type sends the query; "Mehr laden" appends; detail shows escaped before/after and the truncation notice; 500 shows the error and retry; empty state; store manager has no store selector for other stores.

## 6. Admin UI implementation

- [x] 6.1 `admin-ui/src/auditLog.ts` (pure helpers of 5.1) and `AuditLogPage.tsx` (filters, table with `DataTable`, `LoadingState`/`EmptyState`/error pattern of `DiagnosticsPage.tsx`, detail panel with `<pre>` text, never `dangerouslySetInnerHTML`).
- [x] 6.2 `routes.ts` (entry "Änderungsprotokoll", path `/admin/audit/`, three roles; `candidateAccess`), `main.tsx` (branch `pathname.includes("/audit")` rendering `AuditLogPage`; check that no earlier branch matches `/admin/next/audit/`), `scripts/candidate-paths.mjs` (`"audit"` in `nestedEntries`), `StoreDetailPage.tsx` link "Alle Änderungen" to `/admin/next/audit/?storeId=<id>`.
- [ ] 6.3 `(Lokal: Playwright-Browser)` `cd admin-ui && npm run typecheck && npm run lint && npm test && npm run build`; `npm run test:browser` for the new spec (Playwright browsers needed; if not installed, tag the run `(Lokal: Playwright-Browser)` and leave it unticked).

## 7. Final verification

- [x] 7.1 `cd backend/indooro_server && ./mvnw -B test` and the contract commands of 4.2 are green (backend as in 3.6; `contract:breaking:static`, `contract:types:check`, `contract:test` 55/55 green); `git diff --stat` stays within the files named in the proposal.
- [ ] 6.4 `(Mensch: Baselines prüfen)` Visual screenshots of store detail (390x844, 768x1024, 1440x900) differ because EP-48 adds the "Alle Änderungen" link to the audit section heading and the page now wraps at narrow widths; check and regenerate in a PR that shows them (D-10, not done in the cloud).
- [ ] 7.2 `(Lokal: PostgreSQL)` Run `AuditLogGuardPostgresIT` and `UnderlayPostgresIT` against an isolated database with Flyway enabled; record the result in the PR (nobody on Linux without a database may tick this task).
- [ ] 7.3 `(Mensch: Team)` Decide the open questions in `design.md` (retention, fail-fast for unscoped store entities, export, actor visibility); no task above depends on the answers.
- [x] 7.4 Set the status in `docs/engineering/backlog.yaml` for EP-48 and run `npx -y @fission-ai/openspec@1.3.1 validate add-admin-audit-log --strict`. — erledigt durch Merge (Abschluss 2026-12-07)
