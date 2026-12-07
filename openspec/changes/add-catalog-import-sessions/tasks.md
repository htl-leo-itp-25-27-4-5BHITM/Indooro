## 0. Preconditions

- [x] 0.1 Check the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='AdminProductBulkTest,AdminProductStoreScopeTest,StoreProductSourceTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm test` pass; `ls backend/indooro_server/src/main/resources/db/migration | sort -V | tail -3` (take the next free number; `V20__store_released.sql` is the latest at writing).
- [x] 0.2 Check that `add-store-scoped-catalog` and `prepare-pilot-store-operations` are archived or their conventions are on `main` (`git log --oneline origin/main -- admin-ui/src/catalogSheet.ts`); rebase on changes by EP-14/EP-16 to `openapi.yaml` and the migration folder.
- [x] 0.3 Create branch `eng/add-catalog-import-sessions` from `main`; commit small, push often.
- [ ] 0.4 (Mensch: Team-Entscheid) Ask the team: default of `indooro.catalog.layout-code-validation` (`enforce` proposed) and whether real retailer article numbers fit an integer id; record answers in `design.md` Open Questions. Neither blocks the implementation.

## 1. Tests and fixtures first

- [x] 1.1 Create `backend/indooro_server/src/test/resources/catalog-import/` with `layout-small.json` (4 shelves `520/1`, `520/2`, `310/1`, `110/1`, labels, entrance), `catalog-store.json` (205-product-style list of 10 products), and rows files `rows-unchanged.json`, `rows-updated.json` (2 NEW, 3 CHANGED, 5 absent), `rows-invalid.json` (one case per reason code of the spec).
- [x] 1.2 Write failing unit tests `CatalogImportPlannerTest` for diff classification, identity rule (id, adopted by name+layoutCode, ambiguous, new id assignment), reason codes, MISSING rule, determinism (row order permutations give the same summary).
- [x] 1.3 Write failing tests `CatalogImportApplyTest` and `CatalogImportRollbackTest` against an in-memory session store and a fake catalogue port: confirmations, stale detection, partial failure and resume, idempotent replay, full-document conditional rollback with skipped rows, ordinary writers during apply/resume/rollback, and verification of writes that committed before timing out, newest-session rule.

## 2. Domain logic

- [x] 2.1 Create package `at.htl.admin.catalogimport` with `CatalogImportPlanner` (pure), `LayoutCodeChecker` (uses `ShelfMatching`, layout JSON; shared with the bulk path), `CatalogHash` (sorted `id|name|priceCents|layoutCode` SHA-256), and ports `CatalogReadPort` (full own products, throws `CatalogTooLargeException` when truncated or above 10 000), `CatalogWritePort` (batched upsert and delete), `ImportSessionStore`.
- [x] 2.2 Implement the planner exactly per design decisions 3 to 5; make 1.2 green.
- [x] 2.3 Implement `CatalogImportService` (create, apply with confirmations and a store writer lock shared by upsert, delete and bulk writers, resume, rollback, discard, retention) per decisions 6 and 7; make 1.3 green. Worker runs on a managed executor with a heartbeat that updates `updated_at` after every batch.
- [x] 2.4 Implement the OpenSearch adapters: extend `StoreProductSource` (or add `StoreCatalogReader`) to return full own documents; add `OpenSearchService.deleteProducts(String storeCode, List<Integer> ids)` as one bulk request with `refresh=wait_for` and per-id results; apply writes go through `ProductBulkService.write`.

## 3. Persistence and resource

- [x] 3.1 Flyway `V<next>__catalog_import_sessions.sql` with the three tables, indexes, unique `(store_id, idempotency_key)` and the partial unique index for APPLYING; Panache entities and repositories (`ImportSessionEntity`, `ImportRowEntity`, `ImportSnapshotEntity`) implementing `ImportSessionStore`.
- [x] 3.2 `resource/admin/CatalogImportSessionResource.java` with the endpoints of design decision 9, roles `admin`, `region-manager`, `store-manager` plus `adminAccessService.requireStoreAccess`, `@Operation` ids, request size limit 8 MiB, error messages `CODE: text`; resource tests `CatalogImportSessionResourceTest` for 201/200 replay/409/422/403/401/400 and the 202 apply path.
- [x] 3.3 Audit entries (`PRODUCT_CATALOG`) for create, apply, rollback, discard via `auditLogService.logByAdmin`; test that an audit failure does not change the response (pattern of `auditBulkImport`).
- [x] 3.4 Retention: `DataRetentionService.purgeCatalogImports(Instant now, int days)` and the call in `DataRetentionJob`; config key with default 30; test.
- [x] 3.5 Update `openspec/specs/shared-api/openapi.yaml` with the new schemas and endpoints; run `npm run contract:types`, `npm run contract:check` at the repo root.

## 4. Bulk endpoint validation

- [x] 4.1 `ProductBulkService`: inject the layout lookup and `LayoutCodeChecker`; invalid rows become `failed` rows with the shared reason text; config `indooro.catalog.layout-code-validation` (`enforce` default, `off`) in `application.properties`; message "Layout-Code nicht geprüft: kein aktives Layout" when skipped.
- [x] 4.2 Extend `AdminProductBulkTest` (the 33 existing tests must stay green; update only tests that post unknown shelves) with the two scenarios of the spec and the `off` switch; legacy `POST /api/products/bulk` test unchanged.
- [x] 4.3 Update `StoreOnboardingFullRunIT` expectations if the two documented CSV errors are now also reported by the server (same count of stored products afterwards).

## 5. Admin UI

- [x] 5.1 `admin-ui/src/catalogImportSession.ts`: typed client for the endpoints, polling helper (1 s, stop on terminal status, abort on unmount), pure helpers for tab counts and reason texts; unit tests `catalogImportSession.test.ts` (flat in `src/`, matched by the `npm test` glob).
- [x] 5.2 `CatalogImportSessionPanel.tsx`: tabs Neu, Geändert, Unverändert, Fehlt im Import, Abgelehnt with counts and paged tables, before/after for CHANGED, option "Fehlende Produkte entfernen" with the count to confirm, "Abgelehnte überspringen", progress, result, "Rückgängig machen" for the newest applied session; German texts; keyboard and axe clean.
- [x] 5.3 `ProductCsvImport.tsx` / `CatalogImport.tsx`: after local review add the step "Mit Markt abgleichen" that creates the session; remove automatic id assignment in the UI (send `id` only when present); delete `catalogImportRunner.ts` and its test unless `scripts/live-catalog-bulk.mjs` still imports it.
- [x] 5.4 Check the ops scripts against the new bulk validation: `python3 -I -m unittest discover scripts/ops` and `scripts/pilot-data`; update `scripts/ops/load_store_catalog.py` docs if it must run after the layout exists.
- [x] 5.5 Playwright `tests/browser/catalog-import-session.spec.ts` with mocked API: preview with all five classes, wrong confirmation blocked, stale error text, apply progress, rollback, accessibility; adapt `products.spec.ts`.
- [x] 5.6 `npm run lint`, `npm run typecheck`, `npm run build`, `npm run test:browser`.

## 6. Integration tests with services

- [x] 6.1 Add a Postgres service container (image `postgres:16`) to the `backend` job of `.github/workflows/ci.yaml` and the environment variables the test needs; keep OpenSearch service as is.
- [x] 6.2 `CatalogImportSessionPostgresTest`: run Flyway on the database, insert and read sessions, rows and snapshots, check the unique key and the APPLYING partial index (skips locally when the database is unreachable, fails when `CI=true`, like `StoreIsolationOpenSearchIntegrationTest`).
- [x] 6.3 `CatalogImportSessionOpenSearchTest` against real OpenSearch: 205-product import twice (second run 0 writes), price change then rollback restores identical hash, removal of missing products and their restore, resume after a forced failure.
- [ ] 6.4 (Lokal: Docker) Extend `scripts/ops/full_run/run_full_local.sh` payload with a re-import step and run it once; note the result in the PR.

## 7. Documentation

- [x] 7.1 Add `docs/pilot-readiness/operations/CATALOG_REIMPORT.md` (German): when to re-import, how to read the five tabs, the identity rule in plain words, removal and rollback, limits, what to do when the session is stale.
- [x] 7.2 Update `MARKT_EINRICHTEN.md` step "Sortiment importieren", `STORE_DATA_ENTRY.md` and `scripts/pilot-data/README.md` (the duplicate-on-reimport caveat is resolved for the UI path, still true for direct bulk posts without ids).
- [ ] 7.3 (Mensch: offen beim Abschluss) Fix the stale note in `openspec/changes/add-store-scoped-catalog/tasks.md` task 4.3 only if that change is still active and the owner agrees; otherwise leave it and mention it in the PR (not part of this change).

## 8. Verification and hand-over

- [x] 8.1 Run `cd backend/indooro_server && ./mvnw -B verify` (OpenSearch and Postgres reachable as in CI).
- [x] 8.2 Run `cd admin-ui && npm test && npm run test:browser`, then at the repo root `npm run contract:check`.
- [x] 8.3 Run `npx -y @fission-ai/openspec@1.3.1 validate add-catalog-import-sessions --strict` and `validate --all --strict`.
- [ ] 8.4 (Mensch) First import of a real retailer file through the session path when the data exists; record rejected-row reasons and the time needed in the PR.
- [x] 8.5 Tick completed checkboxes; write the status note in the PR description (migration number used, config default chosen, open decisions) and push on branch `eng/add-catalog-import-sessions`.
