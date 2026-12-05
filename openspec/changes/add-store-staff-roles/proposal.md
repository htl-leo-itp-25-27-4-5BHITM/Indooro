## Why

The admin auth model already has per-store access: `store-manager` is bound to exactly one store in `user_access_assignments` (Flyway V4), several people can each hold their own `store-manager` row for the same store, and `add-admin-access-assignments` lets an admin create and deactivate those rows in the UI. Roles per store are therefore **not** missing. What is missing is a difference between people of the same store:

- Every store-scoped person is a `store-manager` with the same rights. Verified in `AdminAccessService` (`STORE_MANAGER` is the only store role) and in the class-level `@RolesAllowed({"admin","region-manager","store-manager"})` on `StoreAdminResource`, `StoreLayoutAdminResource`, `StoreLayoutUnderlayResource`, `BeaconAdminResource`, `AdminProductResource`, `StoreReadinessResource`.
- A person who should only look (a district employee, a trainee, an external installer reading the readiness report) cannot be given a read-only account: the only store role may save and activate layouts, update, assign, release and archive beacons of the store, upsert and delete products, update and archive the store.
- A person who maintains layout, beacons and catalogue day to day cannot be kept away from the store master data (`PUT /api/stores/{id}`, `PATCH /api/stores/{id}/archive`, beacon archive).

So the queue idea "owner, editor, viewer" is narrowed to the gap: two new store-scoped roles below the existing one. The existing `store-manager` stays the "owner" of a store; no rename, no migration of existing rows.

## What Changes

- New roles `store-editor` and `store-viewer` (`AdminRole.STORE_EDITOR`, `AdminRole.STORE_VIEWER`), both bound to exactly one store like `store-manager`.
  - `store-viewer`: every `GET` of the store-scoped admin API for the assigned store; no mutation.
  - `store-editor`: viewer plus layout save and activation, underlay put and delete, beacon update, assign and release (beacons of the assigned store), product upsert, delete and bulk import, all inside the assigned store. Not: update or archive the store, archive a beacon. Beacon create and bulk create stay `admin` only, as today (`BeaconAdminService.createBeacon` and `bulkCreate` call `requireAdmin`); they get method-level `@RolesAllowed("admin")`, which does not change any current outcome.
  - `store-manager`: unchanged (all of the above plus store update, store archive, beacon archive).
  - `region-manager` and `admin`: unchanged.
- Capability methods on `AdminRole` and `AdminAccessService`: `isStoreScoped()`, `canWrite()`, `canManageStore()`, `requireWrite()`, `requireStoreManagement(storeId)`. The five checks on `AdminRole.STORE_MANAGER` in `AdminAccessService` and the one in `BeaconAdminService.listBeacons` become `isStoreScoped()`.
- Method-level `@RolesAllowed` on every mutating resource method (fail early, testable by reflection) plus the service-level checks as defence in depth.
- Flyway migration (next free number at merge time): widen `ck_user_access_role` and `ck_user_access_scope` of `user_access_assignments` for the two roles (store id required, region forbidden).
- `AccessAssignmentService`: accept and validate the two roles (store required, no region), German error text names all five roles; the audit text already includes role and scope.
- Keycloak realm roles `store-editor` and `store-viewer` added to `keycloak/realm/indooro-realm.json` (roles only, no new demo users) and `k8s/keycloak-realm-prod.json` (roles only).
- Contract: role enum of `AccessAssignmentCreateRequest`, `AccessAssignmentResponse`, `CurrentUserResponse` extended; generated types regenerated.
- Admin UI (small): `StaffRole` and route role lists, role labels (`Marktmitarbeiter (Bearbeiten)`, `Marktmitarbeiter (nur Lesen)`), the role picker and validation in the access form, `accessibleStores`, `candidateAccess`, and a `canWrite(role)` helper that hides the primary write buttons of the store detail page. The layout editor (lane `editor`) is not touched; a viewer who opens it gets the backend 403 on save.
- Docs: the role description in `docs/RUNBOOK.md` lists the five roles (there is no `ADMIN_LOGIN.md` in the repository).

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-role-access-control`: new requirements for the two store staff roles, their capability matrix, the database constraint, and assignment management; no existing requirement is rewritten (all `ADDED`).

## Impact

- Files: `backend/indooro_server/src/main/java/at/htl/admin/service/{AdminRole,AdminAccessService,AccessAssignmentService,BeaconAdminService,StoreAdminService,StoreLayoutAdminService,LayoutUnderlayService}.java`, resources `resource/admin/{StoreAdminResource,StoreLayoutAdminResource,StoreLayoutUnderlayResource,BeaconAdminResource,AdminProductResource,StoreReadinessResource,AdminCurrentUserResource,RegionAdminResource}.java` (annotations only; `RegionAdminResource` and `AdminCurrentUserResource` only gain the read roles), `AccessAssignmentDtos`, new migration under `backend/indooro_server/src/main/resources/db/migration/`, `keycloak/realm/indooro-realm.json`, `k8s/keycloak-realm-prod.json`, `api/openapi` generated source and `admin-ui/src/api/generated/schema.d.ts` and the two copies `backend/indooro_server/src/main/resources/META-INF/resources/{admin,customer}/types/api.d.ts` written by `npm run contract:types`, `admin-ui/src/{routes,accessAssignments,productStore,StoreDetailPage}.ts(x)`, `docs/RUNBOOK.md`, `api-tests/httpyac/04-role-route-matrix.http`.
- API: no new path. Existing paths accept two more roles; mutating calls return 403 for `store-viewer` and, for store update and archive and beacon archive, for `store-editor`.
- Migration: one Flyway file, constraint change only, no data change. Flyway: next free number at merge time (latest on `eng/integration` is V20).
- Dependencies by EP id: none required. Soft: EP-48 (audit log: the actor role is already in `AuditLogService.logByAdmin`; the new roles appear there with no extra work), EP-14, EP-16, EP-20 (they edit `StoreLayoutAdminResource`, `BeaconAdminResource`, `StoreLayoutAdminService`, `BeaconAdminService` in the layout lane; this change only touches annotations and one call per method there, so merge order is free, resolve conflicts at the annotation lines).
- Other changes that add store-scoped admin endpoints for `store-manager` (EP-18 positioning profile, EP-21 and later catalogue import sessions, EP-45 offers) copy the class-level list `admin, region-manager, store-manager`; their endpoints are therefore closed to the two new roles until the owner adds them, which is the safe default. The role matrix test scans the whole admin resource package, so those endpoints are checked once they are merged.
- Shared files that can conflict: the files above in the layout lane; `api/openapi` and generated types (contract rule: one change at a time); `AdminAccessService` (EP-47, EP-48 may add calls).
- Relation to existing changes: `add-admin-access-assignments` (assignment API this change extends; archive it first as a human step), `harden-platform-security-baseline` (states "Roles: unchanged"; this change adds roles after it, it does not alter its audit or rate-limit work), `protect-legacy-write-endpoints` (legacy write endpoints stay admin-only; not touched), `add-store-release-gate` (release and withdraw stay admin-only via `requireAdmin`, unchanged).
- Cloud class: 1 (backend unit and resource tests, admin-ui tests, contract check run on Linux; the Keycloak realm roles for production are a human step).
- Lane: `backend-platform` (already defined in `docs/engineering/backlog.yaml`; not redefined here).
- NOT in this change: region-level staff roles, a store owner who may manage other users' assignments (assignment management stays `admin` only), several stores per person (one active row per subject stays, partial unique index `uk_user_access_active_subject`), per-feature permission flags, calling the Keycloak admin API, renaming `store-manager`, new demo users or passwords, hiding write controls inside the layout editor (lane `editor`), a change to anonymous or mobile routes.
