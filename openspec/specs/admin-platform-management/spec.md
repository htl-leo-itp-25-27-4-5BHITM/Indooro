# admin-platform-management Specification

## Purpose
Defines the protected Admin Platform management surface for staff workflows such as regions, stores, beacons, layout administration, audit logs, error logs, role-aware UI state, and archive-based lifecycle behavior.
## Requirements
### Requirement: Admin Platform is the staff management surface
The system SHALL provide an Admin Platform under `/admin` for authorized staff to manage Indooro regions, stores, beacons, layouts, audit logs, and error logs.

#### Scenario: Authorized admin opens platform
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** a Keycloak-authenticated user with an active allowed Indooro assignment opens `/admin/`
- **THEN** the system redirects to the React Admin Platform under `/admin/next/` (`admin-ui/`) and allows the frontend to load protected admin data according to role and scope

#### Scenario: Anonymous user opens platform
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an anonymous user opens `/admin/`
- **THEN** the system starts the configured Keycloak login flow instead of rendering protected admin data

### Requirement: Region management is protected
The system SHALL protect region management APIs and SHALL apply role and scope rules before returning or mutating region data.

#### Scenario: Admin lists regions
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an authenticated `admin` requests region data
- **THEN** the system returns the available regions according to existing filters

#### Scenario: Store manager requests unrelated regions
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an authenticated `store-manager` requests broad region management data
- **THEN** the system restricts or rejects the response according to the user's assigned store scope

### Requirement: Store management is protected and scoped
The system SHALL protect store management APIs and SHALL return or mutate only stores allowed by the current user's role and Indooro assignment.

#### Scenario: Region manager creates a store in assigned region
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** a `region-manager` creates a store for the assigned region
- **THEN** the system accepts the mutation if all existing validation rules pass

#### Scenario: Region manager creates a store outside assigned region
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** a `region-manager` creates or updates a store outside the assigned region
- **THEN** the system rejects the mutation without changing store data

### Requirement: Beacon management is protected and scoped
The system SHALL protect beacon creation, update, archive, assignment, release, and listing workflows and SHALL apply role and store/region scope checks.

#### Scenario: Admin assigns beacon
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an authenticated `admin` assigns an active beacon to a store
- **THEN** the system records the assignment according to existing beacon validation rules

#### Scenario: Store manager edits another store beacon
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** a `store-manager` attempts to assign, release, update, or archive beacon data outside the assigned store
- **THEN** the system rejects the mutation without exposing unrelated beacon data

### Requirement: Admin layout management is protected and scoped
The system SHALL protect admin layout routes under `/api/stores/{storeId}/layout/*` and SHALL enforce that users can only manage layouts for stores allowed by their role and assignment.

#### Scenario: Store manager opens assigned layout
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** a `store-manager` requests the admin layout editor data for the assigned store
- **THEN** the system returns the layout data needed by the editor

#### Scenario: Store manager opens another store layout
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** a `store-manager` requests admin layout data for another store
- **THEN** the system rejects the request without returning layout details

### Requirement: Audit logs are admin-visible operational history
The system SHALL provide protected audit log access for users whose role allows operational history inspection: `admin` users for all entries (`/api/admin/logs` and `/api/admin/audit-events`), `region-manager` and `store-manager` users for the entries of their own region or store through `/api/admin/audit-events` and the store audit history.

#### Scenario: Admin opens audit logs
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an authenticated `admin` requests `/api/admin/logs`
- **THEN** the system returns audit log data according to existing pagination or filters

#### Scenario: Non-admin requests audit logs
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an authenticated user without sufficient log permissions requests audit logs
- **THEN** the system rejects the request without returning audit history

### Requirement: Error logs are protected diagnostics
The system SHALL provide protected error log access for users whose role allows diagnostics inspection and SHALL avoid exposing error diagnostics through anonymous routes.

#### Scenario: Admin opens error logs
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an authenticated `admin` requests `/api/admin/error-logs`
- **THEN** the system returns error log data according to existing pagination or filters

#### Scenario: Anonymous user requests error logs
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an anonymous user requests `/api/admin/error-logs`
- **THEN** the system rejects the request and returns no diagnostics data

### Requirement: Admin UI handles authorization state explicitly
The Admin Platform SHALL display identity, role, scope, loading, denied, and empty states without rendering stale protected data after a 401 or 403 response.

#### Scenario: Current user loads successfully
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** the Admin UI loads the current authenticated user's identity and access assignment
- **THEN** the UI displays the user's username, email or fallback identifier, role, and relevant region/store scope

#### Scenario: Protected fetch receives 403
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** a protected admin API request returns a 403 authorization failure
- **THEN** the UI shows an access denied state for the affected view instead of silently keeping partial or previous data

### Requirement: Archive semantics are preferred over destructive deletion
The system SHALL prefer archive/status-based lifecycle transitions for managed admin records where the domain model supports archiving, so historical relationships remain inspectable.

#### Scenario: Store is archived
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an authorized admin archives a store
- **THEN** the store is excluded from active workflows according to existing filters without requiring hard deletion

#### Scenario: Beacon is archived
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an authorized admin archives a beacon
- **THEN** mobile detection excludes the archived beacon from active identity responses

### Requirement: Admin dashboard summarizes operational state
The Admin Platform SHALL provide dashboard/status information for active regions, active stores, free beacons, assigned beacons, and recent system actions where the user's role allows access.

#### Scenario: Authorized admin opens dashboard
- **GIVEN** an authenticated admin user has permission for dashboard data
- **WHEN** the Admin Platform loads
- **THEN** it shows high-level operational counts and recent system activity

#### Scenario: Scoped user opens dashboard
- **GIVEN** an authenticated scoped user opens the Admin Platform
- **WHEN** dashboard data is loaded
- **THEN** counts and links respect the user's role and scope

### Requirement: Store and beacon lists support filters
The Admin Platform SHALL support practical list filtering for store and beacon management workflows.

#### Scenario: Stores are filtered
- **GIVEN** an authorized user can view stores
- **WHEN** the user filters by query, region, status, page, or size
- **THEN** the backend returns the matching scoped store list

#### Scenario: Beacons are filtered
- **GIVEN** an authorized user can view beacons
- **WHEN** the user filters by status, assignment state, store, or search query
- **THEN** the backend returns matching scoped beacon data

### Requirement: Store detail exposes related operational data
The Admin Platform SHALL expose store detail data that includes store metadata, active beacon assignments, layout versions, and audit history where allowed.

#### Scenario: Store detail is opened
- **GIVEN** an authorized user opens a store inside their scope
- **WHEN** the store detail view loads
- **THEN** the UI can show store metadata, assigned beacons, layout versions, and relevant audit history

#### Scenario: Store is outside scope
- **GIVEN** a scoped user requests a store outside their assignment
- **WHEN** the backend evaluates the request
- **THEN** protected store detail and related operational data are not returned

### Requirement: Beacon validation protects identity consistency
The backend SHALL validate beacon identity input so `uuid` is required, `beaconCode` is unique, identity keys are unique, and `major`/`minor` are either both supplied or both absent.

#### Scenario: Major without minor is submitted
- **GIVEN** a beacon create or update request includes `major` but omits `minor`
- **WHEN** the backend validates the request
- **THEN** it rejects the request with a bad-request error

#### Scenario: Duplicate identity is submitted
- **GIVEN** another beacon already uses the same identity key
- **WHEN** a beacon create or update request would duplicate it
- **THEN** the backend rejects the mutation

### Requirement: Store archival ends active beacon assignments
The Admin Platform SHALL end active beacon assignments when a store is archived so archived stores do not remain active mobile detection targets.

#### Scenario: Store is archived
- **GIVEN** a store has active beacon assignments
- **WHEN** an authorized user archives the store
- **THEN** the system ends active assignments for that store as part of archive handling

#### Scenario: Mobile detection runs after archive
- **GIVEN** a store has been archived
- **WHEN** mobile detection evaluates beacon assignments
- **THEN** archived store/beacon relationships are excluded from active customer detection

### Requirement: Error log page exposes diagnostics safely
The Admin Platform SHALL provide a protected server-log/error-log page that lists recent API errors and allows stack trace inspection for authorized users.

#### Scenario: Admin opens server logs
- **GIVEN** an authenticated `admin` opens `/admin/server-logs/`
- **WHEN** the page loads error log data
- **THEN** recent status code, method, path, message, type, and diagnostic details are visible

#### Scenario: Anonymous user opens server logs
- **GIVEN** an anonymous user requests the server-log page or API
- **WHEN** Keycloak protection is active
- **THEN** the system does not expose protected diagnostic data

### Requirement: Admin frontend consumes error responses once
The Admin UI SHALL handle API error response bodies without consuming the same response stream multiple times.

#### Scenario: API returns validation error
- **GIVEN** an admin mutation returns a structured or textual error response
- **WHEN** the frontend displays the error
- **THEN** it reads and presents the error without triggering body-consumed failures

### Requirement: Admin product management is available in the Admin Platform
The Admin Platform SHALL provide a product management surface that lets authorized admins create, update, or delete product catalog documents with product id, name, price, and layout code.

#### Scenario: Admin creates product
- **GIVEN** an authenticated user with the `admin` role and an active Indooro admin assignment opens the Admin Platform
- **WHEN** the user submits a valid product with id, name, price, and layout code
- **THEN** the Admin Platform sends the product to the protected admin product API and shows a success state after the product is indexed

#### Scenario: Admin deletes product
- **GIVEN** an authenticated user with the `admin` role sees a product in the Admin Platform product list
- **WHEN** the user confirms deletion for that product
- **THEN** the Admin Platform sends a delete request to the protected admin product API and removes the product from the list after the product document is deleted

#### Scenario: Product form is incomplete
- **GIVEN** an authenticated admin is using the product management form
- **WHEN** the user submits a product without a required field or with a negative price
- **THEN** the system rejects the submission and keeps the existing catalog unchanged

#### Scenario: Scoped user opens the products page
- **GIVEN** an authenticated `region-manager`, `store-manager`, `store-editor` or `store-viewer` opens the Admin Platform
- **WHEN** role-aware UI state is applied
- **THEN** the Produkte navigation entry is shown and the store picker offers only stores of the user's scope; the backend decides which product mutations are allowed

### Requirement: Admin store management supports coordinates
The Admin Platform SHALL allow optional latitude and longitude values to be maintained for stores and SHALL validate geographic ranges before persisting them.

#### Scenario: Admin saves valid coordinates
- **GIVEN** an authorized admin or scoped manager can update a store
- **WHEN** they submit latitude between -90 and 90 and longitude between -180 and 180
- **THEN** the backend persists the coordinates with the store

#### Scenario: Admin submits invalid coordinates
- **GIVEN** an authorized admin or scoped manager can update a store
- **WHEN** latitude or longitude is outside the valid range
- **THEN** the backend rejects the store mutation without changing stored coordinates

#### Scenario: Store coordinates are optional
- **GIVEN** a store is created before exact coordinates are known
- **WHEN** the admin leaves latitude and longitude empty
- **THEN** the store can still be saved, but mobile store maps do not render a fake production pin for it

### Requirement: Admin Platform uses real protected subpages
The Admin Platform SHALL expose focused, protected staff pages under `/admin/` instead of relying on hash anchors as the primary navigation model.

#### Scenario: Staff opens dashboard
- **WHEN** an authenticated staff user opens `/admin/`
- **THEN** the system redirects to the React dashboard under `/admin/next/` with navigation to allowed management pages

#### Scenario: Staff opens management page directly
- **WHEN** an authenticated staff user opens `/admin/regions/`, `/admin/stores/`, `/admin/stores/detail/`, `/admin/beacons/`, `/admin/products/`, or `/admin/recipes/`
- **THEN** the system redirects to the same page under `/admin/next/` (`route-cutover.js`; the legacy page only with `?legacy=1`) and loads only the workflow data needed by that page

#### Scenario: Anonymous user opens management page
- **WHEN** an anonymous user opens any protected Admin Platform subpage under `/admin/`
- **THEN** the system starts the configured Keycloak login flow instead of rendering protected admin data

### Requirement: Admin navigation is role-aware across pages
The Admin Platform SHALL render navigation and workflow entry points according to the authenticated user's role and Indooro scope on every Admin Platform page.

#### Scenario: Admin opens navigation
- **WHEN** an authenticated `admin` opens an Admin Platform page
- **THEN** navigation includes dashboard, regions, stores, beacons, products, categories, recipes, search index, server logs, access assignments, audit log, and layout editor entry points

#### Scenario: Non-admin opens navigation
- **WHEN** an authenticated `region-manager` or `store-manager` opens an Admin Platform page
- **THEN** category, recipe, search-index, server-log and access-assignment navigation entries are not visible; the product entry is visible (see `admin-dashboard` for the full role matrix)

#### Scenario: Non-admin opens admin-only URL
- **WHEN** an authenticated `region-manager` or `store-manager` opens `/admin/recipes/`, `/admin/categories/`, or `/admin/server-logs/`
- **THEN** the UI does not expose the admin-only management workflow or protected diagnostic data

### Requirement: Store detail is deep-linkable
The Admin Platform SHALL support direct store detail URLs through `/admin/stores/detail/?storeId=<id>` while preserving existing scoped store-detail data rules.

#### Scenario: Store detail opens with store id
- **WHEN** an authenticated user opens `/admin/stores/detail/?storeId=<id>` for a store inside their allowed scope
- **THEN** the UI loads store metadata, assigned beacons, layout versions, and audit history for that store

#### Scenario: Store detail opens without store id
- **WHEN** an authenticated user opens `/admin/stores/detail/` without a `storeId`
- **THEN** the UI shows an explicit empty or selection state instead of failing or redirecting away

#### Scenario: Store detail opens outside scope
- **WHEN** a scoped authenticated user opens `/admin/stores/detail/?storeId=<id>` for a store outside their allowed scope
- **THEN** the UI shows an access denied state and does not render stale protected detail data

### Requirement: German Admin UI copy uses native characters
Visible German Admin Platform UI text SHALL use native German characters such as `ä`, `ö`, `ü`, `Ä`, `Ö`, `Ü`, and `ß` instead of ASCII transliterations where German text is intended.

#### Scenario: German labels are rendered
- **WHEN** Admin Platform pages, the layout editor, or server-log pages render German labels, buttons, empty states, confirmations, and status messages
- **THEN** the visible text uses native German spelling such as `Übersicht`, `prüfen`, `Zurücksetzen`, `Straße`, and `Änderungen`

### Requirement: Admin pages provide explicit page states
Each Admin Platform subpage SHALL provide clear loading, empty, success, error, and access-denied states that are scoped to the current page workflow.

#### Scenario: Page is loading data
- **WHEN** an Admin Platform subpage starts loading protected data
- **THEN** the page shows an explicit loading state for that workflow

#### Scenario: Page has no data
- **WHEN** a list or detail workflow has no records for the current role, scope, or filter
- **THEN** the page shows an explicit empty state with the relevant next action when that action is allowed

#### Scenario: Page receives authorization failure
- **WHEN** a protected request on an Admin Platform subpage returns `401` or `403`
- **THEN** the page redirects to login or shows an access-denied state without rendering stale protected data

### Requirement: Admin editor is visually distinct and workflow-focused
The layout editor SHALL remain a protected Admin Platform workflow while using a visually distinct editor interface that does not resemble the previous dashboard layout.

#### Scenario: User opens layout editor
- **WHEN** an authenticated user opens `/admin/editor/` with or without a `storeId`
- **THEN** the editor shows a focused layout-editing workspace with improved controls, native German copy, and preserved legacy/global versus store-specific behavior

#### Scenario: User returns from store editor
- **WHEN** a user opens the editor with `storeId=<id>` and follows the back link
- **THEN** the user is returned to `/admin/stores/detail/?storeId=<id>`

### Requirement: Admin Platform presents a task-focused operations shell
The Admin Platform SHALL present a consistent operations shell with persistent navigation, page title, breadcrumbs or equivalent location context, current user identity, role/scope display, logout, and page-scoped primary actions.

#### Scenario: Staff navigates the redesigned platform
- **WHEN** an authenticated staff user opens any redesigned Admin Platform page under `/admin/`
- **THEN** the UI shows where the user is, which role/scope is active, which top-level page is selected, and which primary action is available for that page

#### Scenario: Scoped staff opens a page
- **WHEN** a `region-manager` or `store-manager` opens the redesigned Admin Platform
- **THEN** navigation, actions, links, and empty states reflect the user's allowed scope without exposing admin-only workflows

### Requirement: Admin Platform uses page-specific information architecture
The Admin Platform SHALL use explicit pages and page-specific data loading for dashboard, regions, stores, store detail, beacons, products, recipes, server logs, and the layout editor instead of duplicating one full management surface behind route-specific visibility toggles.

#### Scenario: Staff opens a management page directly
- **WHEN** an authenticated staff user opens `/admin/stores/`, `/admin/beacons/`, `/admin/products/`, `/admin/recipes/`, or another redesigned admin page directly
- **THEN** only that page's shell, data dependencies, controls, loading states, and error states are initialized

#### Scenario: Page modules are inspected
- **WHEN** a developer reviews the redesigned Admin Platform frontend
- **THEN** page modules, shared shell utilities, API clients, component primitives, and workflow-specific code are separated enough that unrelated workflows do not require editing one monolithic script

### Requirement: Dashboard provides an operational overview
The redesigned dashboard SHALL provide a concise operational overview with role-scoped KPIs, relevant setup warnings, recent audit events, and quick actions rather than acting as a management onepager.

#### Scenario: Admin opens dashboard
- **WHEN** an `admin` opens `/admin/`
- **THEN** the dashboard shows high-signal counts and recent operational activity with links to the relevant management pages

#### Scenario: Store manager opens dashboard
- **WHEN** a `store-manager` opens `/admin/`
- **THEN** the dashboard summarizes only the assigned store context and offers next actions allowed for that store

### Requirement: Store management separates list, detail, and edit workflows
The redesigned Store Management UI SHALL separate store listing, store detail, store creation/editing, layout versions, beacon assignments, and audit history into clear page sections or tabs with explicit navigation between them.

#### Scenario: Staff reviews stores
- **WHEN** staff opens the store list
- **THEN** stores can be searched, filtered, sorted, paginated where applicable, and opened into a detail view without mixing the create/edit form into the default list scanning area

#### Scenario: Staff edits store data
- **WHEN** staff creates or edits a store
- **THEN** the form is grouped into meaningful sections or steps for identity, region, address, coordinates, notes, and review/confirmation

#### Scenario: Staff opens store detail
- **WHEN** staff opens `/admin/stores/detail/?storeId=<id>`
- **THEN** the detail view shows store metadata, active beacon assignments, layout versions, audit history, and context-aware links to the layout editor

### Requirement: Beacon management supports assignment workflows
The redesigned Beacon Management UI SHALL make free, assigned, archived, invalid, and ambiguous beacon states explicit and SHALL guide assignment, release, and archive actions through store-aware workflows.

#### Scenario: Staff assigns a beacon
- **WHEN** staff starts a beacon assignment
- **THEN** the UI shows eligible target stores, current assignment state, validation feedback, and a confirmation step before mutating the assignment

#### Scenario: Beacon identity is invalid
- **WHEN** staff enters a beacon UUID, major, or minor combination that fails current backend validation rules
- **THEN** the UI presents inline validation and does not allow the user to mistake the beacon as assignable

### Requirement: Product and recipe admin workflows are structured
The redesigned Admin Platform SHALL provide structured product, category, import, recipe, ingredient, step, tag, product-mapping, preview, publish, deactivate, and archive workflows where those features exist for the current role.

#### Scenario: Admin manages products
- **WHEN** an `admin` opens product management
- **THEN** the UI provides product search/filter/sort, create/edit/detail actions, layout-code readiness feedback, destructive-action confirmation, and clear success/error states

#### Scenario: Admin imports products
- **WHEN** an `admin` imports or bulk-updates product data
- **THEN** the UI guides file selection, parsing/review, validation, conflict handling, submit progress, and post-import summary before data is treated as ready

#### Scenario: Admin edits a recipe
- **WHEN** an `admin` edits a recipe
- **THEN** recipe metadata, ingredients, steps, tags, product mappings, preview, and publish readiness are separated into a guided detail workflow

### Requirement: Admin Platform uses a coherent component and state system
The redesigned Admin Platform SHALL define and apply a consistent design system for typography, spacing, color tokens, icons, buttons, inputs, form groups, tables, lists, tabs, dialogs, toasts, empty states, loading states, validation states, error states, and permission states.

#### Scenario: A list has no rows
- **WHEN** a redesigned admin list has no rows because of scope, filters, or missing data
- **THEN** the UI shows an empty state with the reason and the next allowed action instead of a blank region or misleading success state

#### Scenario: A mutation fails
- **WHEN** a redesigned admin mutation returns validation, conflict, authorization, or server failure
- **THEN** the UI shows the failure near the affected workflow and does not keep stale protected data as if the action succeeded

#### Scenario: The viewport is narrow
- **WHEN** staff uses the redesigned Admin Platform on notebook or tablet-sized viewports
- **THEN** navigation, forms, tables, and tool panels remain usable without requiring a hard desktop-only minimum width for ordinary admin pages

### Requirement: Critical admin actions are protected by confirmation and recovery cues
The redesigned Admin Platform SHALL distinguish reversible edits from critical actions such as archive, release, delete, publish, deactivate, import, index reset, and layout publish, and SHALL provide confirmation, validation, and post-action feedback appropriate to the action risk.

#### Scenario: Staff archives a managed record
- **WHEN** staff activates an archive action for a region, store, beacon, product, or recipe where supported
- **THEN** the UI states the effect of the action, asks for confirmation, submits through the existing protected API, and shows the resulting state after the backend confirms it

#### Scenario: Staff cancels a critical action
- **WHEN** staff cancels a critical action confirmation
- **THEN** no mutation request is sent and the user returns to the prior workflow context

### Requirement: Admin recipe management is protected
The Admin Platform SHALL expose recipe management only to authenticated users with sufficient recipe administration permissions and SHALL keep mobile recipe read routes separate from protected admin mutation routes.

#### Scenario: Admin opens recipe management
- **GIVEN** an authenticated `admin` with an active Indooro assignment opens the Admin Platform
- **WHEN** role-aware UI state is applied
- **THEN** recipe management navigation and mutation controls are available

#### Scenario: Anonymous user requests recipe admin API
- **GIVEN** recipe admin APIs exist under `/api/admin/recipes`
- **WHEN** an anonymous user requests a protected recipe admin route
- **THEN** the system rejects the request without exposing protected recipe management data

#### Scenario: Non-admin opens Admin Platform
- **GIVEN** an authenticated `region-manager` or `store-manager` opens the Admin Platform in the MVP
- **WHEN** role-aware UI state is applied
- **THEN** recipe mutation controls are hidden unless a future change defines scoped recipe permissions

### Requirement: Admins can maintain recipe content
The Admin Platform SHALL let authorized admins create, edit, list, preview, publish, deactivate, and archive recipes with ingredients, ordered steps, tags, portions, times, and optional image metadata.

#### Scenario: Admin creates recipe
- **GIVEN** an authorized admin enters valid recipe metadata, at least one ingredient, and at least one step
- **WHEN** the admin saves the recipe
- **THEN** the backend persists the recipe as a draft or published record according to the requested status

#### Scenario: Required content is missing
- **GIVEN** an authorized admin submits a recipe without a title, ingredient, or step
- **WHEN** the backend validates the request
- **THEN** it rejects the mutation and keeps existing recipe data unchanged

#### Scenario: Admin deactivates recipe
- **GIVEN** a recipe is published
- **WHEN** an authorized admin deactivates or archives it
- **THEN** the recipe is excluded from anonymous mobile recipe list/search/detail routes

### Requirement: Admins can maintain recipe tags and categories
The Admin Platform SHALL let authorized admins manage recipe tags/categories and assign them to recipes for mobile display and filtering.

#### Scenario: Tag is assigned to recipe
- **GIVEN** an authorized admin edits a recipe
- **WHEN** the admin selects an existing tag
- **THEN** the recipe detail and mobile summary can include that tag

#### Scenario: Duplicate tag code is submitted
- **GIVEN** a tag code already exists
- **WHEN** an admin submits another tag with that code
- **THEN** the backend rejects the duplicate tag identity

### Requirement: Admins can manage ingredient product mappings
The Admin Platform SHALL let authorized admins map recipe ingredients to catalog products, review mapping status, select among multiple candidates, and manually confirm mappings.

#### Scenario: Admin maps ingredient to product
- **GIVEN** an ingredient has no confirmed mapping
- **WHEN** an admin searches catalog products and chooses one product for the ingredient
- **THEN** the backend stores an active mapping with product id, product snapshot fields, mapping type, confidence, manual confirmation state, and optional store scope

#### Scenario: Multiple mapping candidates exist
- **GIVEN** an ingredient such as milk has multiple candidate products
- **WHEN** the admin reviews mapping suggestions
- **THEN** the UI presents candidates for manual selection instead of auto-publishing an ambiguous mapping

#### Scenario: Product has no layout position
- **GIVEN** an admin maps an ingredient to a product without a usable layout code
- **WHEN** the mapping is saved or previewed
- **THEN** the Admin Platform marks the mapping as non-routable or incomplete so the admin can correct it

### Requirement: Mapping suggestions are reviewable and bounded
The backend SHALL provide mapping suggestions based on product search, category hints, normalized ingredient names, and optional synonyms, but SHALL require explicit status and confidence in suggestion responses.

#### Scenario: Suggestion endpoint is called
- **GIVEN** an authorized admin requests suggestions for an ingredient
- **WHEN** the backend searches catalog products
- **THEN** the response returns a bounded candidate list with product fields, confidence, reason, and store context where supplied

#### Scenario: No suggestion is safe
- **GIVEN** the backend cannot find a confident product candidate
- **WHEN** suggestions are requested
- **THEN** the response is empty or marked low-confidence and no mapping is created automatically

### Requirement: Admin preview exposes recipe mobile readiness
The Admin Platform SHALL provide a preview or readiness state that shows whether a recipe is publishable and which ingredients are mapped, ambiguous, unmapped, unavailable in a selected store, or mapped to products without layout positions.

#### Scenario: Admin previews recipe
- **GIVEN** a recipe has mixed mapping states
- **WHEN** the admin opens the recipe preview
- **THEN** the UI shows the mobile-facing recipe content and ingredient mapping readiness before publish

#### Scenario: Publish validation fails
- **GIVEN** a recipe has invalid core content
- **WHEN** an admin attempts to publish it
- **THEN** the backend rejects publish and returns validation details that the Admin UI can show without consuming the response body multiple times

### Requirement: Admin Recipe Mapping uses searchable product controls
The Admin Platform recipe mapping workflow SHALL provide a searchable product selection control for ingredient mappings and SHALL prevent saving arbitrary product names as mappings.

#### Scenario: Recipe mapping drawer opens
- **WHEN** an authenticated admin opens the recipe ingredient mapping drawer
- **THEN** each ingredient mapping panel exposes a product search/selection control instead of requiring manual product text entry

#### Scenario: Admin saves without selected product
- **WHEN** an admin types search text but has not selected a product result
- **THEN** the UI does not submit a mapping confirmation

#### Scenario: Existing mapping has product data
- **WHEN** an ingredient already has an active mapping
- **THEN** the mapping panel shows the confirmed product identity and allows the admin to search for a replacement or archive the mapping through existing mapping lifecycle behavior

### Requirement: Admin search index page manages reindex and activation
The Admin Platform SHALL provide an admin-only page "Suchindex" at `/admin/next/search-index/` that shows the alias, the version indices with their document counts and whether each carries the alias, and the source index with its count. It SHALL offer "Reindex starten", which shows the source and target counts returned by the server, and "Aktivieren" for every version that does not carry the alias, which SHALL ask for confirmation naming the alias, the version and both counts before the request is sent. The page SHALL NOT send `force=true`. A count that could not be read SHALL be shown as unreadable and SHALL NOT be shown as `0` or as equal to the source. Region managers and store managers SHALL see no navigation entry, SHALL receive "Zugriff verweigert" on a direct link and SHALL cause no request to the index endpoints.

#### Scenario: Confirmation before activation
- **GIVEN** the alias points to `products_v1` and `products_v2` exists
- **WHEN** the admin selects "Aktivieren" for `products_v2` and dismisses the dialog
- **THEN** no activation request is sent and the alias stays on `products_v1`

#### Scenario: Count mismatch on activation
- **WHEN** the server answers the activation with `409`
- **THEN** the page shows the server message with both counts and keeps the alias as it is

#### Scenario: Unreadable count
- **GIVEN** the overview reports `docCount: null` for a version
- **WHEN** the page renders
- **THEN** it shows "nicht lesbar" and "nicht vergleichbar" for that version

### Requirement: Direct navigation after create
The admin web SHALL navigate to the most useful target after a successful create and SHALL NOT show an intermediate confirmation page.

#### Scenario: Store anlegen
- **WHEN** an admin submits the "Store anlegen" form successfully
- **THEN** the browser shows the detail page of the new store with its setup checklist
- **AND** a success notice is shown on that page

### Requirement: Tables fit or scroll inside their container
Every admin table SHALL fit the content column or scroll horizontally only inside its own container with a visible scroll affordance; no table SHALL be cut off and the page SHALL NOT scroll horizontally at 1280 px and 1440 px viewport width.

#### Scenario: Beacons table at 1280 px
- **WHEN** an admin opens the beacons page at 1280x800
- **THEN** all columns are readable or reachable inside the table container
- **AND** the document has no horizontal scroll

### Requirement: Layout editor fits the viewport
The layout editor SHALL fill the viewport below the app header; canvas and side panels SHALL scroll internally and the document SHALL NOT scroll.

#### Scenario: Editor at 1440x900
- **WHEN** an admin opens the layout editor at 1440x900 or 1280x800
- **THEN** `document.scrollingElement.scrollHeight` equals the viewport height
- **AND** all editor tools are visible without page scrolling

### Requirement: Consistent page states and copy
Every admin data page SHALL show a loading state, an empty state and an error state with a retry action, SHALL use German UI copy and SHALL use consistent button labels and order.

#### Scenario: Empty list
- **WHEN** a list page loads with zero items
- **THEN** the page shows a German empty-state text and the primary create action

### Requirement: Admin UI visual regressions fail CI
The `admin-ui` browser suite SHALL compare representative dashboard, management list, form/dialog and layout editor screenshots using Playwright `toHaveScreenshot` at viewport widths 390, 768 and 1440 px. It SHALL use fixed fixture data, `reducedMotion: "reduce"`, `animations: "disabled"`, stable readiness checks and masks for volatile dates, identifiers and nondeterministic maps/canvas. Each comparison SHALL use `maxDiffPixelRatio` at most 0.01. CI SHALL run on `ubuntu-24.04` with platform-specific Linux baselines, upload expected/actual/diff diagnostics on failure and fail on missing baselines or excessive differences during normal comparison.

#### Scenario: Admin layout regresses
- **GIVEN** reviewed Linux baselines exist for all three widths
- **WHEN** a pull request changes an unmasked admin layout beyond the configured threshold at any width
- **THEN** the visual CI job fails and publishes comparison diagnostics identifying that view and viewport

#### Scenario: Admin baselines are bootstrapped
- **GIVEN** the first implementation push lacks Linux baselines and the developer has no Docker on the Mac
- **WHEN** the explicit bootstrap run uses `--update-snapshots=missing` on `ubuntu-24.04`
- **THEN** CI uploads the snapshot folder for download with `gh run download`, review and commit
- **AND** a subsequent push runs strict comparison without snapshot updates before the package is accepted

### Requirement: Admin UI accessibility violations fail CI
The `admin-ui` suite SHALL run `@axe-core/playwright` scans with tags `wcag2a`, `wcag2aa`, `wcag21a` and `wcag21aa` on representative dashboard, list, form/dialog and editor states at 390, 768 and 1440 px. Any serious or critical violation SHALL fail CI. Reports SHALL retain rule identifiers, impact, affected nodes and remediation help. Tests SHALL use isolated role/scope fixtures without weakening runtime authentication or existing authorization tests.

#### Scenario: Dialog has a serious accessibility issue
- **GIVEN** an admin fixture has opened a management dialog
- **WHEN** the WCAG-tagged axe scan reports a serious or critical violation
- **THEN** the accessibility job fails and its report identifies the rule and affected nodes

#### Scenario: Lower-impact finding remains visible
- **WHEN** a scan reports only moderate or minor violations
- **THEN** those findings remain in the report and do not fail the serious/critical severity gate

### Requirement: Rebuilt staff workflows preserve capability parity
The rebuilt Admin Platform SHALL make existing authorized region, store, beacon, product, recipe, layout, audit, and diagnostics actions reachable through focused workflows before the corresponding old page is retired.

#### Scenario: A route is cut over
- **WHEN** a rebuilt admin route replaces its old page
- **THEN** a recorded parity check covers every existing authorized action on that route, direct navigation, and the relevant loading, empty, success, validation, conflict, and access-denied states

#### Scenario: Scoped user enters an admin-only route
- **WHEN** a region manager or store manager directly opens an admin-only recipe, category, index, or diagnostics workflow
- **THEN** the page exposes no protected data or mutation controls and the backend rejects unauthorized API calls

#### Scenario: Scoped user opens a foreign store detail or editor link
- **WHEN** a manager directly opens a store detail or store layout editor outside their assigned scope
- **THEN** the backend rejects the data requests and the page presents an access-denied state without exposing the foreign store or layout

### Requirement: Staff can finish workflows in context
The rebuilt Admin Platform SHALL return users to a relevant list or detail context after a successful create, assignment, release, publish, archive, or delete action and SHALL show the confirmed resulting state.

#### Scenario: Beacon is assigned from a store
- **WHEN** staff assigns an eligible beacon from an in-scope store detail page and the backend confirms the assignment
- **THEN** the store detail shows the active assignment and offers the next available store action

#### Scenario: Beacon target is beyond the first store page
- **GIVEN** an authorized user can access more than 100 active stores
- **WHEN** they select a beacon assignment target beyond the first page
- **THEN** the target remains reachable and the confirmed assignment identifies the correct store

#### Scenario: Recipe edit fails
- **WHEN** a recipe edit fails after the user changes metadata, tags, ingredients, or steps
- **THEN** the UI does not claim success, identifies the failed stage, reloads authoritative detail where needed, and preserves the user's unsaved input for correction

### Requirement: Store detail page guides the operator through store setup
The store detail page SHALL show a section "Einrichtung" with these steps in this order: store created, layout active, shelves labelled, beacons registered and placed, assortment imported, search finds the store's products, readiness without blocking findings. Each step SHALL have exactly one status of done, open, problem or unknown. The status SHALL be derived only from existing read endpoints (store, readiness report, current mobile layout, products and product search by store code). A step whose source did not load SHALL be unknown and SHALL NOT be done. Every step that is not done SHALL link to the page where it is fixed; a link to an admin-only page SHALL NOT be shown to other roles, who SHALL see a hint instead. The section SHALL link to the operator guide `MARKT_EINRICHTEN.md`.

#### Scenario: New store
- **GIVEN** an active store without layout, beacons or products
- **WHEN** the operator opens the store detail page
- **THEN** only "Markt angelegt" is done, the other steps are open, and the summary names the layout as the next step with a link to the editor

#### Scenario: Beacon inconsistency
- **GIVEN** a readiness report with a blocking beacon finding (all-zero UUID, missing major/minor, duplicate or mismatching identity, or a layout beacon that is not registered)
- **WHEN** the section is shown
- **THEN** the beacon step and the readiness step are problems and the beacon step links to the beacons page

#### Scenario: Empty catalog
- **GIVEN** a store with an active layout and no product whose store code equals the store's code
- **WHEN** the section is shown
- **THEN** the assortment step is open (or a problem when only products without a market exist) with a link to the CSV import, and the search step is open and waits for it

#### Scenario: A source fails to load
- **WHEN** the readiness request fails
- **THEN** the steps that need it are shown as "Nicht prüfbar" and the rest of the page keeps working

### Requirement: New stores stay out of the customer market list until an admin releases them
A store created through the admin API SHALL be unreleased. `GET /api/mobile/stores` SHALL list only stores that are active and released; its response shape SHALL NOT change. Stores that existed before the release gate SHALL stay released. Only an administrator SHALL release a store (`PATCH /api/stores/{storeId}/release`) or withdraw its release (`PATCH /api/stores/{storeId}/withdraw`); both SHALL be idempotent and SHALL write an audit entry when the state changes. Releasing an archived store SHALL fail with 409. The store detail page SHALL show the release state and offer both actions to administrators only. The release SHALL NOT depend on the readiness verdict.

> **Status 2026-12-12 — OPEN DECISION:** this requirement covers only the store list. The backend serves the layout, the lookup by beacon, the offline package and the route order of an unreleased store to anonymous callers (`MobileStoreService`, `OfflinePackageService`); only the store list and mobile offers filter on `released`. The team must decide whether release shall gate every anonymous store-scoped read. Tracked: KI-03.

#### Scenario: New store is hidden
- **GIVEN** an administrator creates a store
- **WHEN** a customer loads `GET /api/mobile/stores`
- **THEN** the new store is not in the list

#### Scenario: Release and withdraw
- **GIVEN** an unreleased active store
- **WHEN** an administrator releases it
- **THEN** it appears in `GET /api/mobile/stores`, and after a withdraw it is gone again

#### Scenario: Other roles
- **WHEN** a region manager or store manager calls release or withdraw
- **THEN** the server answers 403 and the store page shows no button

### Requirement: Scoped audit event listing with filters and stable paging
`GET /api/admin/audit-events` SHALL accept the optional query parameters `storeId`, `regionId`, `entityType`, `action`, `actor` (case-insensitive prefix of the actor label, at most 120 characters), `from` (inclusive), `to` (exclusive), `limit` (default 25, 1 to 100) and `cursor`. It SHALL return `entries` ordered by `createdAt` descending, then `id` descending, and `nextCursor` (null on the last page); a page SHALL continue exactly after the last entry of the previous page even when new entries were written meanwhile. The scope SHALL come from the caller's role: `admin` unrestricted, `region-manager` limited to the own region, `store-manager` limited to the own store. A `storeId` or `regionId` outside the caller's scope SHALL answer 403. Entries without store and region and entries of entity type `USER_ACCESS` SHALL be returned to `admin` only. `from` not before `to`, an unknown limit, an entity type longer than 40 characters or a malformed `cursor` SHALL answer 400. The list SHALL NOT contain the actor's Keycloak subject or the before/after snapshots.

#### Scenario: Store manager sees only the own store
- **GIVEN** audit entries for store A and store B and a `store-manager` of store A
- **WHEN** the store manager requests `/api/admin/audit-events`
- **THEN** only entries with `storeId` A are returned, and a request with `storeId` B answers 403

#### Scenario: Region manager sees the region, not global entries
- **GIVEN** entries for two stores of region R, one store of region S, and a category entry without scope
- **WHEN** the `region-manager` of R requests the list
- **THEN** the entries of both stores of R are returned and no other entry

#### Scenario: Paging with new writes in between
- **GIVEN** 30 entries and `limit=10`
- **WHEN** the client reads page one, a new entry is written, and the client then requests page two with the returned `nextCursor`
- **THEN** page two contains entries 11 to 20 of the original order, none twice and none skipped, and the last page has `nextCursor` null

#### Scenario: Filters combine
- **GIVEN** entries of several entity types, actions and actors
- **WHEN** the request has `entityType=LAYOUT`, `action=ACTIVATE` and `actor=ma`
- **THEN** only entries matching all three are returned

#### Scenario: Invalid input
- **WHEN** `from` is after `to`, or `cursor` is not a cursor returned earlier
- **THEN** the system answers 400 and returns no entries

### Requirement: Audit event detail with bounded snapshots
`GET /api/admin/audit-events/{id}` SHALL return the entry with `before` and `after` snapshots. A snapshot whose serialised JSON exceeds 64 KiB SHALL be returned as null with `beforeTruncated` or `afterTruncated` set to true. `actorSubject` SHALL be returned to `admin` users only. An unknown id and an id outside the caller's scope SHALL both answer 404.

#### Scenario: Large layout snapshot
- **GIVEN** an audit entry whose `after` snapshot is larger than 64 KiB
- **WHEN** an administrator opens its detail
- **THEN** `after` is null, `afterTruncated` is true and the other fields are present

#### Scenario: Entry of another store
- **GIVEN** an entry of store B and a `store-manager` of store A
- **WHEN** the store manager requests its detail
- **THEN** the system answers 404

### Requirement: Store audit history covers all changes of the store
`GET /api/stores/{storeId}/audit` SHALL return, for a user with access to the store, the newest 200 audit entries whose store is that store (store, beacon assignment, layout, underlay and catalogue entries), newest first, in the existing response shape.

#### Scenario: Layout activation in the store history
- **GIVEN** a layout version of store A was activated by a store manager
- **WHEN** a region manager of the store's region opens the store history
- **THEN** the history contains the `LAYOUT` / `ACTIVATE` entry with the manager's label

### Requirement: Audit page in the Admin UI
The Admin UI SHALL provide the page "Änderungsprotokoll" under `/admin/next/audit/` (no legacy page and no `/admin/audit/` redirect exist) for the roles `admin`, `region-manager` and `store-manager`. It SHALL offer the filters of the listing API, SHALL load further pages on request, SHALL show before and after snapshots of a selected entry as escaped text with a notice when a snapshot was truncated, and SHALL show an empty state, a loading state and an error state with retry. The store detail history SHALL link to the page with the store filter set.

#### Scenario: Filter and open an entry
- **GIVEN** a store manager opens the audit page
- **WHEN** the manager selects entity type `BEACON` and opens an entry
- **THEN** the table shows only beacon entries of the manager's store and the detail panel shows the escaped before and after text

#### Scenario: Failure
- **GIVEN** the audit API answers 500
- **WHEN** the page loads
- **THEN** an error message with a retry button is shown and no stale entries are displayed

### Requirement: Beacon inventory import validates all rows before creating any beacon
The system SHALL provide an admin-only operation `POST /api/beacons/inventory-import` that accepts up to 1000 structured rows (`line`, `beaconCode`, `uuid`, `major`, `minor`, `notes`, `txPowerDbm`, `advIntervalMs`) and a `dryRun` flag. The system MUST validate each row with the same identity rules as beacon creation (UUID of 32 hexadecimal characters with optional hyphens, major and minor both set or both empty, values 0 to 65535, beacon code of at most 60 characters unique case-insensitively, identity key unique), MUST classify each row as `NEW`, `UNCHANGED` or `REJECTED` with a machine-readable code and a German message that names the file line, and MUST report all rows in one response. With `dryRun` true the system SHALL NOT write anything.

#### Scenario: Dry run reports every problem at once
- **GIVEN** a file with one valid row, one row with an invalid UUID and one row whose beacon code already exists
- **WHEN** an admin posts the rows with `dryRun` true
- **THEN** the response lists three rows with the statuses `NEW`, `REJECTED` (`UUID_INVALID`) and `REJECTED` (`CODE_TAKEN`), `applied` is false and no beacon was created

#### Scenario: Rows with different UUIDs and majors are accepted
- **GIVEN** two rows with different UUIDs and different majors and unused codes
- **WHEN** an admin posts them with `dryRun` false
- **THEN** both beacons are created with the identity keys of their own UUID, major and minor and the response lists them in `created`

#### Scenario: Duplicates inside the file are rejected on the later row
- **GIVEN** two rows with the same beacon code differing only in case
- **WHEN** the rows are validated
- **THEN** the first row is `NEW` and the second is `REJECTED` with `CODE_DUPLICATE_IN_FILE` naming the line of the first

### Requirement: Beacon inventory import applies all or nothing and is safe to repeat
When `dryRun` is false the system SHALL create the beacons only if no row is `REJECTED`, in one transaction, and SHALL create nothing otherwise (`applied` false). A row whose beacon code and identity key both equal one existing beacon (active or archived) MUST be `UNCHANGED` and MUST NOT be written or modified. A row whose code or identity key matches an existing beacon in any other way MUST be `REJECTED`.

#### Scenario: One rejected row prevents all writes
- **GIVEN** a file with 5 valid rows and 1 rejected row
- **WHEN** an admin posts it with `dryRun` false
- **THEN** `applied` is false, `created` is empty and the beacon list is unchanged

#### Scenario: Re-importing the same file creates nothing
- **GIVEN** a file that was imported successfully
- **WHEN** the same file is imported again with `dryRun` false
- **THEN** every row is `UNCHANGED`, `applied` is true, `created` is empty and no beacon or audit row is added

#### Scenario: Same code with a different identity is rejected
- **GIVEN** an existing beacon `B-001` with minor 1
- **WHEN** a row has code `b-001` and minor 2
- **THEN** the row is `REJECTED` with `CODE_TAKEN`

### Requirement: Beacon inventory import is restricted and bounded
The system SHALL allow the inventory import (dry run and apply) only for the `admin` role and MUST reject requests from other roles with 403. The system MUST reject a request with more than 1000 rows or no rows with 400, and MUST NOT create beacons through any path other than the registry rules of beacon creation.

#### Scenario: Store manager is refused
- **GIVEN** an authenticated `store-manager`
- **WHEN** the user posts an inventory import with `dryRun` true
- **THEN** the system answers 403 and discloses no beacon data

#### Scenario: Too many rows
- **GIVEN** a request with 1001 rows
- **WHEN** it is posted
- **THEN** the system answers 400 with a German message and creates nothing

### Requirement: Radio values in an inventory are checked and not silently stored
The system SHALL check `txPowerDbm` (integer -40 to 20) and `advIntervalMs` (integer 20 to 10240) when present and MUST report a value outside its range as `RADIO_OUT_OF_RANGE`. While the beacon registry has no radio fields, the system MUST NOT persist these values and MUST add the warning `RADIO_NOT_STORED` to every row that carries one.

#### Scenario: Radio value is echoed as not stored
- **GIVEN** a valid row with `txPowerDbm` -12 and the registry without radio fields
- **WHEN** the row is validated
- **THEN** the row is `NEW` with the warning `RADIO_NOT_STORED` and the created beacon has no TX power

#### Scenario: Radio value out of range
- **GIVEN** a row with `advIntervalMs` 5
- **WHEN** the row is validated
- **THEN** the row is `REJECTED` with `RADIO_OUT_OF_RANGE`

### Requirement: Admin pages have distinct document titles
Every admin route and shell state (loading, forbidden, not found, session expired, profile error) SHALL set a `document.title` of the form `<page> – Indooro Admin` that is unique per route and updates before the page is interactive. The title SHALL come from one pure function that is unit tested against every entry of `staffRoutes` and every sub-page (store creation, store details, readiness, QR anchors).

#### Scenario: Two routes, two titles
- **GIVEN** a signed-in admin
- **WHEN** the stores list and the regions list are opened
- **THEN** the titles are "Stores – Indooro Admin" and "Regionen – Indooro Admin"

#### Scenario: Access denied
- **GIVEN** a store manager opens a route the role may not use
- **WHEN** the page shows "Zugriff verweigert"
- **THEN** the title is "Zugriff verweigert – Indooro Admin"

#### Scenario: New route without a title
- **GIVEN** a route is added to `staffRoutes` without a title entry
- **WHEN** `npm test` runs in `admin-ui`
- **THEN** the title unit test fails and names the route

### Requirement: Form field errors are programmatically tied to their field
When a save of the store creation or store details form returns field errors, each affected input SHALL carry `aria-invalid="true"` and `aria-describedby` pointing at the element that holds its message, and keyboard focus SHALL move to the first invalid field in document order. Fields without an error SHALL carry neither attribute.

#### Scenario: Server rejects a store code
- **GIVEN** the store creation form and a server answer with a field error on `storeCode`
- **WHEN** the save fails
- **THEN** the Store-Code input has `aria-invalid="true"`, its `aria-describedby` target contains the message and the input has focus

#### Scenario: Correct field stays clean
- **GIVEN** the same answer
- **WHEN** the form is shown again
- **THEN** the Name input has no `aria-invalid` and no `aria-describedby`

#### Scenario: No second focus steal
- **GIVEN** the first invalid field has focus and the user moves to another field
- **WHEN** the form re-renders without a new save
- **THEN** focus stays where the user put it

### Requirement: Accessibility scan covers failure states, WCAG 2.2 target size and 320 px reflow
The `a11y` Playwright project SHALL scan the forbidden, session-expired, not-found, loading, list-error and server-validation states with the tags `wcag2a`, `wcag2aa`, `wcag21a`, `wcag21aa` and `wcag22aa`, SHALL check that no non-editor route scrolls horizontally at a viewport width of 320 CSS px, and SHALL fail on any finding that is not listed in `admin-ui/tests/browser/a11y-known.json`. A listed finding that no longer occurs SHALL also fail the run, so the list only shrinks.

#### Scenario: Error state has a serious issue
- **GIVEN** the stores list answers 500 and shows the error state with its retry button
- **WHEN** the scan reports a serious violation not in the known list
- **THEN** the accessibility job fails and names the rule and the affected nodes

#### Scenario: Reflow at 320 px
- **GIVEN** a viewport of 320 x 640
- **WHEN** any non-editor admin route is loaded with fixture data
- **THEN** the document width does not exceed the viewport width

#### Scenario: Known finding fixed
- **GIVEN** `a11y-known.json` lists `target-size` for a route
- **WHEN** the rule no longer reports on that route
- **THEN** the run fails with a message to remove the entry

### Requirement: Work pages show their main content in the first view
At a viewport of 1440 x 900, list pages of the Admin UI SHALL show the filter controls and the first data row without scrolling, and the readiness page SHALL show the verdict and the first finding without scrolling.

#### Scenario: Operator opens the products of a store
- **GIVEN** a store with at least 40 products
- **WHEN** the products page opens at 1440 x 900
- **THEN** the filters and the first product rows are visible and the import area is closed

#### Scenario: Operator opens readiness with a blocking finding
- **GIVEN** a store with a blocking finding
- **WHEN** the readiness page opens at 1440 x 900
- **THEN** the verdict and the first blocking finding are visible

### Requirement: Store detail uses the desktop width
At a viewport width of at least 1100 px the store detail page SHALL place store state and master data beside the work sections, and SHALL limit the embedded change history to five entries with a link to the full history.

#### Scenario: Operator opens a store with a long history
- **GIVEN** a store with more than five audit entries
- **WHEN** the store detail page opens at 1440 x 900
- **THEN** five entries and the link to the full history are shown

#### Scenario: Narrow window
- **WHEN** the same page opens at a width of 768 px
- **THEN** all sections appear in one column without horizontal page scrolling

### Requirement: Table rows offer one primary action and a menu
Product and beacon rows SHALL show one primary action and SHALL offer further actions in a keyboard-accessible menu. Destructive actions SHALL keep their confirmation.

#### Scenario: Operator deletes a product from the menu
- **WHEN** the operator opens the row menu with the keyboard and selects delete
- **THEN** the confirmation appears before any request is sent

### Requirement: Confirmations use one accessible in-page dialog
Every confirmation of a destructive or hard-to-undo action in the Admin UI SHALL use one shared modal dialog, not the browser's native `confirm`. The dialog SHALL show the question as its accessible name, optionally the consequences, a cancel button "Abbrechen" and a confirm button that names the action. Destructive actions SHALL use the danger style and give the first focus to "Abbrechen". Focus SHALL move into the dialog, stay inside it, return to the triggering control when it closes, and Escape SHALL cancel without running the action.

#### Scenario: Operator archives a beacon and cancels with Escape
- **GIVEN** the beacon list with a beacon the operator may archive
- **WHEN** the operator activates "Archivieren" and presses Escape
- **THEN** a dialog named "B-001 archivieren?" had opened with focus on "Abbrechen", no request was sent and focus is back on the "Archivieren" button

#### Scenario: Operator confirms
- **WHEN** the operator activates the confirm button "Archivieren" of that dialog
- **THEN** the dialog closes and the archive request is sent once

### Requirement: Sidebar navigation is grouped
The sidebar SHALL group the entries the signed-in role may open under the labels "Betrieb" (Dashboard, Stores, Beacons), "Katalog" (Produkte, Kategorien, Rezepte, Layout Editor) and "Verwaltung" (Regionen, Zugänge, Änderungsprotokoll, Suchindex, Diagnose). A group without a visible entry SHALL NOT be shown. Keyboard order SHALL follow the visual order, the current page SHALL carry `aria-current="page"` and SHALL be marked by more than colour and without a side stripe.

#### Scenario: Store viewer
- **GIVEN** a user with the role store viewer
- **WHEN** any admin page opens
- **THEN** the sidebar shows "Betrieb" and "Katalog" with their allowed entries and no "Verwaltung" group

### Requirement: Reduced motion removes movement, not feedback
With `prefers-reduced-motion: reduce` the Admin UI SHALL NOT slide, spin or scale elements and SHALL scroll without animation, and SHALL keep short opacity and colour transitions. The loading indicator SHALL still show that work is in progress.

#### Scenario: Reduced motion while loading
- **GIVEN** the operating system asks for reduced motion
- **WHEN** a page is loading
- **THEN** the loading indicator does not rotate and still changes visibly over time

### Requirement: Store detail columns stay balanced for stores with many beacons
At a viewport width of at least 1100 px the store detail page SHALL keep the main column and the side column within 35 % of each other in height for a store with fifteen beacons. A store with more than seven beacons SHALL list its first five beacons and offer an in-place control that shows all of them; the assignment of a free beacon and the release of a beacon SHALL stay available in both states. No information of the page SHALL be removed.

#### Scenario: Store with fifteen beacons
- **GIVEN** a store with fifteen assigned beacons
- **WHEN** the store detail page opens at 1440 x 900
- **THEN** five beacon rows and the control "Alle 15 Beacons anzeigen" are shown, and the set-up status, the customer view and the release button are visible without scrolling

#### Scenario: Operator shows all beacons
- **WHEN** the operator activates "Alle 15 Beacons anzeigen"
- **THEN** all fifteen rows are shown and the control reads "Weniger anzeigen"

### Requirement: The release control warns about blocking readiness findings without blocking the release
While the readiness check of a store reports blocking findings, the store detail page SHALL show "Für Kunden freigeben" as a secondary warning button that stays enabled, SHALL show an inline warning with the number of blocking findings and a link to Pilot-Bereitschaft, and SHALL name the blocking findings in the confirmation. Without blocking findings the button SHALL be the primary action. The release SHALL still NOT depend on the readiness verdict.

#### Scenario: Release with blocking findings
- **GIVEN** an unreleased store whose readiness check reports six blocking findings
- **WHEN** an administrator opens the store detail page
- **THEN** "Für Kunden freigeben" is enabled and not the primary button, the warning names six blocking findings and links to Pilot-Bereitschaft, and the confirmation lists the first blocking findings

#### Scenario: Release without blocking findings
- **GIVEN** an unreleased store whose readiness check reports no blocking findings
- **WHEN** an administrator opens the store detail page
- **THEN** "Für Kunden freigeben" is the primary button and no warning is shown

