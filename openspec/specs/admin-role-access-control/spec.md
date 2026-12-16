# admin-role-access-control Specification

## Purpose
Defines role-based and scope-based access control for protected Indooro admin workflows, including the five roles `admin`, `region-manager`, `store-manager`, `store-editor` and `store-viewer` and their database-backed region/store assignments. Implemented in `backend/indooro_server` (`AdminAccessService`, `AdminRole`, the `@RolesAllowed` lists of `at.htl.resource.admin`).
## Requirements
### Requirement: Admin role has full admin access
The system SHALL allow users with the `admin` role and an active Indooro access assignment to view and manage all regions, stores, beacons, layouts, product catalog maintenance, audit logs, and error logs in the protected Admin Platform.

#### Scenario: Admin lists all stores
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `admin` requests `/api/stores`
- **THEN** the response includes stores across all regions according to the existing filters and pagination

#### Scenario: Admin accesses system logs
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `admin` requests `/api/admin/logs`
- **THEN** the system returns audit log data

#### Scenario: Admin manages any store layout
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `admin` requests admin layout management for any store
- **THEN** the system allows access if the requested layout operation passes existing validation

#### Scenario: Admin creates or updates product catalog
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `admin` creates or updates a product through `/api/admin/products`
- **THEN** the system allows the mutation if product validation passes

#### Scenario: Admin deletes product catalog entry
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `admin` deletes a product through `/api/admin/products/{id}`
- **THEN** the system removes that product document from the catalog if it exists

### Requirement: Region manager access is scoped to assigned region
The system SHALL limit users with the `region-manager` role to data and actions for the region assigned in the Indooro user access table.

#### Scenario: Region manager lists stores
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `region-manager` requests `/api/stores`
- **THEN** the response includes only stores in the user's assigned region

#### Scenario: Region manager requests another region store
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `region-manager` requests a store outside the assigned region
- **THEN** the system rejects the request without returning the store

#### Scenario: Region manager edits assigned region store
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `region-manager` updates a store in the assigned region
- **THEN** the system applies the update using the existing store validation rules

#### Scenario: Region manager manages layout in assigned region
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `region-manager` manages layout data for a store in the assigned region
- **THEN** the system allows the operation if existing layout validation passes

### Requirement: Store manager access is scoped to assigned store
The system SHALL limit users with the `store-manager` role to the store assigned in the Indooro user access table.

#### Scenario: Store manager lists stores
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `store-manager` requests `/api/stores`
- **THEN** the response includes only the assigned store

#### Scenario: Store manager opens assigned store layout
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `store-manager` requests `/api/stores/{storeId}/layout/current` for the assigned store through the protected admin layout workflow
- **THEN** the system returns the current layout for that store

#### Scenario: Store manager requests another store layout
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `store-manager` requests `/api/stores/{storeId}/layout/current` for any other store through the protected admin layout workflow
- **THEN** the system rejects the request without returning layout data

#### Scenario: Store manager lists beacons
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `store-manager` lists or manages beacons
- **THEN** the system limits the operation to beacons and assignments relevant to the assigned store

### Requirement: Role and database assignment must agree
The system SHALL authorize protected admin actions only when the Keycloak role and active Indooro user access assignment agree on the user's role and scope.

#### Scenario: Keycloak role differs from database assignment
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated user has a Keycloak admin role that differs from the active Indooro access assignment role
- **THEN** the system rejects protected admin API access

#### Scenario: Disabled access assignment
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated user has an inactive or disabled Indooro access assignment
- **THEN** the system rejects protected admin API access

#### Scenario: Assignment references missing scope
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an active assignment references a missing region or store needed for scoped authorization
- **THEN** the system rejects protected admin access that depends on that missing scope

### Requirement: Scope mapping is stored by Keycloak subject
The system SHALL store access assignments by the stable Keycloak subject claim and include username, email, role, optional region, optional store, status, created timestamp, and updated timestamp.

#### Scenario: Current user lookup by subject
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated user requests the current-user API
- **THEN** the system looks up the Indooro assignment by the token subject claim

#### Scenario: Store manager assignment references store
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an assignment is created for a `store-manager`
- **THEN** the assignment records a store identifier that can be used for backend scope checks

#### Scenario: Region manager assignment references region
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an assignment is created for a `region-manager`
- **THEN** the assignment records a region identifier that can be used for backend scope checks

### Requirement: Admin data mutations respect scope
The system SHALL apply scope checks to protected admin mutations as well as reads, and SHALL reserve the global legacy catalog write endpoints (`POST /api/products`, `POST /api/products/bulk`) for the `admin` role. Product writes through `/api/admin/products` are store-scoped and are defined by the requirement "Store editor maintains content but not the store itself" and by `catalog-maintenance-operations`.

#### Scenario: Region manager creates store outside assigned region
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** a `region-manager` attempts to create or update a store for another region
- **THEN** the system rejects the mutation

#### Scenario: Store manager mutates beacon outside assigned store
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** a `store-manager` attempts to assign, release, update, or archive a beacon that is assigned to another store
- **THEN** the system rejects the mutation (a beacon without an active assignment can be assigned to the own store by a store role that may assign beacons)

#### Scenario: Store manager archives assigned store resource
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** a `store-manager` mutates an allowed resource inside the assigned store
- **THEN** the system allows the mutation only if the existing domain validation rules allow that action

#### Scenario: Non-admin attempts a global product mutation
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an authenticated `region-manager`, `store-manager`, `store-editor` or `store-viewer` calls `POST /api/products` or `POST /api/products/bulk`
- **THEN** the system rejects the mutation without changing product catalog data

#### Scenario: Store-scoped product mutation by a non-admin
- **GIVEN** an authenticated `store-manager` of store A
- **WHEN** the user upserts a product for store A through `POST /api/admin/products`
- **THEN** the system accepts it subject to product validation, and rejects the same call for store B with 403

### Requirement: Public customer routes do not use admin scope filtering
The system SHALL NOT require Keycloak admin roles or Indooro user access assignments for public customer/mobile routes.

#### Scenario: Store manager scope exists
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an anonymous mobile client requests a public route while admin scope rules exist in the backend
- **THEN** the public route remains accessible without resolving a Keycloak subject

#### Scenario: Public product search is requested
- **GIVEN** Keycloak authentication and Indooro access assignments are configured
- **WHEN** an anonymous customer searches products
- **THEN** admin role and scope checks are not applied to the request

### Requirement: Admins manage access assignments in the admin UI
The system SHALL let only users with the role `admin` list, create and deactivate access assignments through `/api/admin/access-assignments` and the admin page "Zugänge", without SQL. A created assignment SHALL be `ACTIVE`. A `store-manager` assignment SHALL reference exactly one active store and no region; a `region-manager` assignment SHALL reference exactly one active region and no store; an `admin` assignment SHALL reference neither. The system SHALL reject a second active assignment for the same Keycloak subject with 409. The system SHALL reject deactivating the caller's own assignment with 409. Every create and every deactivation SHALL write an audit log entry of type `USER_ACCESS`. Keycloak users and realm roles SHALL still be created in the Keycloak console; the backend SHALL NOT call the Keycloak admin API.

#### Scenario: Admin creates a store manager for one store
- **GIVEN** a signed-in admin and an active store
- **WHEN** the admin creates an assignment with a Keycloak subject, role `store-manager` and that store
- **THEN** the system stores an active assignment with that store and no region, writes a `USER_ACCESS` `CREATE` audit entry, and the new user's admin requests are scoped to that store only

#### Scenario: Store manager without store
- **GIVEN** a signed-in admin
- **WHEN** the admin creates a `store-manager` assignment without a store, or a `region-manager` assignment without a region
- **THEN** the system rejects the request with 400 and stores nothing

#### Scenario: Second active assignment for a subject
- **GIVEN** an active assignment for a Keycloak subject
- **WHEN** an admin creates another assignment for the same subject
- **THEN** the system rejects the request with 409

#### Scenario: Deactivation
- **GIVEN** an active assignment of another user
- **WHEN** the admin deactivates it
- **THEN** the assignment status is `DISABLED`, a `USER_ACCESS` `DEACTIVATE` audit entry is written, and the user's next protected admin request is rejected

#### Scenario: Non-admin roles
- **GIVEN** a signed-in `region-manager` or `store-manager`
- **WHEN** the user calls any access assignment endpoint or opens the page "Zugänge"
- **THEN** the API answers 403 and the admin UI shows access denied without calling the access assignment API

### Requirement: Users without access see their own Keycloak subject
The system SHALL return the token subject, username and email of any signed-in user from `GET /api/admin/me/identity`, also without a role or access assignment, and SHALL answer 401 to anonymous requests. When `/api/admin/me` answers 403, the admin UI SHALL show this subject on the access-denied page with a copy action, so the user can hand it to an admin.

#### Scenario: Signed-in user without assignment
- **GIVEN** a user signed in through Keycloak without an active access assignment
- **WHEN** the user opens the admin UI
- **THEN** the page shows "Zugriff verweigert" and the user's Keycloak subject with a copy button

#### Scenario: Expired session
- **GIVEN** a browser without a valid session
- **WHEN** `/api/admin/me` answers 401
- **THEN** the admin UI shows the session message and no subject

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

### Requirement: Beacon and product pages show write controls per role
The admin UI SHALL show a write control on the beacon page and the product page if and only if the signed-in role is accepted by the backend for that action, and SHALL NOT render the control otherwise. For beacons: edit, release, assign or move, and row selection with the bulk assign bar SHALL be available to `admin`, `region-manager`, `store-manager` and `store-editor` inside their scope and SHALL NOT be rendered for `store-viewer`; archive SHALL be available to `admin`, `region-manager` and `store-manager` and SHALL NOT be rendered for `store-editor` and `store-viewer`; create and bulk create SHALL stay `admin` only. For products: create, edit and delete SHALL NOT be rendered for `store-viewer`; the availability dialog and the CSV and Belegplan import SHALL NOT be rendered for `store-editor` and `store-viewer`. Read access (lists, search, filters, paging) SHALL stay unchanged for every role, an unknown or missing role SHALL get no write control, and the backend SHALL remain the only authority.

#### Scenario: Viewer opens the beacon page
- **GIVEN** a signed-in `store-viewer` of store A and a beacon assigned to store A
- **WHEN** the user opens the beacon page
- **THEN** the page lists the beacon and renders no "Bearbeiten", "Freigeben", "Archivieren", assign or move select, row checkbox or bulk assign control, and the browser sends no write request

#### Scenario: Editor opens the beacon page
- **GIVEN** a signed-in `store-editor` of store A and a beacon assigned to store A
- **WHEN** the user opens the row menu of that beacon
- **THEN** "Bearbeiten" and "Freigeben" are available and "Archivieren" is not rendered

#### Scenario: Manager keeps the archive control
- **GIVEN** a signed-in `store-manager` of store A and a beacon assigned to store A
- **WHEN** the user opens the row menu of that beacon
- **THEN** "Archivieren" is available, and "Beacon anlegen" is not rendered

#### Scenario: Viewer opens the product page
- **GIVEN** a signed-in `store-viewer` of store A with products in the list
- **WHEN** the user opens the product page
- **THEN** the product list, search and paging work and the page renders no "Produkt anlegen", "Bearbeiten", "Verfügbarkeit", "Löschen" or import control

#### Scenario: Editor opens the product page
- **GIVEN** a signed-in `store-editor` of store A with products in the list
- **WHEN** the user opens the product page
- **THEN** "Produkt anlegen", "Bearbeiten" and "Löschen" are available and "Verfügbarkeit" and the CSV and Belegplan import are not rendered

#### Scenario: Missing or unknown role
- **GIVEN** a user whose role is missing or not one of the five staff roles
- **WHEN** the control rules are evaluated
- **THEN** every write control is hidden

