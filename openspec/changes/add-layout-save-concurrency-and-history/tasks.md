## 0. Preconditions

- [x] 0.1 `ls openspec/changes/add-staged-store-readiness openspec/changes/add-floorplan-vector-import`: check whether EP-16 or EP-13 are merged. If `LayoutSaveRequest` or `LayoutVersionSummary` already changed, merge your edits into the current definitions (shared files: `LayoutDtos.java`, `StoreLayoutAdminService.java`, `openapi.yaml`, `EditorRoute.tsx`).
- [x] 0.2 Baseline: `cd backend/indooro_server && ./mvnw -B test -Dtest='StoreLayoutDraftLifecycleTest,StoreLayoutAdminResourceRoleTest,StoreLayoutAdminServiceScopeTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm run typecheck && npm test` pass; note results in the PR.
- [x] 0.3 Branch `eng/add-layout-save-concurrency-and-history` from `eng/integration`; set the backlog status `in-progress`, open a draft PR.

## 1. Tests first (backend)

- [x] 1.1 `StoreLayoutDraftLifecycleTest` (same mock setup): restore of an ARCHIVED version creates DRAFT `versionNo` max+1 with copied layout, name and note `Wiederhergestellt aus Version N`; ACTIVE stays unchanged; restore with note (`: <note>`); restore of ACTIVE and DRAFT sources; unknown id and other store give `NotFoundException`; invalid stored document gives `BadRequestException` and `persist` is never called; note of 1501 characters rejected with `BadRequestException` (explicit service check, since service tests bypass bean validation); `auditLogService.log` called with `"LAYOUT"`, new id, `"RESTORE"`.
- [x] 1.2 `StoreLayoutDraftLifecycleTest`: `listLayoutVersions` returns `changeNote`, `createdByLabel`, `createdByRole`, `elementCount` (0 when `elements` missing, null note stays null).
- [x] 1.3 `StoreLayoutAdminServiceScopeTest`: `restoreLayoutVersion` calls `requireStoreAccess` first and does not touch the repository when it throws `ForbiddenException`.
- [x] 1.4 `StoreLayoutAdminResourceRoleTest`: add the restore call to `STORE_CALLS` (path `BASE + "/versions/" + LAYOUT + "/restore"`, body `{}`); the existing matrix asserts 403 per role and that the service is not called.

## 2. Backend implementation

- [x] 2.1 `admin/dto/LayoutDtos.java`: extend `LayoutVersionSummary` with `changeNote`, `createdByLabel`, `createdByRole`, `elementCount` and add a 6-argument secondary constructor; add `record LayoutRestoreRequest(@Size(max = 1500) String changeNote)`.
- [x] 2.2 `admin/service/StoreLayoutAdminService.java`: fill the new fields in `toVersionSummary`; add `@Transactional restoreLayoutVersion(UUID storeId, UUID layoutId, LayoutDtos.LayoutRestoreRequest request)` per design decision 2; make 1.1 to 1.3 green.
- [x] 2.3 `resource/admin/StoreLayoutAdminResource.java`: `@POST @Path("/versions/{layoutId}/restore")`, `@Operation(operationId = "restoreStoreLayoutVersion")`, optional `@Valid` body, answer `Response.created(uriInfo.getAbsolutePath().resolve("../" + response.layoutId())).entity(response).build()` (not `AdminApiSupport.created`, which would append the id to the restore path; Location = `.../versions/{newId}`, assert it in the resource test); make 1.4 green.
- [x] 2.4 `cd backend/indooro_server && ./mvnw -B test` is green (orchestrator run 2026-12-06: 1044 tests, 0 failures; 1 error ApiVersionResourceTest from port 8081 clash with another job, rerun 9/9 green).

## 3. Contract

- [x] 3.1 `openspec/specs/shared-api/openapi.yaml`: add `changeNote`, `createdByLabel`, `createdByRole` (nullable strings) and `elementCount` (nullable integer) to `LayoutVersionSummary`; add path `/api/stores/{storeId}/layout/versions/{layoutId}/restore` (POST, 201 `StoreLayoutResponse` with `Location`, 400, 403, 404, `x-indooro-access: role:admin|region-manager|store-manager`, `x-indooro-consumers: [admin-ui]`) and schema `LayoutRestoreRequest`.
- [x] 3.2 At the repository root: `npm ci --no-audit --no-fund`, `npm run contract:types`, then `npm run contract:lint`, `npm run contract:types:check`, `npm run contract:mobile:check`, `npm run contract:test`; `npm run contract:parity` after a backend build (as in CI).

## 4. Admin UI tests first

- [x] 4.1 `admin-ui/src/editor/versionDiff.test.ts` (flat file, the glob is `src/editor/*.test.ts`): identical documents; added, removed, changed by id; key order irrelevant (canonical JSON); numeric and string ids; elements without id (multiset); grid size change; first-20 limit helper; empty documents.
- [x] 4.2 Playwright `admin-ui/tests/browser/editor-route.spec.ts` (extend, mocked API as in that file): list shows author, date, note and count; restore confirm accepted opens the new draft URL; confirm declined sends nothing; 404 on restore shows an alert and the list stays; compare shows the summary; axe check of the panel.

## 5. Admin UI implementation

- [x] 5.1 New `admin-ui/src/editor/versionDiff.ts` with `summarizeLayoutDiff` per design decision 4 (pure, no dependency); make 4.1 green.
- [x] 5.2 `admin-ui/src/EditorRoute.tsx`: extend `LayoutVersion` with the new optional fields; history rows with the buttons of design decision 5; restore via `api.post` to `${base}/versions/${id}/restore` and navigation to the new draft; compare via two `api.get` calls, result in a `role="status"` region; German texts; keep `versionError` and retry behaviour. Update the `candidate:version-history` entry in `admin-ui/src/editor/legacy-parity-map.json` (its note already says "Öffnen und Wiederherstellen", which today means activating an ARCHIVED version) so it names the new labels, and keep `legacy-parity-map.test.ts` green. Add styles next to the existing `.version-history` rules (grep `version-history` in `admin-ui/src`).
- [x] 5.3 Make 4.2 green.

## 6. Final verification

- [x] 6.1 `cd admin-ui && npm run typecheck && npm run lint && npm test && npm run build` and `npm run test:browser -- tests/browser/editor-route.spec.ts`.
- [x] 6.2 `cd backend/indooro_server && ./mvnw -B verify` (needs Docker for dev services). Run with Postgres 16 + OpenSearch 2.9: 1044 tests, 0 failures, 0 errors after ApiVersionResourceTest rerun; `verify -DskipTests` BUILD SUCCESS.
- [x] 6.3 `npx -y @fission-ai/openspec@1.3.1 validate add-layout-save-concurrency-and-history --strict` and `validate --all --strict`.
- [x] 6.4 Update `docs/engineering/backlog.yaml` status; PR body lists "Found, not fixed" (for example: no retention for `layout_versions`).
- [ ] 6.5 (Mensch: team answers open questions 1 to 4 of `design.md`; none blocks the implementation.)
