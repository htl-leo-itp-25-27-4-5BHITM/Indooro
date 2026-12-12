# admin-dashboard Specification

## Purpose
Defines the cross-cutting contract of the static Admin Platform UI: build-free module structure, role-aware navigation, session bootstrap, readiness dashboard, data tables with filters and sort keys, confirmation of destructive actions, bulk import flows, client-side form validation, recipe workflows, layout editor modes, and the admin-only diagnostics page. Feature details stay in `admin-platform-management` and `store-layout-management`.
## Requirements
### Requirement: Admin navigation is role-aware
The Admin UI SHALL render only navigation entries whose route role list contains one of the current user's roles, and SHALL render an access-denied view when a user opens a route outside the allowed roles. The route role matrix SHALL be: Dashboard, Stores, Beacons, Layout Editor for `admin`, `region-manager`, `store-manager`; Regionen for `admin`, `region-manager`; Produkte, Kategorien, Rezepte, Diagnose for `admin` only. Backend authorization SHALL remain authoritative regardless of the navigation state.

#### Scenario: Store manager opens the admin shell
- **GIVEN** a user with role `store-manager`
- **WHEN** the shell renders
- **THEN** the navigation shows Dashboard, Stores, Beacons, and Layout Editor only

#### Scenario: Store manager opens the products page directly
- **GIVEN** a user with role `store-manager`
- **WHEN** the user navigates to `/admin/products/`
- **THEN** the UI shows the access-denied view and does not request product data

### Requirement: Admin UI bootstraps from the current-user endpoint
Before rendering any route, the Admin UI SHALL request `GET /api/admin/me` with same-origin credentials, SHALL display the username and the role/scope summary from the response, SHALL redirect to `/admin/` when any API call returns 401, and SHALL show the message „Kein Zugriff auf diesen Workflow.“ when an API call returns 403.

#### Scenario: Session is valid
- **GIVEN** a valid OIDC session with an active Indooro access assignment
- **WHEN** the Admin UI starts
- **THEN** the sidebar shows the username and a scope summary such as `store-manager · <store name>`

#### Scenario: Session has expired
- **GIVEN** an expired session
- **WHEN** any admin API call returns 401
- **THEN** the browser navigates to `/admin/`, which triggers the OIDC login

### Requirement: Dashboard shows operational readiness in scope
The dashboard SHALL show the number of regions, stores, free (unassigned, non-archived) beacons, and stores without an active layout within the user's scope, SHALL list setup warnings for missing layouts and free beacons, SHALL show up to eight recent audit events for `admin` users, and SHALL offer quick actions to stores, beacons, and (for `admin`) products and recipes.

#### Scenario: Admin opens the dashboard
- **GIVEN** an `admin` user
- **WHEN** the dashboard renders
- **THEN** it shows the four readiness metrics, the setup warnings, and the latest audit events

#### Scenario: Region manager opens the dashboard
- **GIVEN** a `region-manager` user
- **WHEN** the dashboard renders
- **THEN** it does not request `/api/admin/logs` and shows no audit event panel content

### Requirement: Admin data tables expose defined columns, filters, and sort keys
The Admin UI SHALL provide the following tables with the listed columns, filters, and sort keys:
- Regionen: Code, Name, Status, Aktionen; text search on name/code.
- Stores: Store, Region, Ort, Beacons, Layout, Aktionen; text search on name/storeCode/city/region name; filters Region and Layout (Aktiv/Fehlt); sort by Name, Code, Stadt; 25 rows per page.
- Beacons: Beacon, Identität, Status, Store, Aktionen; text search on beaconCode/uuid/identityKey/store name; filter Status (Frei, Zugewiesen, Archiviert); sort by Code, UUID, Store.
- Produkte: ID, Produkt, Preis, Layout, Store, Readiness, Aktionen; text search on id/name/layoutCode/storeCode; filter Readiness (Routbar, Nicht routbar); sort by Name, ID, Layout-Code; 30 rows per page.
- Kategorien: Code, Name, Aktionen.
- Rezepte: Rezept, Status, Mapping, Tags, Aktionen; text search on title/slug/status; filter Status (Draft, Published, Archived); sort by Titel, Status, Publiziert.
Every dynamic cell value SHALL be HTML-escaped before insertion.

#### Scenario: Stores are filtered by text
- **GIVEN** the Stores table is loaded
- **WHEN** the user types „Leonding“ into the search field
- **THEN** only rows whose name, store code, city, or region name contain the text case-insensitively remain

#### Scenario: A store name contains markup
- **GIVEN** a store named `<b>Test</b>`
- **WHEN** the Stores table renders
- **THEN** the name is displayed as literal text and no element is created from it

### Requirement: Destructive admin actions require confirmation
The Admin UI SHALL ask for explicit confirmation in a dialog before archiving regions, stores, beacons, or recipes, releasing beacons, publishing or deactivating recipes, and deleting products, and SHALL refresh the affected view after the action completes.

#### Scenario: Admin archives a beacon
- **GIVEN** the Beacons table shows beacon `B-001`
- **WHEN** the admin clicks „Archivieren“
- **THEN** a dialog asks „B-001 archivieren?“ and the archive request is sent only after „Bestaetigen“

#### Scenario: Admin cancels a deletion
- **GIVEN** the delete dialog for a product is open
- **WHEN** the admin clicks „Abbrechen“
- **THEN** no request is sent and the dialog closes

### Requirement: Admin bulk actions use explicit parse-then-commit flows
The Admin UI SHALL support bulk beacon creation with one shared UUID, one shared major value, and one `beaconCode,minor` pair per line sent to `POST /api/beacons/bulk`, and SHALL support product and category imports from either a JSON array or newline-delimited JSON sent to the category or product bulk endpoints. The UI SHALL parse all input before sending, SHALL abort without sending when parsing fails or no records are found, and SHALL report the number of committed records.

#### Scenario: Beacon bulk input contains an invalid line
- **GIVEN** the bulk drawer contains the line `B-004,abc`
- **WHEN** the admin submits
- **THEN** the UI shows „Bulk-Review fehlgeschlagen“ and sends no request

#### Scenario: Category import succeeds
- **GIVEN** the import drawer contains `[{"categoryCode":310,"categoryName":"Obst & Gemüse"}]`
- **WHEN** the admin submits
- **THEN** the UI sends the array to `POST /api/categories/bulk` and reports one imported record

### Requirement: Admin forms validate before submitting
The Admin UI SHALL validate store forms (region, store code, name, street, zip code, city, and country required; latitude within ±90; longitude within ±180), beacon forms (code and UUID required; UUID made of 8 to 40 hexadecimal or hyphen characters; major and minor not negative; UUID/major/minor unique among loaded beacons), product forms (positive integer id, name, non-negative price, layout code), and recipe forms (slug, title, servings of at least 1; for new recipes at least one ingredient with a selected catalog product and one step) and SHALL show the collected messages without sending a request. The backend SHALL remain the authoritative validator.

#### Scenario: Beacon minor is negative
- **GIVEN** the beacon drawer with minor `-1`
- **WHEN** the user submits
- **THEN** the message „Minor darf nicht negativ sein.“ is shown and no request is sent

#### Scenario: Product price is negative
- **GIVEN** the product drawer with price `-1`
- **WHEN** the user submits
- **THEN** the message „Preis darf nicht negativ sein.“ is shown and no request is sent

### Requirement: Recipe workflows are available to admins
The Admin UI SHALL let `admin` users create recipes with metadata, catalog-backed ingredients, and ordered steps in one request, SHALL confirm the selected product for each new ingredient through the product-mapping endpoint, SHALL provide a mapping drawer that shows each ingredient's mapping status, searches mapping suggestions, and confirms or archives mappings, and SHALL provide publish, deactivate, and archive actions. Detailed backend rules are defined in `admin-platform-management` and, once `add-recipe-shopping-list-integration` is archived, in `recipe-catalog-shopping`.

#### Scenario: Admin creates a recipe
- **GIVEN** a recipe form with slug, title, servings, one ingredient bound to product 101, and one step
- **WHEN** the admin saves
- **THEN** the UI sends `POST /api/admin/recipes` and afterwards `PUT /api/admin/recipes/{recipeId}/ingredients/{ingredientId}/product-mapping` for the ingredient

#### Scenario: Admin opens the mapping drawer
- **GIVEN** a recipe in the list
- **WHEN** the admin clicks „Mapping“
- **THEN** the drawer loads `GET /api/admin/recipes/{recipeId}/mapping-status` and shows one panel per ingredient

### Requirement: Layout editor distinguishes store mode and legacy mode
The layout editor SHALL operate in store mode when the URL contains `storeId`, loading `GET /api/stores/{storeId}/layout/editor-context` and saving to `POST /api/stores/{storeId}/layout/versions`, and SHALL restrict beacon elements to the beacons assigned to that store. Without `storeId`, the editor SHALL operate in legacy mode against `/api/layout/current`. The editor SHALL keep an undo/redo history of at most 50 states and SHALL validate layouts with `validateLayoutDocument`, reporting errors for empty layouts, elements outside the area, beacons without identity, and duplicate beacon placement, and warnings for a missing shop name, missing grid size, missing entrance, shelves or points of interest without category or layout code, and assigned beacons that are not placed. Detailed layout rules are defined in `store-layout-management`.

#### Scenario: Editor opens with a store context
- **GIVEN** `/admin/editor/?storeId=<id>` for a store with two assigned beacons
- **WHEN** the editor loads
- **THEN** the beacon selector offers only those two beacons

#### Scenario: A beacon is placed twice
- **GIVEN** a layout that contains beacon `B-001` at two positions
- **WHEN** the user runs validation
- **THEN** the validation panel shows the error „Beacon B-001 ist mehrfach platziert.“

### Requirement: Diagnostics page is admin-only
The Admin UI SHALL provide the Diagnose page only to `admin` users, SHALL show recent audit events from `GET /api/admin/logs` and up to 30 error log entries from `GET /api/admin/error-logs` with expandable, escaped stack traces, and SHALL offer a manual refresh.

#### Scenario: Admin inspects an error
- **GIVEN** an error log entry with a stack trace
- **WHEN** the admin expands the entry
- **THEN** the stack trace is shown as preformatted, escaped text

#### Scenario: Region manager requests diagnostics
- **GIVEN** a `region-manager` user
- **WHEN** the user opens `/admin/server-logs/`
- **THEN** the UI shows the access-denied view

### Requirement: Admin logout uses the configured OIDC logout path
The Admin UI logout action SHALL navigate to `/admin/logout`, the path configured as `quarkus.oidc.logout.path`, so that the Quarkus session ends and Keycloak logout is triggered.

#### Scenario: Admin logs out
- **GIVEN** an authenticated admin session
- **WHEN** the admin clicks „Logout“
- **THEN** the browser requests `/admin/logout` and a subsequent request to `/admin/` redirects to the Keycloak login

#### Scenario: Logout target is tested
- **GIVEN** the admin smoke tests
- **WHEN** the logout button is clicked
- **THEN** the test observes navigation to `/admin/logout`

### Requirement: Recipe editing preserves unchanged data
Before opening the edit drawer, the Admin UI SHALL load the full recipe with `GET /api/admin/recipes/{recipeId}`, SHALL pre-fill metadata, image fields, tags, ingredients, and steps from it, SHALL send every metadata field including `imageUrl`, `imageAlt`, and the current `tagIds` on save, and SHALL persist added, changed, and removed ingredients and steps through the ingredient and step endpoints.

#### Scenario: Admin edits only the title
- **GIVEN** the seeded recipe „Apfel-Hafer-Crumble“ with image, description, and two tags
- **WHEN** the admin changes the title and saves
- **THEN** the recipe keeps its image, description, and both tags

#### Scenario: Admin removes an ingredient
- **GIVEN** a recipe with three ingredients
- **WHEN** the admin removes the second ingredient in the edit drawer and saves
- **THEN** the UI calls `DELETE /api/admin/recipes/{recipeId}/ingredients/{ingredientId}` and the reloaded recipe has two ingredients

### Requirement: Admin lists page, search, and filter on the server
The Stores, Rezepte, and Produkte pages SHALL request data page by page from the backend with the current search text, filters, page number, and page size, SHALL display the backend `totalElements`, and SHALL apply filters before pagination. The Kategorien page SHALL request at most the backend maximum of 500 categories and SHALL show a notice when the limit is reached.

#### Scenario: More than 20 recipes exist
- **GIVEN** 26 recipes
- **WHEN** the admin opens Rezepte and moves to page 2 with a page size of 20
- **THEN** the page shows recipes 21 to 26 and the total count 26

#### Scenario: Stores are filtered by region
- **GIVEN** 40 stores, 5 of them in region „Oberösterreich“
- **WHEN** the admin selects that region
- **THEN** the UI requests `/api/stores?regionId=<id>&page=0&size=25` and shows 5 stores with total 5

### Requirement: Product readiness accepts the documented layout-code format
The Admin UI SHALL classify a product as routable when its layout code matches `<categoryCode>/<meter>/<level>/<position>` with numeric parts, SHALL flag other non-empty codes as unclear, and SHALL use `310/1/1/1` as the example value in forms, mocks, and tests. Empty numeric form fields SHALL be sent as `null`.

#### Scenario: A standard layout code is shown
- **GIVEN** a product with layout code `310/1/1/1` and store code `SPAR-Leonding-001`
- **WHEN** the product table renders
- **THEN** the readiness badge shows „Routbar“ without problems

#### Scenario: Bulk beacons are created without major
- **GIVEN** the beacon bulk drawer with an empty major field
- **WHEN** the admin submits
- **THEN** the request body contains `"major": null`

### Requirement: Layout version and recipe readiness reflect backend fields
The store detail page SHALL mark a layout version as active when its `status` is `ACTIVE`, and the recipe list SHALL warn „Keine Schritte“ when the summary `stepCount` is 0.

#### Scenario: Store detail shows versions
- **GIVEN** a store with versions 1 (`ARCHIVED`) and 2 (`ACTIVE`)
- **WHEN** the store detail page renders
- **THEN** version 2 carries the badge „Aktiv“ and version 1 does not

#### Scenario: A recipe has no steps
- **GIVEN** a draft recipe with ingredients and `stepCount` 0
- **WHEN** the recipe list renders
- **THEN** the readiness column contains „Keine Schritte“

### Requirement: Admin mutations report failures and prevent double submission
Every Admin UI mutation SHALL disable its submit or confirm button while the request runs, SHALL show a danger toast and an inline message with the backend `error` text on failure, SHALL keep the drawer or dialog open on failure, and SHALL close it only on success. Every drawer form SHALL display its validation messages.

#### Scenario: Archiving fails
- **GIVEN** the backend answers an archive request with 403
- **WHEN** the admin confirms the dialog
- **THEN** the dialog stays open, the button is re-enabled, and the message „Kein Zugriff auf diesen Workflow.“ is shown

#### Scenario: Store form is incomplete
- **GIVEN** the store drawer without a city
- **WHEN** the admin clicks „Speichern“
- **THEN** the message „Stadt ist erforderlich.“ is shown and no request is sent

### Requirement: Admin list input stays responsive
The Admin UI SHALL debounce search input by at least 200 ms, SHALL re-render only the table region while keeping focus and cursor position in the search field, SHALL release action handlers from previous renders, and SHALL change client-side pages without new API requests.

#### Scenario: Admin types a search term
- **GIVEN** the Beacons page
- **WHEN** the admin types „B-00“ quickly
- **THEN** the table updates once after typing pauses and the search field keeps focus with the cursor at the end

#### Scenario: Admin re-renders a page many times
- **GIVEN** the Beacons page has been re-rendered 100 times
- **WHEN** the action registry size is inspected in a test
- **THEN** it contains only the handlers of the current render

### Requirement: Admin dialogs are accessible
Drawers and confirmation dialogs SHALL expose `role="dialog"`, `aria-modal="true"`, and an accessible name, SHALL move focus into the dialog when opened, SHALL return focus to the triggering control when closed, and SHALL close with the Escape key. Filter controls SHALL have programmatically associated labels. Controls without behavior SHALL NOT be rendered.

#### Scenario: Keyboard user opens a drawer
- **GIVEN** focus on „Store anlegen“
- **WHEN** the user presses Enter and then Escape
- **THEN** focus moves into the drawer, the drawer closes on Escape, and focus returns to „Store anlegen“

#### Scenario: Screen reader reads a filter
- **GIVEN** the Stores page
- **WHEN** a screen reader focuses the region filter
- **THEN** it announces the label „Region“

### Requirement: Smoke-test mocks follow the shared contract
The admin smoke server SHALL return payloads that validate against the schemas in `openspec/specs/shared-api/openapi.yaml`, including `PageResponse.content` for paged lists, `LayoutVersionSummary.status`, and layout codes in the documented format.

#### Scenario: A mock payload drifts
- **GIVEN** a mock returns `items` instead of `content` for stores
- **WHEN** the contract check in the admin test suite runs
- **THEN** the check fails and names the offending mock

#### Scenario: Mocks are valid
- **GIVEN** the updated smoke server
- **WHEN** `npm run admin:verify` runs
- **THEN** the contract check and all Playwright tests pass

### Requirement: Layout editor renders untrusted text as text
The layout editor SHALL insert layout element labels, beacon ids, beacon codes, identity keys, store names, store codes, category names, and validation messages into the page only as text (via `textContent` or `escapeHtml`) and SHALL NOT create markup from layout document values. Element ids used in data attributes SHALL be escaped.

#### Scenario: A layout label contains an image tag
- **GIVEN** a stored layout whose shelf label is `<img src=x onerror=alert(1)>`
- **WHEN** an admin opens the layout in the editor
- **THEN** the label is displayed literally and no `img` element or script execution results from it

#### Scenario: A store name contains markup
- **GIVEN** a store named `<b>Filiale</b>`
- **WHEN** the editor shows the store context box
- **THEN** the name is displayed literally

### Requirement: Admin UI works under the Content-Security-Policy
The Admin UI and layout editor SHALL work without inline scripts, `eval`, or third-party script origins so that the backend Content-Security-Policy `script-src 'self'` does not block any admin feature.

#### Scenario: Smoke tests run with CSP
- **GIVEN** the admin smoke server sends the production Content-Security-Policy
- **WHEN** `npm run admin:smoke` runs
- **THEN** all admin route tests pass and the browser console reports no CSP violations

#### Scenario: A developer adds an inline handler
- **GIVEN** a change adds `onclick="..."` to admin markup
- **WHEN** the smoke tests run with CSP
- **THEN** the test for the affected page fails

### Requirement: Admin frontend supports a staged typed rebuild
The Admin Platform SHALL remain available from Quarkus-protected `/admin/*` pages during migration. The replacement SHALL use typed, page-specific modules built into static assets that Quarkus serves without a frontend runtime server in production. A route SHALL switch from the existing static ES-module application to the replacement only after its behavior, direct-link, role, scope, and accessibility checks pass. Until then, existing page entries and their DOM-free `core.js` and `editor-core.js` tests SHALL remain usable.

#### Scenario: A page entry is opened
- **WHEN** an authenticated staff user directly opens an existing or migrated `/admin/*` page
- **THEN** Quarkus serves the selected frontend for that route, the page loads only its required workflow, and the session and backend scope rules remain effective

#### Scenario: Pure logic is changed
- **WHEN** a developer changes validation, formatting, routing, or editor command logic in either frontend during migration
- **THEN** the relevant logic has an automated unit test runnable without a live browser or backend

#### Scenario: Migration parity fails
- **WHEN** a candidate replacement route fails its agreed workflow, direct-link, role, scope, or accessibility check
- **THEN** that route remains on the existing frontend and the failed check is recorded as an open rebuild task

### Requirement: Admin workflows are isolated by route
The replacement Admin Platform SHALL load page-specific data and controls and SHALL not initialize unrelated management workflows when a direct link is opened.

#### Scenario: Store manager opens store detail
- **WHEN** a store manager opens `/admin/stores/detail/?storeId=<assigned-id>` directly
- **THEN** the store detail and shared shell initialize without fetching product, recipe, or diagnostics management data

### Requirement: Admin mutations preserve visible form state on failure
The Admin Platform SHALL prevent duplicate submission, show validation and server errors within the active workflow, and SHALL close or clear the workflow only after a successful mutation response.

#### Scenario: Store save fails validation
- **WHEN** a store form submission receives a validation error
- **THEN** the form retains the entered values, shows the error near the affected fields, and allows a corrected retry

