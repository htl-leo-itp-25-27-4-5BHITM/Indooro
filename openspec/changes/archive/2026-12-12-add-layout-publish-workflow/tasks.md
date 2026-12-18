## 0. Preconditions

- [x] 0.1 `ls ../add-layout-save-concurrency-and-history ../add-staged-store-readiness ../add-layout-reachability-validation` and check on `eng/integration` whether EP-12, EP-16 or EP-20 merged. If `activateLayoutVersion`, `LayoutDtos`, `EditorRoute.tsx` or the Flyway folder changed, merge your edits into the current definitions. If EP-48 merged, pass `AuditScope.of(store)` on the audit calls this change touches. Align the 409 error text convention (`CODE: text`) with EP-16's `LAYOUT_BASE_CONFLICT` if it is merged. _Done in the rework 2026-12-06 (merged eng/integration three times; EP-48 not merged, so no AuditScope calls)._
- [x] 0.2 `grep -rn "/activate" admin-ui/src api-tests scripts` : confirm no caller relies on re-activating the ACTIVE version to change `activatedAt` or the ETag (design, Risks). Baseline: `cd backend/indooro_server && ./mvnw -B test -Dtest='StoreLayoutDraftLifecycleTest,StoreLayoutAdminResourceRoleTest,StoreLayoutAdminServiceScopeTest,MobileLayoutEtagServiceTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm run typecheck && npm test` pass.
- [x] 0.3 Branch `eng/add-layout-publish-workflow` from `eng/integration`; set the backlog status `in-progress`, open a draft PR. Flyway number: next free at merge time (TD-7); use the current next number while developing and renumber on conflict. _Flyway V25, next free at merge (V22 is the highest merged before it)._

## 1. Tests first (backend)

- [x] 1.1 `StoreLayoutDraftLifecycleTest` (same mock setup, plus a mocked `LayoutPublicationRepository`): activating a DRAFT over an ACTIVE version persists one record `PUBLISH` with version, replaced version, note and actor; activating an ARCHIVED version persists `ROLLBACK`; activation with no previous ACTIVE row has null `previous*`; save with `activate=true` persists `PUBLISH` with the change note; save with `activate=false` persists no record; a validator failure persists no record.
- [x] 1.2 Same test class: activating the already ACTIVE version returns it, leaves `activatedAt` unchanged, persists no record and calls `auditLogService.log` zero times, even with a non-matching `expectedActiveLayoutId`.
- [x] 1.3 Same test class: `expectedActiveLayoutId` differing from the ACTIVE id throws `WebApplicationException` with status 409 and message starting `PUBLISH_BASE_CONFLICT:`, nothing persisted; equal id succeeds; store without ACTIVE row and a non-null expected id gives 409; null request and null field skip the check; note of 501 characters throws `BadRequestException`.
- [x] 1.4 `StoreLayoutAdminServiceScopeTest`: `listPublications` and the new `activateLayoutVersion` overload call `requireStoreAccess` first and touch no repository when it throws `ForbiddenException`.
- [x] 1.5 `StoreLayoutAdminResourceRoleTest`: add `GET BASE + "/publications"` and an activate call with a body `{}` and without body to `STORE_CALLS` (403 per role, service not called); one allowed-role case asserts that a body-less activate still reaches the service.
- [x] 1.6 `MobileLayoutEtagServiceTest` (or the nearest existing mobile layout test): saving a DRAFT leaves the mobile layout response and ETag unchanged; activating the ACTIVE version again leaves the ETag unchanged.
- [x] 1.7 Service test for `listPublications`: newest first, `limit` clamped (0 gives 1, 500 gives 200), empty list for a store without records, unknown store gives `NotFoundException`.

## 2. Backend implementation

- [x] 2.1 New migration `backend/indooro_server/src/main/resources/db/migration/V<next>__layout_publications.sql` per design decision 2 (table, check on `kind`, index `(store_id, published_at DESC)`, header comment).
- [x] 2.2 `admin/entity/LayoutPublicationEntity.java` (extends `AuditableEntity`, like `LayoutVersionEntity`), `admin/repository/LayoutPublicationRepository.java` (`listByStore(storeId, limit)`).
- [x] 2.3 `admin/dto/LayoutDtos.java`: `LayoutPublishRequest(@Size(max = 500) String note, UUID expectedActiveLayoutId)` and `LayoutPublicationResponse`.
- [x] 2.4 `admin/service/StoreLayoutAdminService.java`: `activateLayoutVersion(UUID, UUID, LayoutPublishRequest)` per design decision 3 (keep a 2-argument overload delegating with null so existing callers and tests compile); record insertion in `saveLayoutVersion`; new `listPublications(UUID storeId, Integer limit)`. Keep the EP-12 `reachability` field on the activate response when present. Make 1.1 to 1.4 and 1.7 green.
- [x] 2.5 `resource/admin/StoreLayoutAdminResource.java`: optional `@Valid LayoutDtos.LayoutPublishRequest` body on `activateLayoutVersion` (not `@NotNull`), `@GET @Path("/publications")` with `@Operation(operationId = "listStoreLayoutPublications")` and `@QueryParam("limit")`. Make 1.5 and 1.6 green.
- [x] 2.6 `cd backend/indooro_server && ./mvnw -B test` is green.

## 3. Contract

- [x] 3.1 `openspec/specs/shared-api/openapi.yaml`: optional `requestBody` (`required: false`) on `activateStoreLayoutVersion` with schema `LayoutPublishRequest`, response `"409": { $ref: "#/components/responses/Conflict" }` and `"400"`; path `/api/stores/{storeId}/layout/publications` (GET, `x-indooro-access: role:admin|region-manager|store-manager`, `x-indooro-consumers: [admin-ui]`, query `limit` integer 1..200 default 50); schemas `LayoutPublishRequest`, `LayoutPublicationResponse`.
- [x] 3.2 At the repository root: `npm ci --no-audit --no-fund`, `npm run contract:types`, then `npm run contract:lint`, `npm run contract:types:check`, `npm run contract:mobile:check`, `npm run contract:test`; `npm run contract:parity` after a backend build (as in CI).

## 4. Admin UI tests first

- [x] 4.1 `admin-ui/src/editor/publications.test.ts` (flat file, glob `src/editor/*.test.ts`): kind labels, `describePublication` with and without replaced version, with and without note, empty actor label.
- [x] 4.2 Playwright `admin-ui/tests/browser/editor-route.spec.ts` (extend, mocked API as in that file): publish sends `{ note, expectedActiveLayoutId }` and not an empty body; no ACTIVE version loaded omits the id; 409 `PUBLISH_BASE_CONFLICT` shows the reload hint and keeps the editor content; the panel lists records newest first with labels; empty and error states (retry); reactivating an ARCHIVED version sends the same body; axe check of the panel and the labelled note input.

## 5. Admin UI implementation

- [x] 5.1 New `admin-ui/src/editor/publications.ts` (pure helpers, German texts); make 4.1 green.
- [x] 5.2 `admin-ui/src/EditorRoute.tsx`: labelled note input, publish closure with body, publication panel with loading and retry, reload after success, 409 mapping (thrown `Error` with the German hint). Do not edit `LayoutEditor.tsx`. Update the `candidate:version-history` or add a `candidate:publication-history` entry in `admin-ui/src/editor/legacy-parity-map.json` and keep `legacy-parity-map.test.ts` green. Styles next to `.version-history` in `admin-ui/src/style.css`.
- [x] 5.3 Make 4.2 green.

## 6. Docs

- [x] 6.1 `docs/MARKT_EINRICHTEN.md` or `docs/RELEASE_RUNBOOK.md` (whichever names layout activation today; `grep -n "aktivier\|veröffentlich" -i`): one paragraph on the publication history, the note, and the reload hint. Layout publish is not the store release (`add-store-release-gate`): say so in one sentence.

## 7. Final verification

- [x] 7.1 `cd admin-ui && npm run typecheck && npm run lint && npm test && npm run build` and `npm run test:browser -- tests/browser/editor-route.spec.ts`.
- [x] 7.2 `cd backend/indooro_server && ./mvnw -B verify` (needs Docker for dev services; runs the Flyway migration).
- [x] 7.3 `npx -y @fission-ai/openspec@1.3.1 validate add-layout-publish-workflow --strict` and `validate --all --strict`.
- [x] 7.4 Update `docs/engineering/backlog.yaml` status; PR body lists "Found, not fixed" (for example: any role may publish to customers, no retention for versions or publications). _Done in the merge bookkeeping commit (PR #381)._
- [ ] 7.5 (Mensch: team answers open questions 1 to 3 of `design.md`; none blocks the implementation.)
