# backend-core Specification

## Purpose
Defines the cross-cutting contract of the Quarkus backend: modular-monolith structure, PostgreSQL/OpenSearch persistence split, Flyway-only schema evolution, hybrid OIDC authentication, centralized scope decisions, transactional and audited mutations, record lifecycles, the shared error envelope, catalog and upsell data pipelines, environment-based configuration, and the payment non-goal.
## Requirements
### Requirement: Backend is a single Quarkus modular monolith
The backend SHALL be one Quarkus application in `backend/indooro_server` packaged as an uber-jar and SHALL be organized into REST resources (`at.htl.resource`, `at.htl.resource.admin`, `at.htl.resource.mobile`), services (`at.htl.service`, `at.htl.admin.service`), persistence (`at.htl.admin.entity`, `at.htl.admin.repository`, `at.htl.repository`), DTOs (`at.htl.admin.dto`), and configuration (`at.htl.config`). Resources SHALL delegate business rules to services and SHALL NOT access repositories directly, except for OpenSearch catalog utilities that predate this rule.

#### Scenario: A new admin endpoint is added
- **GIVEN** a change adds a region statistics endpoint
- **WHEN** it is implemented
- **THEN** the resource calls a service method and the service performs scope checks and repository access

#### Scenario: The application is packaged
- **GIVEN** the Maven build runs `mvn -B package`
- **WHEN** packaging finishes
- **THEN** `target/*-runner.jar` exists and is the only artifact copied into the container image

### Requirement: Operational data and catalog data use separate stores
The backend SHALL store regions, stores, beacons, beacon assignments, layout versions, user access assignments, recipes and their ingredients, steps, tags, units, ingredient-product mappings, audit logs, error logs, and upsell cache, event, and dismissal records in PostgreSQL, and SHALL store product documents, category documents, and legacy global layouts in OpenSearch indices named by `opensearch.index`, `opensearch.category-index`, and `opensearch.layout-index`. Cross-store references from PostgreSQL to OpenSearch SHALL use the product id and SHALL keep name and layout-code snapshots where the reference must survive catalog changes.

#### Scenario: A recipe ingredient is mapped to a product
- **GIVEN** product 101 exists in OpenSearch
- **WHEN** an admin confirms the mapping
- **THEN** PostgreSQL stores product id 101 together with the product name and layout code snapshots

#### Scenario: A product is deleted from the catalog
- **GIVEN** a mapping references product 101
- **WHEN** product 101 is deleted from OpenSearch
- **THEN** mapping status responses fall back to the stored snapshot instead of failing

### Requirement: Relational schema changes go through Flyway only
The backend SHALL change the PostgreSQL schema only through versioned Flyway migrations in `src/main/resources/db/migration`, SHALL run migrations at start-up, and SHALL start Hibernate with `database.generation=validate`. Existing migration files SHALL NOT be edited after they have been applied in any shared environment.

#### Scenario: A column is added
- **GIVEN** a change needs a new column on `stores`
- **WHEN** the change is implemented
- **THEN** it adds a new file `V<next>__<description>.sql` and updates the entity

#### Scenario: Entity and schema disagree
- **GIVEN** an entity field has no matching column
- **WHEN** the application starts
- **THEN** Hibernate schema validation fails the start-up

### Requirement: Backend authentication uses hybrid Quarkus OIDC
The backend SHALL use `quarkus-oidc` with `application-type=hybrid` against the Keycloak realm `indooro`, SHALL accept a browser session created by the authorization code flow for `/admin` pages and admin APIs, SHALL accept bearer tokens for API clients, SHALL expose logout at `/admin/logout`, and SHALL read the client secret from the environment. Route-level permissions in `application.properties` SHALL declare the public and authenticated path sets; detailed route classification is defined in `admin-authentication` and `shared-api`.

#### Scenario: A browser opens the admin area
- **GIVEN** no session cookie
- **WHEN** the browser requests `/admin/`
- **THEN** the backend redirects to the Keycloak login of realm `indooro`

#### Scenario: An API client sends a bearer token
- **GIVEN** a valid access token with realm role `admin`
- **WHEN** the client calls `GET /api/admin/me` with `Authorization: Bearer <token>`
- **THEN** the backend authenticates the request without a session cookie

### Requirement: Scope decisions are centralized
The backend SHALL combine `@RolesAllowed` on resources with scope checks in `AdminAccessService`, SHALL resolve the current user from the active `user_access_assignments` row matching the token subject, SHALL reject the request when the Keycloak role differs from the assignment role, and SHALL NOT implement region or store scope checks outside `AdminAccessService`. Role semantics are defined in `admin-role-access-control`.

> **Status 2026-12-12 — PARTLY MET:** `AuditEventService` (`list`, `visibleTo`) and `BeaconAdminService` (`isVisibleInScope`) branch on role and assigned region or store themselves instead of calling an `AdminAccessService` method. Both apply the same rules as `AdminAccessService`, but a scope change must be made in three places. Tracked: none.

#### Scenario: Role and assignment disagree
- **GIVEN** a token with role `admin` and an active assignment with role `store-manager`
- **WHEN** the user calls any protected admin API
- **THEN** the backend responds 403

#### Scenario: A new scoped mutation is added
- **GIVEN** a change adds a store-level mutation
- **WHEN** it is implemented
- **THEN** the service calls an `AdminAccessService` method before loading or changing data

### Requirement: Admin mutations are transactional and audited
Every mutation of regions, stores, beacons, beacon assignments, layout versions, recipes, recipe ingredients, recipe steps, and ingredient-product mappings SHALL run in a transaction and SHALL write an `audit_logs` row with entity type, entity id, action, German summary, and JSON snapshots of the state before and after the mutation where applicable. Every audit row that belongs to a store or region SHALL also carry that `store_id` and `region_id` (the region the store belonged to when the row was written); rows of global entities (categories, recipes, recipe tags, access assignments, the search index, the legacy layout) SHALL carry neither. Audit rows SHALL be readable by `admin` users without restriction, by `region-manager` users for rows of their region, and by `store-manager` users for rows of their store; rows without scope and rows of entity type `USER_ACCESS` SHALL be readable by `admin` users only. Store audit history SHALL list every row whose `store_id` is that store, for users with access to that store.

#### Scenario: A store is updated
- **GIVEN** a region manager updates a store in the assigned region
- **WHEN** the transaction commits
- **THEN** an audit row with entity type `STORE`, action `UPDATE`, before/after snapshots, that store's `store_id` and its `region_id` exists

#### Scenario: A mutation fails validation
- **GIVEN** a store update with a duplicate store code
- **WHEN** the service rejects it with 409
- **THEN** no store change and no audit row are committed

#### Scenario: A beacon assignment appears in the store history
- **GIVEN** an administrator assigns a beacon to store A
- **WHEN** a user with access to store A reads the store audit history
- **THEN** the history contains an entry of entity type `BEACON`, action `ASSIGN`, with the acting user

### Requirement: Records follow explicit lifecycles
The backend SHALL archive instead of deleting regions, stores, beacons, recipe tags, and ingredient-product mappings (`ACTIVE` → `ARCHIVED`), SHALL manage recipes as `DRAFT` → `PUBLISHED` → `DRAFT` or `ARCHIVED`, SHALL manage layout versions as `DRAFT` or `ACTIVE` → `ARCHIVED` with at most one `ACTIVE` version per store, SHALL release active beacon assignments when a store or beacon is archived, and SHALL physically delete only products (OpenSearch documents), recipe ingredients, recipe steps, and recipe tag assignments.

> **Status 2026-12-12 — PARTLY MET:** archiving a region (`RegionAdminService.archiveRegion`) only sets the region status and writes the audit row. Its stores, their beacon assignments and the access assignments that reference the region or its stores stay `ACTIVE`, and stores can still be created in an archived region. Archived stores can still be updated. Tracked: none.

#### Scenario: A store is archived
- **GIVEN** a store with two active beacon assignments
- **WHEN** the store is archived
- **THEN** the store status is `ARCHIVED`, `archived_at` is set, and both assignments are inactive with `released_at` set

#### Scenario: A layout version is activated
- **GIVEN** a store with active version 3 and draft version 4
- **WHEN** version 4 is activated
- **THEN** version 3 becomes `ARCHIVED` and version 4 becomes `ACTIVE`

### Requirement: Mapped API errors use one envelope and are recorded
The backend SHALL map `WebApplicationException` to the HTTP status it carries, a unique-constraint violation (SQLState 23505 anywhere in the cause chain) to 409 with code `DUPLICATE`, Bean Validation failures of the request to 400 with code `VALIDATION_FAILED`, and any other throwable to 500. It SHALL return the JSON body `ApiErrorResponse` with `status`, `error`, `method`, `path` and `timestamp`, the RFC 9457 members `type` (`about:blank`), `title` (fixed German text per status), `detail` (equal to `error`) and `instance` (equal to `path`), the stable machine code `code` (the append-only enum `ApiErrorCode`), `correlationId` for 5xx only, and `violations` (`field`, `message`, at most 100, sorted) for `VALIDATION_FAILED` only. The content type SHALL be `application/problem+json` when the request lists it in `Accept` and `application/json` otherwise. Which errors are written to `error_logs` is defined by the requirement "Error persistence is bounded". A failure while recording an error SHALL NOT change the returned status or body.

#### Scenario: An unknown store is requested
- **GIVEN** no store with the requested id exists
- **WHEN** an admin calls `GET /api/stores/{storeId}`
- **THEN** the response is 404 with `{"status":404,"error":"Filiale nicht gefunden.","code":"NOT_FOUND",...}`

#### Scenario: A request body violates Bean Validation
- **GIVEN** a request body with a blank required field
- **WHEN** the endpoint validates it
- **THEN** the response is 400 with `code` `VALIDATION_FAILED` and a `violations` list that names the field

#### Scenario: Problem media type is requested
- **GIVEN** a request with `Accept: application/problem+json`
- **WHEN** an error is mapped
- **THEN** the response content type is `application/problem+json` and the body has the same members as the JSON form

#### Scenario: Error logging fails
- **GIVEN** the database rejects the error log insert
- **WHEN** a 404 is mapped
- **THEN** the client still receives 404

### Requirement: Catalog data enters through explicit maintenance operations
Product and category data SHALL enter OpenSearch only through the product and category write endpoints or the admin product endpoint; the backend SHALL NOT import catalog files automatically at start-up, except that the category index SHALL be seeded from `META-INF/resources/assets/data/categories.json` when it is empty on first read. PDF conversion SHALL remain a utility that returns parsed items without persisting them. Detailed rules are defined in `catalog-maintenance-operations` and `pdf-catalog-import`.

#### Scenario: The backend starts with an empty product index
- **GIVEN** the `products` index has no documents
- **WHEN** the application starts
- **THEN** no product documents are created automatically

#### Scenario: Categories are read for the first time
- **GIVEN** the `categories` index is empty
- **WHEN** `GET /api/categories` is called
- **THEN** the backend indexes the bundled category seed and returns the categories sorted by code

### Requirement: Upsell ranking is a bounded pipeline with optional AI
The backend SHALL compute upsell plans by loading catalog candidates (store-scoped first, global fallback), excluding products already on the list, completed, or used as triggers, classifying products deterministically, optionally ranking with the OpenAI Responses API using a strict JSON schema, accepting only product ids from the candidate set with confidence at or above `upsell.min-confidence`, limiting suggestions to `upsell.max-suggestions` per opportunity, and caching responses by a SHA-256 context hash for `upsell.cache-ttl-minutes`. When OpenAI is disabled, unconfigured, slow, or returns invalid output, the backend SHALL return a deterministic or empty result instead of an error. Quality rules are defined in the upsell capabilities of the active upsell changes.

#### Scenario: OpenAI is disabled
- **GIVEN** `OPENAI_UPSELL_ENABLED=false`
- **WHEN** a plan is requested
- **THEN** the response has source `fallback` or `none` and no external call is made

#### Scenario: The model returns an unknown product id
- **GIVEN** the model output contains product id 999 that was not a candidate
- **WHEN** the output is validated
- **THEN** product 999 is dropped from the response

### Requirement: Runtime configuration comes from the environment
The backend SHALL read database (`DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USERNAME`, `DB_PASSWORD`), OpenSearch (`opensearch.host`, `opensearch.port`), OIDC (`OIDC_AUTH_SERVER_URL` or `QUARKUS_OIDC_AUTH_SERVER_URL`, client id, client secret), and upsell/OpenAI (`UPSELL_*`, `OPENAI_*`) settings from environment variables or Quarkus configuration, and SHALL use the `prod` profile defaults `postgres` and `opensearch` as service host names in Kubernetes. Secrets SHALL be provided through Kubernetes secrets or local untracked files.

#### Scenario: The backend runs in Kubernetes
- **GIVEN** the `prod` profile
- **WHEN** no `DB_HOST` is set
- **THEN** the JDBC URL targets host `postgres`

#### Scenario: The OpenAI key is provided
- **GIVEN** the secret `indooro-openai-secret`
- **WHEN** the pod starts
- **THEN** `OPENAI_API_KEY` is injected from the secret and not from a tracked file

### Requirement: Backend processes no payments
The backend SHALL NOT process payments, store payment data, or integrate payment providers. Product prices SHALL be informational only.

#### Scenario: A payment feature is requested
- **GIVEN** a stakeholder asks for in-app checkout
- **WHEN** the request is evaluated
- **THEN** it requires a new OpenSpec change that revisits the project non-goals

#### Scenario: A product price is shown
- **GIVEN** a product with price 1.99
- **WHEN** a client displays it
- **THEN** the price is shown for orientation and no transaction is created

### Requirement: Recipe updates keep tag assignments unless tags are sent
`PUT /api/admin/recipes/{recipeId}` SHALL keep the existing tag assignments when `tagIds` is `null` or absent, SHALL replace them when `tagIds` is an array, and SHALL remove all assignments only when `tagIds` is an empty array.

#### Scenario: Update without tagIds
- **GIVEN** a recipe with tags `vegetarisch` and `schnell`
- **WHEN** an admin updates the title without the `tagIds` field
- **THEN** the recipe keeps both tags

#### Scenario: Update with an empty tag list
- **GIVEN** a recipe with two tags
- **WHEN** an admin updates it with `"tagIds": []`
- **THEN** the recipe has no tags

### Requirement: Recipe summaries report step counts
Recipe summary responses SHALL include `stepCount` with the number of preparation steps.

#### Scenario: Admin lists recipes
- **GIVEN** a recipe with four steps
- **WHEN** `GET /api/admin/recipes` is called
- **THEN** its summary contains `"stepCount": 4`

#### Scenario: Mobile lists recipes
- **GIVEN** a published recipe with two steps
- **WHEN** `GET /api/mobile/recipes` is called
- **THEN** its summary contains `"stepCount": 2` and existing fields are unchanged

### Requirement: Admin product list supports paging and search
`GET /api/admin/products` SHALL accept `page`, `size` (1 to 100), and `q`, and SHALL return a `PageResponse` of products with the OpenSearch total hit count when `page` is present. Store lists SHALL accept the boolean filter `hasActiveLayout`.

#### Scenario: Admin searches products
- **GIVEN** 1 500 indexed products
- **WHEN** an admin calls `GET /api/admin/products?page=2&size=50&q=milch`
- **THEN** the response contains at most 50 matching products and `totalElements` equals the number of matches

#### Scenario: Stores without layout are requested
- **GIVEN** 10 stores, 3 without an active layout
- **WHEN** an admin calls `GET /api/stores?hasActiveLayout=false`
- **THEN** the response contains the 3 stores and `totalElements` is 3

### Requirement: Audit entries identify the acting user
The backend SHALL store the acting user's Indooro role, username, and Keycloak subject in every audit entry and in `created_by_role`/`created_by_label` of layout versions and recipes when the request is authenticated, and SHALL store `SYSTEM` only for mutations without an authenticated identity.

#### Scenario: A region manager archives a store
- **GIVEN** user `indooro-region` with role `region-manager` and subject `2222…`
- **WHEN** the user archives a store in the assigned region
- **THEN** the audit entry has actor role `region-manager`, actor label `indooro-region`, and actor subject `2222…`

#### Scenario: A layout version is saved by a store manager
- **GIVEN** user `indooro-store` with role `store-manager`
- **WHEN** the user saves a layout version
- **THEN** the version has `created_by_role` `store-manager` and `created_by_label` `indooro-store`

### Requirement: Catalog and tag mutations are audited
The backend SHALL write audit entries for recipe tag creation, update, and archiving (entity type `RECIPE_TAG`), for admin product upserts and deletions (entity type `PRODUCT`), and for category upserts and bulk imports (entity type `CATEGORY`), including the numeric product id or category code in the summary.

#### Scenario: An admin deletes a product
- **GIVEN** product 101 exists
- **WHEN** an admin calls `DELETE /api/admin/products/101`
- **THEN** an audit entry with entity type `PRODUCT`, action `DELETE`, and a summary containing `101` exists

#### Scenario: An admin archives a recipe tag
- **GIVEN** an active recipe tag `vegan`
- **WHEN** an admin archives it
- **THEN** an audit entry with entity type `RECIPE_TAG` and action `ARCHIVE` exists

### Requirement: Error persistence is bounded
The backend SHALL persist every 5xx error and SHALL persist 4xx errors only for authenticated admin requests. Each row SHALL hold status, method, path, message, error type and a stack trace truncated to 12 000 characters. Anonymous 4xx errors SHALL NOT create `error_logs` rows. The backend SHALL delete `error_logs` rows older than 30 days at least daily and SHALL keep at most 50 000 rows.

#### Scenario: Anonymous clients probe unknown beacons
- **GIVEN** an anonymous client
- **WHEN** it sends 1 000 requests to `/api/mobile/stores/by-beacon` that end with 404
- **THEN** no `error_logs` rows are created for these requests

#### Scenario: Retention runs
- **GIVEN** error log rows older than 30 days
- **WHEN** the daily cleanup job runs
- **THEN** those rows are deleted

### Requirement: Server errors do not reveal internals
For 5xx responses the backend SHALL return the message „Interner Serverfehler“ together with a `correlationId` and SHALL store the original exception message and stack trace only in `error_logs` under the same correlation id. A failure while persisting the error SHALL NOT change the response.

#### Scenario: A database error fails unexpectedly
- **GIVEN** an unexpected database error that is not a unique-constraint violation (a unique violation is answered as 409 `DUPLICATE`)
- **WHEN** the error is mapped
- **THEN** the response body contains `"error":"Interner Serverfehler"` and a `correlationId`, and no SQL or constraint name

#### Scenario: The error table is unavailable
- **GIVEN** the database rejects the error log insert
- **WHEN** a 500 is mapped
- **THEN** the client still receives the 500 response body

### Requirement: Web responses carry security headers
The backend SHALL send `Content-Security-Policy` with `default-src 'self'`, `script-src 'self'`, and `frame-ancestors 'none'`, plus `X-Content-Type-Options: nosniff` and `Referrer-Policy: same-origin`, for `/`, `/admin/*`, and `/customer/*`, and SHALL send `Strict-Transport-Security` in the production profile.

#### Scenario: The admin page is loaded
- **GIVEN** the production profile
- **WHEN** the browser loads `/admin/`
- **THEN** the response includes the Content-Security-Policy, `X-Content-Type-Options`, `Referrer-Policy`, and `Strict-Transport-Security` headers

#### Scenario: A page tries to frame the admin UI
- **GIVEN** a third-party site embeds `/admin/` in an iframe
- **WHEN** the browser evaluates the response
- **THEN** the frame is blocked by `frame-ancestors 'none'`

### Requirement: PDF utility inputs are bounded
The PDF export SHALL reject requests with more than 2 000 products, with product names longer than 200 characters, or with layout codes whose level or position is outside 1 to 50 or whose meter is outside 1 to 999, and SHALL replace characters the PDF font cannot encode instead of failing. The PDF import SHALL reject files larger than 10 MB or with more than 50 pages and SHALL parse numeric groups with bounded length.

#### Scenario: An oversized shelf level is submitted
- **GIVEN** a product with `layoutCode` `1/1/2000000000/1`
- **WHEN** it is posted to `/api/export/pdf`
- **THEN** the backend responds 400 within one second without rendering

#### Scenario: A product name contains an emoji
- **GIVEN** a product named `Apfel 🍎`
- **WHEN** the PDF is exported
- **THEN** the PDF is generated and the unsupported character is replaced

### Requirement: Layout documents are validated before storage
The backend SHALL reject layout documents for `POST /api/layout/current` and `POST /api/stores/{storeId}/layout/versions` that exceed 1 MB serialized, contain more than 5 000 elements, contain non-numeric `x`, `y`, `width`, `height`, or `rotation` values, or contain `label`, `beaconId`, or `category` strings longer than 200 characters.

#### Scenario: A layout with 10 000 elements is saved
- **GIVEN** a layout document with 10 000 elements
- **WHEN** it is saved
- **THEN** the backend responds 400 and stores nothing

#### Scenario: A valid layout is saved
- **GIVEN** a layout with 120 elements and short labels
- **WHEN** it is saved by an authorized user
- **THEN** the layout is stored unchanged

### Requirement: Anonymous cost-bearing routes are throttled
The backend SHALL limit `POST /api/mobile/upsell/plan` and `POST /api/mobile/upsell/suggestions` to 20 requests per client address per 10 minutes, `POST /api/mobile/upsell/events` and `POST /api/mobile/upsell/dismiss` to 120 requests per client address per 10 minutes, and `/api/export/*` and `/api/convert/*` to 10 requests per client address per minute, and SHALL answer excess requests with 429 and `Retry-After` (the limits match `modernize-ios-client-architecture`, which defines the iOS handling of 429). Upsell plan requests SHALL validate nested opportunities, SHALL accept at most 30 opportunities, and SHALL accept at most 200 ids in `currentListProductIds` and `completedProductIds`.

> **Status 2026-12-12 — PARTLY MET:** the limits and the 429 answer exist (`at/htl/config/MobileRateLimitFilter.java`, properties `indooro.ratelimit.*`), but `clientKey` takes the first `X-Forwarded-For` hop, which a client can set freely (`quarkus.http.proxy.proxy-address-forwarding=true`, no trusted-proxy list). A client can avoid the limit by changing the header on each request and can fill the key table (`indooro.ratelimit.max-keys`). Tracked: none.

#### Scenario: A client floods the plan route
- **GIVEN** one client address
- **WHEN** it sends 21 plan requests within 10 minutes
- **THEN** the 21st request receives 429 with `Retry-After` and triggers no catalog or OpenAI calls

#### Scenario: An opportunity has a blank id
- **GIVEN** a plan request whose first opportunity has `opportunityId` `""`
- **WHEN** the request is validated
- **THEN** the backend responds 400

### Requirement: Upsell cost diagnostics are admin-only
For requests that are not authenticated with role `admin`, the backend SHALL limit the upsell plan `debug` object to `requestId`, `responseSource`, `fallbackReason`, and a retryability flag, and SHALL omit the model name, token counts, latencies, and candidate counts. Requests authenticated with role `admin` SHALL receive the full diagnostics.

#### Scenario: The iOS client requests a plan
- **GIVEN** an anonymous request
- **WHEN** the plan response is returned
- **THEN** `debug` contains at most `requestId`, `responseSource`, `fallbackReason`, and the retryability flag

#### Scenario: An admin inspects a plan
- **GIVEN** a request with a bearer token for role `admin`
- **WHEN** the plan response is returned
- **THEN** `debug` includes model, token, and latency diagnostics

### Requirement: External calls run outside database transactions
The backend SHALL NOT hold a database transaction or connection while waiting for OpenAI or other external HTTP services. OpenAI calls SHALL use one application-scoped HTTP client with a configurable base URL, SHALL be limited to four concurrent calls with a bounded waiting queue, and SHALL fall back to deterministic ranking when the limit, the timeout, or an error occurs.

#### Scenario: OpenAI is slow
- **GIVEN** OpenAI answers after 12 seconds and 40 plan requests arrive concurrently
- **WHEN** an admin calls `GET /api/stores` during that time
- **THEN** the store list responds without waiting for a free database connection

#### Scenario: The concurrency limit is reached
- **GIVEN** four OpenAI calls are running and the queue is full
- **WHEN** another plan request needs ranking
- **THEN** the backend answers with deterministic or empty suggestions instead of waiting

### Requirement: List endpoints use a bounded number of queries
`GET /api/mobile/recipes`, `GET /api/mobile/recipes/search`, and `GET /api/admin/recipes` SHALL load a page with at most five SQL statements independent of page size and SHALL NOT call OpenSearch. `GET /api/stores` SHALL load a page with at most five SQL statements, and `GET /api/beacons` SHALL use at most four SQL statements independent of the number of beacons. Mapping status for recipe details SHALL resolve products with one OpenSearch multi-get request.

#### Scenario: Twenty recipes are listed
- **GIVEN** 20 published recipes with eight ingredients each and SQL statement logging enabled
- **WHEN** `GET /api/mobile/recipes?size=20` is called
- **THEN** at most five SQL statements and no OpenSearch requests are executed

#### Scenario: A recipe mapping status is requested
- **GIVEN** a recipe with eight mapped ingredients
- **WHEN** `GET /api/mobile/recipes/{recipeId}/product-mapping` is called
- **THEN** exactly one OpenSearch multi-get request resolves the products

### Requirement: Upsell catalog lookups are batched and relevance-based
The backend SHALL resolve all upsell trigger products of a request with one OpenSearch multi-get request and SHALL select candidates with a query that scores trigger categories, complementary categories, and store scope, ordered by score and then product id, instead of an unordered `match_all`.

#### Scenario: A plan with many triggers is requested
- **GIVEN** a plan request with 30 opportunities and 5 trigger ids each
- **WHEN** the plan is computed
- **THEN** the trigger products are loaded with one multi-get request

#### Scenario: The catalog has more products than the candidate limit
- **GIVEN** 2 000 indexed products and a pasta trigger
- **WHEN** candidates are selected with a limit of 150
- **THEN** sauce and cheese products from complementary categories are ranked before unrelated products and repeated requests return the same order

### Requirement: The current admin user is resolved once per request
The backend SHALL load the active access assignment of the current user at most once per HTTP request, including its region and store, and SHALL reuse it for all scope checks of that request.

#### Scenario: A store update performs several checks
- **GIVEN** a region manager updates a store
- **WHEN** the request performs role, region, and store checks
- **THEN** `user_access_assignments` is queried once

#### Scenario: Two requests arrive
- **GIVEN** two consecutive requests of the same user
- **WHEN** both are processed
- **THEN** each request loads the assignment once, so deactivations take effect on the next request

### Requirement: Search indices are prepared at start-up
The backend SHALL ensure the product, category, and layout indices exist and SHALL seed categories when the category index is empty during start-up, SHALL report readiness DOWN while OpenSearch is unreachable, and SHALL NOT create indices or count documents on request paths. The layout index SHALL store element arrays without dynamic field mapping.

#### Scenario: Layouts are read repeatedly
- **GIVEN** the application has started
- **WHEN** `GET /api/layout/current` is called 100 times
- **THEN** no index creation or existence request is sent to OpenSearch

#### Scenario: OpenSearch starts after the backend
- **GIVEN** OpenSearch is unavailable at start-up
- **WHEN** it becomes available
- **THEN** the backend prepares the indices within 30 seconds and readiness becomes UP

### Requirement: Catalog and layout list parameters are bounded
The backend SHALL clamp `size` on `GET /api/products` to 1–500 and on `GET /api/products/search` to 1–100, SHALL clamp `limit` on `GET /api/layout/history` to 1–50, and SHALL let OpenSearch filter legacy layout versions by record type and sort them by `savedAt`.

#### Scenario: A huge product page is requested
- **GIVEN** 10 000 products
- **WHEN** `GET /api/products?size=100000` is called
- **THEN** the response contains at most 500 products and status 200

#### Scenario: Layout history is requested
- **GIVEN** 80 legacy layout versions
- **WHEN** `GET /api/layout/history?limit=10` is called
- **THEN** the ten newest versions are returned

### Requirement: Static and unchanged layouts are served efficiently
The backend SHALL parse the bundled default layout once per application lifecycle and return copies, and SHALL answer `GET /api/mobile/stores/{storeId}/layout/current` with an `ETag` derived from the layout id and activation time (or the bundled layout version) and with 304 Not Modified when `If-None-Match` matches.

#### Scenario: The iOS client revalidates a layout
- **GIVEN** the client cached a layout with ETag `"abc"`
- **WHEN** it requests the layout with `If-None-Match: "abc"` and the active version is unchanged
- **THEN** the backend responds 304 without a body

#### Scenario: A new version is activated
- **GIVEN** the client cached a layout with ETag `"abc"`
- **WHEN** an admin activates another version and the client revalidates
- **THEN** the backend responds 200 with a new ETag

### Requirement: Search clients have one managed lifecycle
The backend SHALL create one application-scoped OpenSearch client and SHALL close its transport when the application stops.

#### Scenario: Services inject the client
- **GIVEN** four services inject `OpenSearchClient`
- **WHEN** the application runs
- **THEN** all services share one client instance

#### Scenario: Dev mode reloads
- **GIVEN** Quarkus dev mode
- **WHEN** the application restarts after a code change
- **THEN** the previous client transport is closed

### Requirement: Persistence indexes match query patterns
The schema SHALL provide case-insensitive unique indexes for region codes, recipe tag codes, store codes, beacon codes, and recipe slugs; trigram indexes for recipe title, summary, and description search; an index on `audit_logs.created_at`; an index on `upsell_suggestion_cache.expires_at`; and an index supporting active dismissal lookups. The unused index `idx_upsell_suggestion_cache_lookup` SHALL be removed.

#### Scenario: Two stores differ only by case
- **GIVEN** a store with code `HA-01`
- **WHEN** another store with code `ha-01` is inserted concurrently
- **THEN** the database rejects the second insert and the API answers 409

#### Scenario: Recipe search uses the index
- **GIVEN** 10 000 recipes
- **WHEN** a mobile search for `tomate` runs
- **THEN** the query plan uses the trigram index

### Requirement: Operational data has retention
The backend SHALL delete expired upsell cache entries older than one day, upsell events older than 180 days, and upsell dismissals whose suppression ended more than 30 days ago at least daily, and SHALL keep only the 50 newest legacy global layout versions.

#### Scenario: The retention job runs
- **GIVEN** upsell events from 200 days ago
- **WHEN** the daily job runs
- **THEN** those events are deleted and newer events remain

#### Scenario: A 51st legacy layout is saved
- **GIVEN** 50 legacy layout versions
- **WHEN** another legacy layout is saved and the job runs
- **THEN** the oldest version is deleted

### Requirement: Dismissals suppress upsell suggestions
The backend SHALL exclude suggestions matching an active dismissal (`suppressed_until` in the future) for the same session hash and store, SHALL treat a dismissal without `suggestedProductId` as suppressing all suggestions for the checked product, and SHALL match dismissals with null-safe comparison so repeated dismissals increment `dismissal_count`.

#### Scenario: A dismissed suggestion is requested again
- **GIVEN** a dismissal for checked product 10 and suggested product 20 suppressed for 240 minutes
- **WHEN** the same session requests a plan with trigger product 10 within that time
- **THEN** product 20 is not suggested for that opportunity

#### Scenario: A dismissal without session is repeated
- **GIVEN** a dismissal with `sessionId` null for checked product 10
- **WHEN** the same dismissal is sent again
- **THEN** the existing row is updated and `dismissal_count` becomes 2

### Requirement: Concurrent writes produce conflicts instead of server errors
The backend SHALL serialize layout version numbering and activation per store and SHALL translate unique-constraint violations into 409 responses with a German message.

#### Scenario: Two layout versions are saved at the same time
- **GIVEN** a store with latest version 4
- **WHEN** two users save a version concurrently
- **THEN** the versions receive numbers 5 and 6 and both requests succeed

#### Scenario: Two beacons with the same code are created at the same time
- **GIVEN** no beacon with code `B-100`
- **WHEN** two admins create `B-100` concurrently
- **THEN** one request succeeds and the other receives 409

### Requirement: Beacon identities are valid iBeacon values
The backend SHALL accept beacon major and minor values only between 0 and 65 535 and SHALL enforce the range in the database. When a mobile lookup provides major and minor without an active exact match, the backend SHALL fall back only to active beacons with the same UUID that have no major and minor.

#### Scenario: An invalid minor is submitted
- **GIVEN** an admin creates a beacon with minor 70 000
- **WHEN** the request is validated
- **THEN** the backend responds 400

#### Scenario: An unknown exact identity is looked up
- **GIVEN** active beacons `uuid:1:1` and `uuid:1:2` and no beacon `uuid:1:9`
- **WHEN** the iOS client looks up `uuid` with major 1 and minor 9
- **THEN** the backend responds 404

### Requirement: Index maintenance reports real outcomes
`POST /api/admin/index/create` SHALL respond 409 when the product index already exists and 503 when OpenSearch is unreachable, and `DELETE /api/admin/index` SHALL respond 404 when the index does not exist.

#### Scenario: The index already exists
- **GIVEN** the product index exists
- **WHEN** an admin calls `POST /api/admin/index/create`
- **THEN** the response status is 409

#### Scenario: OpenSearch is down
- **GIVEN** OpenSearch is unreachable
- **WHEN** an admin calls `POST /api/admin/index/create`
- **THEN** the response status is 503

### Requirement: Admin recipe edits are lossless
The backend SHALL preserve existing recipe fields and tag assignments when the relevant update input omits them according to the reviewed API contract, and the Admin Platform SHALL reload complete detail before a full replacement update. Ingredient and step mutations SHALL report partial failure explicitly until an atomic operation exists.

#### Scenario: Recipe is edited without changing tags
- **GIVEN** a recipe has tags, image data, ingredients, and steps
- **WHEN** an admin updates another field without intentionally removing those values
- **THEN** a subsequent recipe detail read retains the unchanged values

#### Scenario: Item mutation fails midway
- **WHEN** one ingredient or step operation in a multi-request edit fails
- **THEN** the server reports that failure, later operations are not presented as completed, and the UI can reload the persisted recipe state

### Requirement: Layout version writes resolve concurrent publication
The backend SHALL serialize concurrent save and activation operations for one store and SHALL return a conflict response when it cannot preserve the one-active-version invariant.

> **Status 2026-12-12 — PARTLY MET:** publishing is optimistic (`StoreLayoutAdminService` answers 409 with a message starting `PUBLISH_BASE_CONFLICT:` when `expectedActiveLayoutId` differs from the active version; the conflict has no own `ApiErrorCode`, clients match the message text). Draft saves (`POST /api/stores/{storeId}/layout/versions`) take no base version: each save creates a new version under the store lock, and the editor context loads the newest draft, so two editors overwrite each other's working state without a conflict. Tracked: none.

#### Scenario: Two admins publish concurrently
- **WHEN** two authorized users publish versions for the same store at the same time
- **THEN** the store has exactly one active version, both requests have explicit outcomes, and no update is silently lost

### Requirement: Audit rows are append-only
The database SHALL reject every UPDATE of an `audit_logs` row and every DELETE of an `audit_logs` row unless the transaction has set the setting `indooro.audit_purge` to `on` (DELETE) or, for an UPDATE that changes only `actor_label`, `actor_subject`, `summary`, `before_json` and `after_json`, the setting `indooro.audit_anonymise` to `on` (used by the opt-in retention step `audit-actors` of `add-privacy-and-retention-controls`). The application SHALL NOT set `indooro.audit_purge` in this change. The guard protects against application errors and mistaken statements; it does not claim to protect against a database owner who drops the trigger.

#### Scenario: Update is rejected
- **GIVEN** an existing audit row in a PostgreSQL database migrated with Flyway
- **WHEN** a statement updates any column of that row
- **THEN** the statement fails with the message `audit_logs is append-only` and the row is unchanged

#### Scenario: Delete is rejected, explicit purge allowed
- **GIVEN** an existing audit row
- **WHEN** a statement deletes it without the setting
- **THEN** the statement fails and the row remains
- **WHEN** the same transaction first runs `SET LOCAL indooro.audit_purge = 'on'`
- **THEN** the delete succeeds

#### Scenario: Existing rows get their scope
- **GIVEN** audit rows of entity types `STORE`, `LAYOUT`, `LAYOUT_UNDERLAY`, `PRODUCT_CATALOG` and `BEACON` (`ASSIGN`, `RELEASE`) written before the migration
- **WHEN** the migration has run
- **THEN** each of these rows has the `store_id` of its store, and rows of other entity types have none

### Requirement: Every admin mutation endpoint is audited or exempted in writing
A test SHALL fail when a JAX-RS method annotated `@POST`, `@PUT`, `@PATCH` or `@DELETE` in `at.htl.resource.admin` or directly in `at.htl.resource` (outside the `mobile` package) has no entry in `src/test/resources/audit-coverage.properties`, when an entry names a method that no longer exists, or when an `EXEMPT` entry has no reason. The admin search index operations (create, delete, reindex, activate) SHALL write an audit entry of entity type `SEARCH_INDEX`; a failure to write it SHALL be logged and SHALL NOT change the response.

#### Scenario: A new mutation without an entry
- **GIVEN** a new `@POST` method in an admin resource that is not listed in the coverage file
- **WHEN** the backend tests run
- **THEN** `AdminMutationAuditCoverageTest` fails and names the method

#### Scenario: Reindex is audited
- **GIVEN** an administrator calls `POST /api/admin/index/reindex` successfully
- **WHEN** the call returns
- **THEN** an audit row with entity type `SEARCH_INDEX` and action `REINDEX` exists

