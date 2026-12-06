## ADDED Requirements

### Requirement: Store staff roles below the store manager
The system SHALL support the Keycloak realm roles and access assignment roles `store-editor` and `store-viewer`, each bound to exactly one active store and to no region, in addition to `admin`, `region-manager` and `store-manager`. Scope for both roles SHALL be resolved like the scope of `store-manager`: data and actions outside the assigned store SHALL be rejected, and store lists SHALL contain only the assigned store. The existing roles SHALL keep their current behaviour.

#### Scenario: Viewer lists stores
- **GIVEN** an active `store-viewer` assignment for store A and a matching Keycloak role
- **WHEN** the user requests `/api/stores`
- **THEN** the response contains only store A

#### Scenario: Editor requests another store
- **GIVEN** an active `store-editor` assignment for store A
- **WHEN** the user requests `/api/stores/{storeId}/layout/current` for store B
- **THEN** the system rejects the request with 403 without returning layout data

#### Scenario: Role in token differs from assignment
- **GIVEN** an active `store-viewer` assignment and a token that carries only the realm role `store-editor`
- **WHEN** the user calls any protected admin API
- **THEN** the system rejects the request with 403

#### Scenario: Existing store manager unchanged
- **GIVEN** an active `store-manager` assignment for store A
- **WHEN** the user saves a layout, assigns a beacon, upserts a product and archives a beacon inside store A
- **THEN** each action is allowed as before, subject to its existing validation

### Requirement: Store viewer is read-only
The system SHALL allow a `store-viewer` to call only read endpoints of the protected admin API for the assigned store and SHALL reject every mutation with 403 before any data changes. Mutations include layout save and activation, underlay put and delete, beacon create, bulk create, update, assign, release and archive, product upsert, delete and bulk import, and store update and archive. The check SHALL hold both at the resource (token role) and in the service (assignment role).

#### Scenario: Viewer reads layout and readiness
- **GIVEN** an active `store-viewer` assignment for store A
- **WHEN** the user requests the current layout, the layout versions, the readiness report and the beacons of store A
- **THEN** the system returns the data

#### Scenario: Viewer tries to save a layout
- **GIVEN** an active `store-viewer` assignment for store A
- **WHEN** the user posts a layout version to `/api/stores/{storeId}/layout/versions` for store A
- **THEN** the system answers 403 and no layout version is stored

#### Scenario: Viewer tries a product or beacon mutation
- **GIVEN** an active `store-viewer` assignment for store A
- **WHEN** the user upserts a product, deletes a product, creates a beacon or assigns a beacon to store A
- **THEN** the system answers 403 for each and changes nothing

#### Scenario: Service called without the resource
- **GIVEN** the current user is a `store-viewer`
- **WHEN** a store admin service mutation method is invoked directly
- **THEN** `AdminAccessService.requireWrite` throws a forbidden error before any repository write

### Requirement: Store editor maintains content but not the store itself
The system SHALL allow a `store-editor` to save and activate layout versions, put and delete the underlay, update, assign and release beacons of the assigned store, and upsert, delete and bulk import products, all inside the assigned store, subject to the existing validation. The system SHALL reject with 403 an update or archive of the store and an archive of a beacon by a `store-editor`. Beacon creation and bulk creation SHALL stay `admin` only. Store creation, store release and withdrawal, readiness profile changes, region mutations, logs and access assignment management SHALL stay unavailable to every store-scoped role.

#### Scenario: Editor saves a layout and assigns a beacon
- **GIVEN** an active `store-editor` assignment for store A
- **WHEN** the user saves a valid layout version for store A and assigns a free beacon to store A
- **THEN** both actions succeed and each writes its usual audit entry naming the acting user

#### Scenario: Editor updates the store
- **GIVEN** an active `store-editor` assignment for store A
- **WHEN** the user sends `PUT /api/stores/{storeId}` or `PATCH /api/stores/{storeId}/archive` for store A
- **THEN** the system answers 403 and the store is unchanged

#### Scenario: Editor archives a beacon
- **GIVEN** an active `store-editor` assignment for store A and a beacon assigned to store A
- **WHEN** the user archives that beacon
- **THEN** the system answers 403 and the beacon stays active

#### Scenario: Editor outside own store
- **GIVEN** an active `store-editor` assignment for store A
- **WHEN** the user assigns a beacon to store B
- **THEN** the system answers 403

### Requirement: New mutating endpoints are not writable by viewers by default
The system SHALL keep a build-time check that lists every mutating method (`POST`, `PUT`, `PATCH`, `DELETE`) of the store-scoped admin resources and fails when a method permits `store-viewer`, or when a store-management method (store update, store archive, beacon archive) permits `store-editor`.

#### Scenario: Mutating method added with the class-level role list
- **GIVEN** a developer adds a `POST` method to a store-scoped admin resource without a method-level `@RolesAllowed`
- **WHEN** the backend test suite runs
- **THEN** the role matrix test fails and names the resource and method

### Requirement: Access assignments accept the store staff roles
The system SHALL let an `admin` create access assignments with the role `store-editor` or `store-viewer` through `/api/admin/access-assignments`. Such an assignment SHALL reference exactly one active store and no region; a missing store, a given region, an unknown or archived store SHALL be rejected with 400 and store nothing. The database SHALL enforce the same rule with the constraints `ck_user_access_role` and `ck_user_access_scope`. The one-active-assignment-per-subject rule, deactivation and `USER_ACCESS` audit entries SHALL apply unchanged.

#### Scenario: Admin creates a viewer for one store
- **GIVEN** a signed-in admin and an active store
- **WHEN** the admin creates an assignment with role `store-viewer` and that store
- **THEN** the system stores an active assignment with that store and no region and writes a `USER_ACCESS` `CREATE` audit entry that names the role

#### Scenario: Editor without store or with region
- **GIVEN** a signed-in admin
- **WHEN** the admin creates a `store-editor` assignment without a store, or with a region
- **THEN** the system answers 400 and stores nothing

#### Scenario: Database rejects an unscoped store role
- **GIVEN** the migrated schema
- **WHEN** a row with role `store-viewer` and `store_id` NULL is inserted directly
- **THEN** the database rejects it with a check constraint violation

#### Scenario: Unknown role text
- **GIVEN** a signed-in admin
- **WHEN** the admin creates an assignment with the role `store-owner`
- **THEN** the system answers 400 and the message names the five allowed roles

### Requirement: Admin UI reflects store staff roles
The admin UI SHALL show the two roles with German labels in the access form, the access list and the current-user display, SHALL treat them like `store-manager` for store scope and route visibility, and SHALL hide the primary write controls of the store detail page for roles that cannot use them. The backend SHALL remain the only authority.

#### Scenario: Viewer opens the store detail page
- **GIVEN** a signed-in `store-viewer` of store A
- **WHEN** the user opens the detail page of store A
- **THEN** the page shows the data and shows no edit, archive or beacon assignment control

#### Scenario: Access form offers the new roles
- **GIVEN** a signed-in admin on the page "Zugänge"
- **WHEN** the admin picks the role `store-editor` or `store-viewer`
- **THEN** the form requires a store, hides the region picker and sends only the store id
