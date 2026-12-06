## 0. Preconditions

- [ ] 0.1 Record the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='AdminAccessServiceStoreScopeTest,AccessAssignmentResourceTest,StoreLayoutAdminResourceRoleTest,AdminProductStoreScopeTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm test` pass; note the results in the PR description.
- [ ] 0.2 Confirm `add-admin-access-assignments` is in the code base: `AccessAssignmentService.java`, `AccessAssignmentResource.java` and `admin-ui/src/AccessAssignmentsPage.tsx` exist. If not, stop; this change extends them.
- [ ] 0.3 Re-verify the method list of design decision 3 against the code (`grep -n "requireStoreAccess\|requireStoreMutationAccess\|requireAdmin" backend/indooro_server/src/main/java/at/htl/admin/service/*.java backend/indooro_server/src/main/java/at/htl/resource/admin/AdminProductResource.java`); adapt names in design and tasks, not behaviour.
- [ ] 0.4 Check the constraint names in the live schema source: `grep -rn "ck_user_access" backend/indooro_server/src/main/resources/db/migration/` shows only V4; choose the next free Flyway number with `ls backend/indooro_server/src/main/resources/db/migration | sort -V | tail -3` at merge time.
- [ ] 0.5 Create branch `eng/add-store-staff-roles` from `eng/integration`.

## 1. Tests first (expected to fail until section 2)

- [ ] 1.1 Extend `backend/indooro_server/src/test/java/at/htl/admin/service/AdminAccessServiceStoreScopeTest.java`: for `STORE_EDITOR` and `STORE_VIEWER` the store scope cases of `STORE_MANAGER` hold (own store allowed, other store in the same region and other region denied, `effectiveStoreFilter` returns the store, `canSeeBeaconStore`); `requireWrite` throws for the viewer only; `requireStoreManagement` throws for editor and viewer, passes for manager, region manager in region and admin.
- [ ] 1.2 New `backend/indooro_server/src/test/java/at/htl/admin/service/AdminRoleTest.java`: `fromValue` for all five values, unknown value throws `ForbiddenException`, `isStoreScoped`, `canWrite`, `canManageStore` truth table of design decision 2.
- [ ] 1.3 Extend `backend/indooro_server/src/test/java/at/htl/resource/admin/AccessAssignmentResourceTest.java`: create `store-viewer` and `store-editor` with a store (201, role and store in response, `USER_ACCESS` audit), without store (400), with region (400), role `store-owner` (400, message names five roles), archived store (400).
- [ ] 1.4 New `backend/indooro_server/src/test/java/at/htl/resource/admin/StoreStaffRoleMatrixTest.java` (plain JUnit, reflection, no Quarkus): scan every class of package `at.htl.resource.admin` that has JAX-RS paths and whose effective roles contain `store-manager`, and compute the effective role list of each JAX-RS method (method-level `@RolesAllowed` else class-level); assert every `POST/PUT/PATCH/DELETE` excludes `store-viewer`; `updateStore`, `archiveStore`, `archiveBeacon` also exclude `store-editor`; every `GET` of `StoreAdminResource`, `StoreLayoutAdminResource`, `StoreLayoutUnderlayResource`, `BeaconAdminResource`, `AdminProductResource`, `StoreReadinessResource`, `RegionAdminResource` and `AdminCurrentUserResource` (except `identity`, which is `@Authenticated`) includes both new roles; `createStore`, `releaseStore`, `withdrawStore`, `createBeacon`, `bulkCreate` exclude both.
- [ ] 1.5 New `backend/indooro_server/src/test/java/at/htl/resource/admin/StoreStaffRoleResourceTest.java` in the style of `StoreLayoutAdminResourceRoleTest` (`@TestSecurity(roles=...)`, mocked services): viewer GET layout 200, viewer POST layout versions 403 and `StoreLayoutAdminService.saveLayoutVersion` never called, viewer `POST /api/beacons` 403, viewer `POST /api/admin/products` 403, editor POST layout versions allowed, editor `PUT /api/stores/{id}` 403, editor `PATCH .../archive` 403, editor `PATCH /api/beacons/{id}/archive` 403, editor `POST /api/beacons` 403 (admin only, unchanged).
- [ ] 1.6 Service-level tests with a stubbed current user: `StoreLayoutAdminService.saveLayoutVersion`, `BeaconAdminService.updateBeacon` and `StoreAdminService.updateStore` throw `ForbiddenException` for viewer (and for editor on `updateStore`) before any repository write (`verify(repository, never()).persist(...)`).
- [ ] 1.7 Migration test `backend/indooro_server/src/test/java/at/htl/admin/StoreStaffRoleMigrationIT.java` in the style of `resource/admin/UnderlayPostgresIT.java` (real PostgreSQL, Flyway migrate): inserting `store-viewer` and `store-editor` with a store works; with `store_id` NULL or with a region fails; the old roles still insert as before. `(Lokal: Docker)` if the CI job has no Docker; otherwise it runs with the existing IT job.
- [ ] 1.8 admin-ui tests next to `admin-ui/src/RegionsPage.test.ts` style: `routes.test.ts` (visibleRoutes and `candidateAccess` for the two roles, `candidateNavigationPath` adds `storeId`), `accessAssignments.test.ts` (validation requires a store for both roles, `toRequest` sends only `storeId`, `roleLabel`), `productStore.test.ts` (`accessibleStores` for both roles). Find the real test file names with `ls admin-ui/src/*.test.ts`.

## 2. Backend

- [ ] 2.1 `admin/service/AdminRole.java`: add `STORE_EDITOR("store-editor")`, `STORE_VIEWER("store-viewer")`, `isStoreScoped()`, `canWrite()`, `canManageStore()`.
- [ ] 2.2 `admin/service/AdminAccessService.java`: replace the five `== STORE_MANAGER` checks (`effectiveStoreFilter`, `requireStoreAccess`, `requireStoreCreateAccess`, `canSeeBeaconStore`, `scopedRegionId`) by `isStoreScoped()`; keep `requireStoreMutationAccess` behaviour for the store roles but call `requireStoreManagement` from the callers; add `requireWrite()` and `requireStoreManagement(UUID)` with the German messages of design decision 3.
- [ ] 2.3 `admin/service/BeaconAdminService.java`: `listBeacons` uses `isStoreScoped()`; `requireWrite()` first in `updateBeacon`, `assignBeacon`, `releaseBeacon` (`createBeacon` and `bulkCreate` keep `requireAdmin`); `requireStoreManagement` (after resolving the beacon's store) in `archiveBeacon`.
- [ ] 2.4 `admin/service/StoreLayoutAdminService.java` (`saveLayoutVersion`, `activateLayoutVersion`) and `admin/service/LayoutUnderlayService.java` (`save`, `delete`): `requireWrite()` before the store access check's result is used. `admin/service/StoreAdminService.java` (`updateStore`, `archiveStore`): `requireStoreManagement(storeId)`.
- [ ] 2.5 `resource/admin/AdminProductResource.java`: call `adminAccessService.requireWrite()` at the start of `upsertProduct`, `deleteProduct`, `bulkImport`.
- [ ] 2.6 Resources: class-level `@RolesAllowed` gets `store-editor` and `store-viewer` on `StoreAdminResource`, `StoreLayoutAdminResource`, `StoreLayoutUnderlayResource`, `BeaconAdminResource`, `AdminProductResource`, `StoreReadinessResource`, `RegionAdminResource`, `AdminCurrentUserResource`. Method-level `@RolesAllowed` on every mutating method per the matrix of design decision 2: viewer excluded everywhere; `updateStore`, `archiveStore`, `archiveBeacon` also exclude editor; `createStore` (`admin`, `region-manager`), `releaseStore`, `withdrawStore`, `createBeacon`, `bulkCreate` (`admin`) exclude all store roles. Use string literals as the existing resources do.
- [ ] 2.7 `admin/service/AccessAssignmentService.java`: `applyScope` branch for `STORE_EDITOR` and `STORE_VIEWER` (store required, region forbidden, active store); error text of `parseRole` names five roles. `AccessAssignmentDtos` role description lists five roles.
- [ ] 2.8 New Flyway file `V<next>__store_staff_roles.sql` with the SQL of design decision 5.
- [ ] 2.9 Run `cd backend/indooro_server && ./mvnw -B test` until sections 1.1 to 1.6 are green.

## 3. Contract

- [ ] 3.1 Regenerate the OpenAPI export and generated types: from the repo root `npm run contract:export`, then `npm run contract:types`, then `npm run contract:check`. Review the diff: only the three role enums and descriptions change (in `admin-ui/src/api/generated/schema.d.ts` and the two `META-INF/resources/{admin,customer}/types/api.d.ts` copies). Do this while no other contract change is in progress.
- [ ] 3.2 Update the role text in `api/openapi/indooro-mobile.yaml` header only if `npm run contract:mobile:check` reports a diff.

## 4. Keycloak and docs

- [ ] 4.1 Add realm roles `store-editor` and `store-viewer` (name only, like the existing entries) to `keycloak/realm/indooro-realm.json` and `k8s/keycloak-realm-prod.json`. No users, no credentials. Validate JSON: `node -e "JSON.parse(require('fs').readFileSync('keycloak/realm/indooro-realm.json','utf8'))"` and the same for the prod file.
- [ ] 4.2 `docs/RUNBOOK.md` (there is no `ADMIN_LOGIN.md`): table of five roles with the capability matrix; deploy order (migration, Keycloak roles, assignments); the token role and assignment role must match.
- [ ] 4.3 `api-tests/httpyac/04-role-route-matrix.http`: add two read-only checks for the new roles only if the file's environment already has tokens for them; otherwise add a note and leave the file unchanged. `npm run contract:test` stays green.

## 5. Admin UI

- [ ] 5.1 `admin-ui/src/routes.ts`: `StaffRole` with five values, `isStoreScoped(role)`, `canWrite(role)`, `canManageStore(role)`, route lists and `candidateNavigationPath`/`candidateAccess` use the helper instead of `=== "store-manager"`.
- [ ] 5.2 `admin-ui/src/accessAssignments.ts` and `AccessAssignmentsPage.tsx`: role options, labels, validation and request mapping for the store roles; `main.tsx` `ROLE_TEXT`; `productStore.ts` `accessibleStores`; `Dashboard.tsx`, `StoresPage.tsx`, `StoreDetailPage.tsx` replace `=== "store-manager"` by `isStoreScoped` and hide write controls with `canWrite` and `canManageStore`.
- [ ] 5.3 `cd admin-ui && npm test && npm run build` (use the real script names from `admin-ui/package.json`). Do not edit `admin-ui/src/editor/**`.

## 6. Final verification

- [ ] 6.1 `cd backend/indooro_server && ./mvnw -B verify` (Docker-dependent ITs per task 1.7 excepted) and `cd admin-ui && npm test && npm run build` pass.
- [ ] 6.2 Root: `npm run contract:check` and `npm run contract:test` pass.
- [ ] 6.3 `npx -y @fission-ai/openspec@1.3.1 validate add-store-staff-roles --strict` passes.
- [ ] 6.4 Demo proof in the PR: with `@TestSecurity` tests or a local backend, a viewer reads a layout (200) and gets 403 on save; an editor saves a layout and gets 403 on `PUT /api/stores/{id}`; a manager is unchanged.
- [ ] 6.5 `(Mensch: Keycloak-Konsole)` Apply the two realm roles to the production realm and create real users; not done by the routine.
