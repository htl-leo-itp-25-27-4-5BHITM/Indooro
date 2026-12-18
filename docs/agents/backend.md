# Backend (Quarkus) — agent guide

Verified against commit c1ccc1c3 (2026-12-16). If code moved, fix this page in the same PR.

## 1 What it is
- Quarkus 3.6.0, Java 17 (`release` 17, Docker image JRE 21), one Maven module `backend/indooro_server`, uber-jar. Postgres (Flyway, Panache) + OpenSearch 2.9 (products, categories, legacy layouts) + Keycloak OIDC.
- Serves the REST API (admin, mobile, legacy public), and static assets. The React admin SPA from `admin-ui/` is served at `/admin/next/`; Maven does NOT build it (CI does).
- Not: the iOS app, the admin SPA, or the positioning code.
- Single replica (`k8s/backend.yaml` `replicas: 1`).

## 2 Layout
Paths are repo-relative. Java root `backend/indooro_server/src/main/java/at/htl/`; resources `backend/indooro_server/src/main/resources/`; tests `backend/indooro_server/src/test/java/at/htl/`.

| Directory | Role |
|---|---|
| `backend/indooro_server/src/main/java/at/htl/resource/` | LEGACY public/catalog: `ProductResource`, `CategoryResource`, `LayoutResource`, `AdminResource` (`/api/admin/index*`), `ImportResource`, `ExportResource` |
| `backend/indooro_server/src/main/java/at/htl/resource/admin/` | LIVE admin REST + error model (`ApiProblems`, `ApiErrorCode`, `ApiException`, three `Api*ExceptionMapper`, `ProblemJsonAcceptFilter`) |
| `backend/indooro_server/src/main/java/at/htl/resource/mobile/` | LIVE anonymous mobile REST (`MobileStoreResource`, `MobileOfferResource`, `MobileOfflinePackageResource`, `MobileRouteResource`, `MobileRecipeResource`, `MobileUpsellResource`) |
| `backend/indooro_server/src/main/java/at/htl/admin/service/` | business logic, scope checks, audit (`AdminAccessService`, `StoreAdminService`, `StoreLayoutAdminService`, `RecipeService`, `UpsellSuggestionService`, ...) |
| `backend/indooro_server/src/main/java/at/htl/admin/entity/`, `backend/indooro_server/src/main/java/at/htl/admin/repository/`, `backend/indooro_server/src/main/java/at/htl/admin/dto/` | JPA entities (Panache), repositories, DTO records |
| `backend/indooro_server/src/main/java/at/htl/admin/readiness/`, `backend/indooro_server/src/main/java/at/htl/admin/catalogimport/` | readiness evaluator and rules; import sessions and Belegplan (JDBC stores, no entities) |
| `backend/indooro_server/src/main/java/at/htl/service/` | OpenSearch and layout code: `OpenSearchService`, `LayoutDocumentValidator`, `LayoutService` (legacy), `StoreWriteLock`, `BulkIdempotencyCache`, `LegacyDocumentGuard`, offline/, route/ |
| `backend/indooro_server/src/main/java/at/htl/config/` | filters (`RequestContextFilter`, `ApiVersionFilter`, `ApiResponseHeadersFilter`, `MobileRateLimitFilter`), `OpenSearchStartup`, `DemoStoreSeeder`, health/ |
| `backend/indooro_server/src/main/java/at/htl/model/` | OpenSearch documents `Product`, `Category` |
| `backend/indooro_server/src/main/java/at/htl/DTO/` | only `ProductJson` (unused duplicate, DEAD) |
| `backend/indooro_server/src/main/java/at/htl/openapi/` | `IndooroOpenApi` (OpenAPI annotations) |
| `backend/indooro_server/src/main/resources/db/migration/` | Flyway SQL |
| `backend/indooro_server/src/main/resources/application.properties` | the only config file (profiles `%dev`, `%test`, `%prod` inline) |
| `backend/indooro_server/src/main/resources/opensearch/`, `backend/indooro_server/src/main/resources/readiness/`, `backend/indooro_server/src/main/resources/routing/` | index definition and word lists, `coverage-rule.json`, `route-order-rule.json` |
| `backend/indooro_server/src/main/resources/META-INF/resources/` | static web: legacy admin (admin/), customer page, SPA bundle target |

## 3 Entry points
- JAX-RS resources (above). Every route also exists as `/api/v1/...` (`ApiVersionFilter` rewrites, `@PreMatching`).
- `@Scheduled`: `DataRetentionJob` (03:15), `ErrorLogRetentionJob` (03:30). Startup: `OpenSearchStartup`, `DemoStoreSeeder` (opt-in), `RetentionStartupValidator`. Flyway runs at start.
- HTTP path permissions: `backend/indooro_server/src/main/resources/application.properties` blocks `quarkus.http.auth.permission.*`; each path is listed twice (`/api/...` and `/api/v1/...`). Guard: `backend/indooro_server/src/test/java/at/htl/config/ApiPermissionPathsTest.java`.

## 4 Feature map
| Feature | Status | Key files | Spec | Tests |
|---|---|---|---|---|
| Roles + store/region scope | WORKS (logic), real Keycloak UNVERIFIED | `AdminAccessService`, `AdminRole`, `AccessAssignmentService` | `admin-role-access-control` | `AdminRoleTest`, `StoreStaffRoleMatrixTest` |
| Stores, regions, release/withdraw | WORKS | `StoreAdminService`, `RegionAdminService`, `MobileStoreService` | `admin-platform-management` | `StoreAdminServiceTest`, `StoreReleaseGateTest` |
| Layout versions, publish, restore, underlay | WORKS | `StoreLayoutAdminService`, `LayoutUnderlayService`, `LayoutDocumentValidator` | `store-layout-management` | `StoreLayoutDraftLifecycleTest`, `LayoutDocumentValidatorTest` |
| Readiness + reachability (advisory) | WORKS | `StoreReadinessService`, `StoreReadinessEvaluator`, `LayoutReachabilityAnalyzer` | `store-layout-management` | `StoreReadinessEvaluatorTest` |
| Beacons + inventory import | WORKS | `BeaconAdminService`, `BeaconInventoryPlanner` | `store-layout-management` | `BeaconInventoryPlannerTest` |
| Audit, error log, retention | WORKS | `AuditLogService`, `AuditEventService`, `ErrorLogService`, `Retention*` | `admin-platform-management` | `AdminMutationAuditCoverageTest` |
| Product search | WORKS (regression guard only) | `OpenSearchService.searchProducts`, `backend/indooro_server/src/main/resources/opensearch/products-index.json` | `product-catalog-search` | `OpenSearchSearchQueryTest`, `SearchQualityTest` |
| Admin product CRUD/bulk/availability | WORKS | `AdminProductResource`, `AdminProductAvailabilityResource`, `ProductBulkService` | `catalog-maintenance-operations` | `AdminProduct*Test` |
| Catalog import sessions, Belegplan PDF | WORKS | `CatalogImportService`, `BelegplanImportService`, `PdfImportService` | `pdf-catalog-import` | `CatalogImport*Test`, `Belegplan*Test` |
| Offers + placements | WORKS (server) | `StoreOfferService`, `OfferRules`, `OfferPlacementResolver` | `store-offers` | `OfferRulesTest`, `StoreOfferServiceTest` |
| Offline package, route order | WORKS (server); route-order has no iOS caller | `backend/indooro_server/src/main/java/at/htl/service/offline/`, `backend/indooro_server/src/main/java/at/htl/service/route/` | `mobile-offline-store-package`, `shopping-route-order` | `MobileOfflinePackageResourceTest`, `MobileRouteResourceTest` |
| Recipes + ingredient mapping | PARTIAL (mapping not store scoped) | `RecipeService`, `MobileRecipeResource` | `recipe-catalog-shopping` | `RecipeServiceTest` |
| Upsell plan | UNVERIFIED against real OpenAI | `UpsellSuggestionService`, `OpenAiRankingClient` | `mobile-upsell-quality-gates` | `UpsellSuggestionServiceTest` (stub server only) |
| Legacy `/api/products` writes, `/api/layout`, `/api/convert`, `/api/export`, `POST /api/mobile/upsell/suggestions` | LEGACY (live, deprecated, Sunset 2027-05-28) | `ProductResource`, `LayoutResource`, `ImportResource`, `ExportResource` | - | `LegacyWriteSecurityMatrixTest` |

Specs are at `openspec/specs/` plus capability name (file `spec.md`). Some are stale (offers, availability, product key); trust code and tests first.

## 5 How to ...
**Add/change an admin endpoint**
1. Method in a `backend/indooro_server/src/main/java/at/htl/resource/admin/*Resource.java` with `@RolesAllowed` (all 5 roles for reads, W4 = no viewer for writes, admin only for platform data). Resources call services, never repositories.
2. Logic and scope check in `backend/indooro_server/src/main/java/at/htl/admin/service/*Service.java` via `AdminAccessService`.
3. Add the path to `backend/indooro_server/src/main/resources/application.properties` permissions only if the prefix is new (both `/api/` and `/api/v1/`).
4. Mutation: write an audit row and add the method to `backend/indooro_server/src/test/resources/audit-coverage.properties`.
5. Edit `openspec/specs/shared-api/openapi.yaml` (every operation needs `x-indooro-access`, `tags`, `operationId`). Then contract steps (below).
6. Tests: resource test with `@TestSecurity` + `@InjectMock` service; `StoreStaffRoleMatrixTest` and `ResourceAnnotationCoverageTest` fail if a method has no role annotation.

**Add/change a mobile endpoint**
1. `backend/indooro_server/src/main/java/at/htl/resource/mobile/*Resource.java`, `@PermitAll`. Path under `/api/mobile/` is already public via `public-static`.
2. If it must hide unreleased stores, check `released` yourself (see Traps).
3. Add a rate-limit group in `MobileRateLimitFilter` + `indooro.ratelimit.<group>.*` if it is costly.
4. In `openapi.yaml` set `x-indooro-consumers` to include `ios` if the app calls it; regenerate `api/openapi/indooro-mobile.yaml`.
5. Tests: the matching `Mobile*ResourceTest` (offers, offline package, route, recipe, upsell, rate limit). There is none for the store list: that is covered by `StoreReleaseGateTest` (service) and `ApiVersionResourceTest` (`/api/mobile/stores` and the `/api/v1` alias). Swift endpoints are hand-written: see `docs/agents/ios-app.md`.

**Add a field to a mobile DTO** (example `MobileStoreSummary`)
1. Record in `backend/indooro_server/src/main/java/at/htl/admin/dto/MobileDtos.java`; fill it in `backend/indooro_server/src/main/java/at/htl/admin/service/MobileStoreService.java` (called by `MobileStoreResource`). New DB column: see "Add a DB column".
2. Add the property to `MobileStoreSummary` in `openspec/specs/shared-api/openapi.yaml` (add to `required` only if it is never null), then `npm run contract:mobile`, `npm run contract:types` and `npm run contract:check` (`contract:mobile:check` fails when `api/openapi/indooro-mobile.yaml` is stale, `contract:types:check` when the generated TS types are).
2a. The record is built positionally in two places: the service and `backend/indooro_server/src/test/java/at/htl/resource/ApiVersionResourceTest.java` (`new MobileStoreSummary(...)`); the test fails to compile until you add the argument there.
3. Swift: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroModels/MobileStoreModels.swift` (custom `init(from:)`, tolerate a missing key for optional fields), fixtures `swift/indooro-EinkaeuferFinal/Fixtures/stores.json` and `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroTestSupport/Resources/stores.json`, test `StoreDecodingTests`; the URL lives in `Sources/IndooroNetworking/MobileStoreEndpoints.swift`. If the app should keep the field across launches, also extend `PersistedStoreSummary` in `swift/indooro-EinkaeuferFinal/indooroApp/Managers/BeaconManager.swift` (it copies the store fields by hand).
4. Specs: `mobile-store-detection`, `admin-platform-management`.

**API contract: what to update when an endpoint changes**
1. `openspec/specs/shared-api/openapi.yaml` (authoritative, hand-written). Update the operation metadata and bump `info.version` using `YYYY.MM.DD[.N]`.
2. `npm run contract:mobile` rewrites `api/openapi/indooro-mobile.yaml` (generated, never hand-edit; keeps operations with consumer `ios`; script `scripts/export-mobile-openapi.mjs`).
3. `npm run contract:types` rewrites TS types (`admin-ui/src/api/generated/schema.d.ts`, `backend/indooro_server/src/main/resources/META-INF/resources/admin/types/api.d.ts`, `backend/indooro_server/src/main/resources/META-INF/resources/customer/types/api.d.ts`).
4. `npm run contract:parity` runs `backend/indooro_server/src/test/java/at/htl/openapi/OpenApiExportTest.java` and compares the runtime document with the reviewed contract. Known OpenAPI differences are in `scripts/contract/parity-known-diffs.json`. The same command runs `scripts/contract/check-access.mjs`, which compares every `x-indooro-access` with the compiled resource annotation for that HTTP method and path. Method annotations override class defaults.
5. `npm run contract:lint`; `npm run contract:breaking -- --base-ref origin/main`. A breaking change needs a ledger line in `api/openapi/oasdiff-accepted-breaking.txt` (rules in its header; `contract:breaking:suggest` proposes it).
6. `npm run contract:check` is the CI bundle; `npm run contract:test` runs the node tests. OpenAPI document parity skips extensions, `security`, response codes and bounds. The access check uses resource annotations and has no exception list.

**Add a DB column**
1. New file V29__<name>.sql in `backend/indooro_server/src/main/resources/db/migration/` (next free number V29). Additive, with defaults for existing rows.
2. Entity field in `backend/indooro_server/src/main/java/at/htl/admin/entity/*`; DTO + service mapping.
3. Postgres test with `backend/indooro_server/src/test/java/at/htl/testsupport/RequiresPostgres.java` (`PostgresMigrateProfile`); text-only migration tests exist (`PersistenceIndexMigrationTest`).
4. Update `openapi.yaml` if the field is exposed.

**Add a role check**
1. Annotation `@RolesAllowed` on the resource method; scope in the service via `AdminAccessService` methods `requireAdmin`, `requireWrite`, `requireStoreManagement`, `requireStoreAccess`, `requireRegionAccess`.
2. New role: `AdminRole` enum, V27-style CHECK migration (`user_access_assignments`), `keycloak/realm/indooro-realm.json` and `k8s/keycloak-realm-prod.json`, `StoreStaffRoleMatrixTest`.

**Change product search behaviour**
1. Query in `OpenSearchService.searchProducts`; index fields/analyzers in `backend/indooro_server/src/main/resources/opensearch/products-index.json`, `synonyms_de.txt`, `compound_words_de.txt` via `ProductIndexDefinition`.
2. A mapping or word-list change needs a new index version (`products_vN`): reindex + activate per `docs/pilot-readiness/operations/SEARCH_REINDEX.md`.
3. Tests: `OpenSearchSearchQueryTest` (no OpenSearch); with OpenSearch `SearchQualityTest` (baseline `backend/indooro_server/src/test/resources/search-quality/baseline.json`, tolerance 0.02).

**Add an audit event**
1. Call `AuditLogService.logByAdmin(...)` (scope variant: `AuditScope` / `scopeOfStore`) from the service, same transaction as the change.
2. Add `Class#method=ENTITY_TYPE` to `backend/indooro_server/src/test/resources/audit-coverage.properties` (or `EXEMPT: reason`). `AdminMutationAuditCoverageTest` fails otherwise.

**Add a readiness rule**
0. Behaviour change, so an OpenSpec change first (`openspec/changes/<id>`, delta for `store-layout-management`, requirements "Store readiness report covers layout, products and beacons" and neighbours; see `docs/agents/SPECS.md`).
1. Rule code in `backend/indooro_server/src/main/java/at/htl/admin/readiness/StoreReadinessEvaluator.java` (pure; no I/O); data loading only in `StoreReadinessService`. Coverage numbers: `backend/indooro_server/src/main/resources/readiness/coverage-rule.json` (`CoverageRule`). Reachability: `LayoutReachabilityAnalyzer`.
2. Readiness never blocks save/publish/release; keep it advisory.
3. Tests: `StoreReadinessEvaluatorTest`; add the code to `openapi.yaml` enums if listed, then `npm run contract:types` (generated `admin-ui/src/api/generated/schema.d.ts`).
4. UI: the admin keeps its own code lists. `admin-ui/src/readiness.ts` (`REACHABILITY_CODES`, `BEACON_CONSISTENCY_CODES`), `admin-ui/src/storeSetup.ts` (`BEACON_PROBLEM_CODES`, setup checklist counts) and `admin-ui/src/ProductsPage.tsx` (`PRODUCT_NO_SHELF` drives "Nicht routbar"); add the code there and in `admin-ui/src/readiness.test.ts` if it belongs to a group.
5. Operator table: the finding-code table in `docs/pilot-readiness/operations/MARKT_EINRICHTEN.md` lists every code with its meaning and fix; add a row.

**Add a config property**
1. `@ConfigProperty(name=..., defaultValue=...)` in the class, default in `backend/indooro_server/src/main/resources/application.properties`; test override with `%test.` prefix if it affects tests.
2. Prod value as env var in `k8s/backend.yaml`. Do not duplicate a key another class already binds (`RetentionPolicy` owns the retention keys).

## 6 Patterns that must be followed
- Errors: throw `ApiException(ApiErrorCode, ...)`; body is the RFC 9457 envelope from `ApiProblems`. `ApiErrorCode` is append-only. Unique violation (23505) maps to 409 `DUPLICATE`; validation to `VALIDATION_FAILED` + `violations`.
- Auth model: 5 roles (`admin`, `region-manager`, `store-manager`, `store-editor`, `store-viewer`). Assignment row (by Keycloak `sub`) must equal the token role. Scope checks belong in `AdminAccessService`. Prod has `deny-unannotated-endpoints=true`.
- Test profile: `%test.quarkus.oidc.enabled=false`, admin path policy `permit`, Flyway off, `generation=none`. `@TestSecurity` tests prove annotations, not path permissions.
- Audit: append-only table (trigger `trg_audit_logs_guard` calling function `audit_logs_guard`, V28). Errors logged only for 5xx and authenticated 4xx.
- Flyway rules: never edit an applied file; ascending numbers only (no `outOfOrder`); existing: V1-V11, V15-V22, V25-V28; V12-14, V23, V24 are unused, do not reuse. V18 fails on existing case-duplicate codes.
- OpenSearch: only through `OpenSearchService` (client in `OpenSearchClientConfig`). Doc id `<storeCode>:<id>`; reads fail-closed on store scope (`applyReadScope`); prod reads alias `products_live`.
- Resources use services; only the `service` and `catalogimport` packages touch repositories.

## 7 Traps
- Release gate (`stores.released`) is enforced only in `MobileStoreService` store list and mobile offers (`StoreOfferService.listForMobile`). Layout, by-beacon, offline package, route-order do not check it. Release does not need a green readiness verdict. New stores are created with `released=false` (`StoreAdminService` line ~155) and show up in `GET /api/mobile/stores` only when ACTIVE and released (`MobileStoreService` line ~46); release is admin-only via `PATCH /api/stores/{id}/release` (withdraw: `/withdraw`). The DB column default is true (V20, so old stores stayed visible): a store inserted by SQL or a seeder is released. See KI-03.
- In-process state assumes one replica: `StoreWriteLock`, `BulkIdempotencyCache`, `MobileRateLimitFilter`, `CatalogueExcerptCache`, PDF thread pool.
- `MobileRateLimitFilter` keys on the first `X-Forwarded-For` hop, client-controlled: bypassable (KI-08). The bucket logic is `backend/indooro_server/src/main/java/at/htl/config/RateLimiter.java` (test `RateLimiterTest`); `quarkus.http.proxy.proxy-address-forwarding=true` in `application.properties` is set, so check it before changing the key.
- `LegacyDocumentGuard` guards single upsert/delete/availability, `POST /api/admin/products/bulk`, import-session apply and the deprecated `POST /api/products/bulk` before any product write. The deprecated bulk route checks once per request, including when items name different stores. It returns 409 while legacy documents exist and 500 if the count fails (`ProductResourceBulkTest`).
- Huge classes, always run the matching test class: `UpsellSuggestionService` (2638 lines), `OpenSearchService` (1389), `RecipeService` (945).
- Upsell returns deterministic `fallback` suggestions when OpenAI is off; spec `mobile-upsell-quality-gates` says empty. Tests assert the fallback.
- Recipe mapping and upsell id lookups (`getProductById`, `getProductsByNumericIds`) are not store scoped; numeric ids repeat across stores.
- Draft layout saves are last-writer-wins; only publish has `expectedActiveLayoutId` (409, `PUBLISH_BASE_CONFLICT:` in the message).
- Two resources share the path `/api/admin/products` and two share the import-sessions path; search by class, not by path.
- `LayoutResource`/`LayoutService` (legacy global layout) still serve the iOS fallback and admin legacy editor.
- Tests that need Postgres/OpenSearch skip silently on a laptop but FAIL when `CI=true`: a green local run proves less than CI.
- `mvn` does not build `admin-ui`; a stale bundle under `backend/indooro_server/src/main/resources/META-INF/resources` is possible.

## 8 Tests
Working directory `backend/indooro_server`.
- Targeted: `./mvnw -B test -Dtest=<Class>` (surefire `*Test`); ITs `./mvnw -B verify` (failsafe `*IT`, `StoreOnboardingFullRunIT` excluded).
- Services: Postgres on env `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USERNAME`, `DB_PASSWORD` (password `test-only-not-a-secret`), OpenSearch on `localhost:9200` (search-quality and store-isolation tests use port 9201, env `STORE_ISOLATION_OPENSEARCH_PORT`, `SEARCH_QUALITY_PORT`). Start them with `scripts/dev/stack.sh up` (see `docs/agents/infra.md`).
- Without services about 1500 pure tests pass; about 30 Quarkus tests error and about 470 skip. Details: `docs/agents/TESTING.md`.
- Full suite about 3 min without services; longer with.

## 9 Read next
- Specs: `shared-api`, `backend-core`, `admin-role-access-control`, `store-layout-management`, `product-catalog-search`, `catalog-maintenance-operations`.
- `docs/agents/infra.md`, `docs/agents/TESTING.md`, `docs/agents/admin-ui.md`; `openspec/CLI_USAGE.md`.
