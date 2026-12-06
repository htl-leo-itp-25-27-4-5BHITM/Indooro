## Context

Verified state in this worktree:

- `AdminRole` has `ADMIN`, `REGION_MANAGER`, `STORE_MANAGER` with `fromValue` throwing 403 for unknown values. `AdminAccessService.currentUser()` loads the active row by Keycloak subject and requires the token to carry the same realm role (`identity.hasRole(role.value())`), so a role mismatch is already a 403.
- Store scope is enforced in `AdminAccessService`: `effectiveStoreFilter` (line with `!= STORE_MANAGER`), `requireStoreAccess`, `requireStoreCreateAccess`, `requireStoreMutationAccess`, `canSeeBeaconStore`, plus `BeaconAdminService.listBeacons` (`role() == STORE_MANAGER` picks `scopeStoreId`). `scopedRegionId` already maps a store-scoped user to its store's region.
- Resource classes carry a class-level `@RolesAllowed({"admin","region-manager","store-manager"})`. Only `RegionAdminResource` and a few global resources narrow single methods to `admin`. There is no read/write distinction for store-scoped roles.
- Store release and withdraw are admin-only (`StoreAdminService.setReleased` calls `requireAdmin`). A `store-manager` can update and archive its store (`updateStore` via `requireStoreMutationAccess`, `archiveStore` via `requireStoreAccess`) and archive beacons of the store.
- `user_access_assignments` (V4): `ck_user_access_role CHECK (role IN ('admin','region-manager','store-manager'))`, `ck_user_access_scope` requires `store_id IS NOT NULL` for `store-manager`; partial unique index `uk_user_access_active_subject`. `AccessAssignmentService.applyScope` is a `switch` over `AdminRole` (no `default`, so adding enum values fails compilation until handled: a useful guard).
- Realm roles exist in `keycloak/realm/indooro-realm.json` and `k8s/keycloak-realm-prod.json`; admin UI uses `StaffRole` in `admin-ui/src/routes.ts` and string comparisons with `"store-manager"` in `Dashboard.tsx`, `StoresPage.tsx`, `StoreDetailPage.tsx`, `productStore.ts`, `accessAssignments.ts`, `main.tsx` (`ROLE_TEXT`).
- Tests that show the pattern: `AdminAccessServiceStoreScopeTest` (stubbed current user, mocked repository), `AccessAssignmentResourceTest` and `StoreLayoutAdminResourceRoleTest` (`@TestSecurity(roles=...)`, `@InjectMock AdminAccessService`), httpYac `api-tests/httpyac/04-role-route-matrix.http`. `%test` disables OIDC and Flyway migration at start, so the SQL change needs its own test.

## Goals / Non-Goals

**Goals:**
- Two store-scoped roles with a documented capability matrix, enforced in the backend, visible in the admin UI.
- No change for existing users: `store-manager`, `region-manager`, `admin` behave exactly as before.
- Deny by default: a new role that nobody mapped to a method cannot write.

**Non-Goals:**
- Region-level staff roles, multi-store assignments, assignment management by store managers, permission flags, Keycloak admin API calls, renaming roles.
- Changing anonymous, mobile or legacy-write routes.
- Layout editor internals (lane `editor`).

## Decisions

### 1. Two new roles instead of permission flags

`store-viewer` and `store-editor`, plus the existing `store-manager` as owner. Alternative: a `permissions` column or `can_write` flag on the assignment. Rejected: the role string must already match a Keycloak realm role (`currentUser()`), so a flag would exist in two places; named roles keep the single-source check and the existing UI vocabulary. Alternative: rename `store-manager` to `store-owner`. Rejected: breaks every token, test, realm export and doc for no capability gain.

### 2. Capability matrix

| Action (store scope = assigned store) | viewer | editor | manager | region-manager | admin |
|---|---|---|---|---|---|
| All `GET` under `/api/stores/{id}/**`, `/api/beacons`, `/api/admin/products`, `/api/regions` (read), `/api/admin/me` | yes | yes | yes | region | all |
| Layout save, activate; underlay put, delete | no | yes | yes | region | all |
| Beacon update, assign, release (beacon of the assigned store; unassigned beacons stay admin only) | no | yes | yes | region | all |
| Beacon create, bulk create (`requireAdmin` today) | no | no | no | no | all |
| Product upsert, delete, bulk | no | yes | yes | region | all |
| Store update, store archive, beacon archive | no | no | yes | region | all |
| Store create (own region only for region-manager), region mutations, store release/withdraw, readiness profile field of the store form, access assignments, logs | no | no | no | store create as today, rest no | yes |

The last two rows are unchanged from today (`createBeacon` and `bulkCreate` call `requireAdmin`; `requireStoreCreateAccess` denies store-scoped roles; release and withdraw call `requireAdmin`; a changed readiness profile calls `requireAdmin`; assignments and logs are admin-only). `store-viewer` and `store-editor` see the same data as a `store-manager` of the same store, including the store audit (`GET /api/stores/{id}/audit`); open question 2.

### 3. Capability methods, deny by default

```java
public enum AdminRole {
    ADMIN("admin"), REGION_MANAGER("region-manager"), STORE_MANAGER("store-manager"),
    STORE_EDITOR("store-editor"), STORE_VIEWER("store-viewer");
    public boolean isStoreScoped()   // STORE_MANAGER, STORE_EDITOR, STORE_VIEWER
    public boolean canWrite()        // every role except STORE_VIEWER
    public boolean canManageStore()  // ADMIN, REGION_MANAGER, STORE_MANAGER
}
```

`AdminAccessService.requireWrite()` throws `ForbiddenException("Diese Rolle darf nur lesen.")` for the viewer; `requireStoreManagement(UUID storeId)` calls `requireStoreAccess` then throws `ForbiddenException("Diese Aktion ist Marktleitern vorbehalten.")` for the editor. Both are called first in the mutating service methods: `StoreLayoutAdminService.saveLayoutVersion`, `activateLayoutVersion`; `LayoutUnderlayService.save` and `delete`; `BeaconAdminService.updateBeacon`, `assignBeacon`, `releaseBeacon` (write) and `archiveBeacon` (management; `createBeacon` and `bulkCreate` already call `requireAdmin`); `StoreAdminService.updateStore`, `archiveStore` (management); `AdminProductResource` upsert, delete, bulk (write). The exact method names are verified again in task 0.3.

### 4. Two layers: annotation and service

Method-level `@RolesAllowed` on each mutating resource method uses the realm roles from the token and rejects early with 403 before any database access; the service-level check uses the role of the active assignment. Because `currentUser()` requires both to agree, the layers cannot disagree for a valid user; the service check also protects calls that bypass the resource (scheduled code, other services). `createStore`, `releaseStore`, `withdrawStore`, `createBeacon` and `bulkCreate` get a method-level `@RolesAllowed` without the store roles (`admin`, `region-manager` for `createStore`; `admin` for the others), because the service already rejects them and the annotation makes the matrix test pass. A reflection test (task 1.4) scans every resource class in `at.htl.resource.admin` that lists `store-manager` and asserts that no non-GET method lists `store-viewer`, and that the three store-management methods do not list `store-editor`. This is the guard against a future endpoint added with the class-level default: a new mutating method inherits the class-level list, so the test fails until the author narrows it.

### 5. Migration

```sql
ALTER TABLE user_access_assignments DROP CONSTRAINT ck_user_access_role;
ALTER TABLE user_access_assignments ADD CONSTRAINT ck_user_access_role
    CHECK (role IN ('admin','region-manager','store-manager','store-editor','store-viewer'));
ALTER TABLE user_access_assignments DROP CONSTRAINT ck_user_access_scope;
ALTER TABLE user_access_assignments ADD CONSTRAINT ck_user_access_scope CHECK (
    (role = 'admin' AND region_id IS NULL AND store_id IS NULL)
    OR (role = 'region-manager' AND region_id IS NOT NULL AND store_id IS NULL)
    OR (role IN ('store-manager','store-editor','store-viewer') AND store_id IS NOT NULL));
```

Constraint names are checked against V4 and later migrations (only V17 touches the table, by `UPDATE`). Rollback: a down step is not part of Flyway here; deactivate rows with the new roles, then recreate the old constraints by hand. The migration is additive for the data: no row changes.

### 6. Assignment management

`AccessAssignmentService.parseRole` iterates `AdminRole.values()`, so the new values are accepted automatically; the error text lists all five. `applyScope` gets the same branch for the three store roles (store required, region forbidden, store must be ACTIVE); the German message names the role (`Ein Marktmitarbeiter (store-editor) braucht einen Markt.`). Only `admin` creates assignments (unchanged). One active row per subject stays: promoting an editor to manager means deactivate then create, as today.

### 7. Admin UI

`StaffRole` gains the two values; `staffRoutes` lists them for Dashboard, Stores, Beacons, Produkte, Layout Editor (read access is useful for a viewer); `visibleRoutes`, `candidateAccess` (store scope check for `store-viewer` and `store-editor` as for `store-manager`), `accessibleStores`, `candidateNavigationPath` (editor link with `storeId`) treat all three store roles alike through one helper `isStoreScoped(role)` in `routes.ts`. `canWrite(role)` returns false for the viewer and `canManageStore(role)` false for viewer and editor; `StoreDetailPage` uses them to hide "Bearbeiten", "Archivieren" and beacon assign controls. Backend remains the authority; hidden buttons are convenience.

### 8. Keycloak

Realm roles `store-editor` and `store-viewer` are added to the dev realm JSON and the prod realm JSON. No user, no password, no secret is added. Applying the prod realm and creating real users is a human step (`(Mensch: Keycloak-Konsole)`).

## Risks / Trade-offs

- A new mutating endpoint added later inherits the class-level role list and would be writable by `store-viewer`. Mitigation: the reflection test in decision 4 fails the build.
- Endpoints that other planned changes add with the class-level list `admin, region-manager, store-manager` stay closed to the new roles (deny by default); their owners decide whether to open them for the viewer (GET) or editor.
- The legacy static admin pages under `META-INF/resources/admin/core.js` keep their role lists and are not changed; the new roles use the admin-ui.
- `admin-ui` hides buttons for the viewer but the layout editor does not; a viewer sees a 403 message on save. Accepted, tracked in open question 3.
- Token and assignment must carry the same role; an admin who creates the assignment but forgets the Keycloak role gets the existing "Keycloak-Rolle und Indooro-Zugriffsrolle stimmen nicht ueberein" 403. Unchanged behaviour, documented in the runbook.
- Constraint swap runs inside Flyway's transaction on a tiny table; no lock concern.

## Migration

Deploy order: backend with migration first (new roles accepted, nobody has them yet), then realm roles in Keycloak, then assignments in the admin UI. Existing rows and tokens are untouched.

## Open Questions

1. May a `store-editor` activate a layout version (it changes what the app shows) or only save drafts? This design allows it, as `store-manager` today; a stricter rule is one more annotation and one `requireStoreManagement` call. Team to decide.
2. Should a `store-viewer` see the store audit (`GET /api/stores/{id}/audit`, contains actor names)? Allowed here for simplicity; team to decide.
3. Should the layout editor open read-only for the viewer (needs a change in lane `editor`)? Proposed as a separate small idea if wanted.
4. German role labels: `Marktmitarbeiter (Bearbeiten)` and `Marktmitarbeiter (nur Lesen)` are proposals.
