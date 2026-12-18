# OpenSpec consolidation of 2026-12-12

Record of what the consolidation changed in `openspec/` and why. Base: commit 57ba5533 (origin/main, 2026-12-08). The current rules are in `docs/agents/SPECS.md`; this file is history and is not maintained.

## 1 What was done

1. Code review of every active change (146). Result: 97 had their code merged and reachable, while their delta specs had never been applied, so `openspec/specs/` did not describe the system.
2. Those 97 changes were archived with the pinned CLI (`archive <id> -y`). This applied 504 added and 41 modified requirements and created 31 capabilities (46 before, 77 after). Unticked verification tasks were left unticked; they are listed in `docs/agents/generated/open-tasks.md`.
3. 49 changes stay active: not started or parked (28), library code not wired into the iOS app (9), acceptance gate not met (1), work left (6), field or human work only (3), media projects (2).
4. Every main spec was then compared with the code by capability group. Actions: PURPOSE (generated `TBD` or false purpose replaced), UPDATE (requirement rewritten to a deliberate newer product decision), STATUS (requirement kept, status note added because the code does not meet it), MERGE or REMOVE (duplicate or deleted component). No requirement was removed for being unimplemented.
5. `openspec/config.yaml` context was rewritten; it described the state of 2026-09-21.

Decisions taken by the reviewer:

- Archive on merged, reachable, CI-tested code instead of waiting for device and human verification. Reason: waiting had left 97 changes unarchived and the specs untrustworthy. The outstanding verification stays visible.
- Order of archiving: creation order of the changes; `stabilize-ios-navigation-pipeline` before `fix-positioning-pipeline-defects` (both modify the same three requirements; the later text matches the code).
- `establish-shared-api-contract` was archived although task 4.2 (typing the legacy admin scripts) is open: the legacy admin is superseded by `admin-ui`.
- Changes whose code exists only as an uncalled library were not archived, so that their requirements do not appear in the main specs as current behaviour.

Known weak points of this consolidation:

- Requirements without a status note were compared with the code by reading, not by running the system. Device, beacon and live-deployment behaviour could not be checked.
- Each group lists below what it could not verify.
- Text inside some newly merged requirements still speaks of "this change" (`simulation-crowd`, `simulation-motion`, `benchmark-store-families`).
- One archived change of 2026-09 has a ticked task that is false: `2026-09-21-harden-upsell-prefilter-quality` ticked the removal of the deterministic upsell fallback, the code still has it (`UpsellSuggestionService.fallbackPlanRank`).

## 2 Changes archived on 2026-12-12 (97)

All under `openspec/changes/archive/2026-12-12-<id>/`:

`accept-readiness-enum-additions-in-contract-ledger`, `add-admin-access-assignments`, `add-admin-audit-log`, `add-admin-ui-e2e-suite`, `add-backend-integration-tests-with-postgres-in-ci`, `add-backend-observability`, `add-beacon-inventory-import`, `add-beacon-placement-optimizer`, `add-beacon-plan-review-ui`, `add-belegplan-pdf-catalog-import`, `add-benchmark-report-generator`, `add-catalog-import-sessions`, `add-catalog-stable-product-key`, `add-contract-compatibility-check`, `add-crowd-and-body-shadowing-simulation`, `add-demo-store-seed`, `add-editor-bulk-editing-and-templates`, `add-editor-route-preview`, `add-editor-undo-redo-and-autosave`, `add-floorplan-vector-import`, `add-layout-publish-workflow`, `add-layout-save-concurrency-and-history`, `add-layout-underlay-calibration`, `add-layout-version-retention`, `add-local-dev-stack`, `add-motion-simulation-for-pdr`, `add-net-of-initial-route-js-to-bundle-budget`, `add-offers-and-promotion-placements`, `add-offline-store-package`, `add-positioning-benchmark-harness`, `add-positioning-lab`, `add-positioning-lab-headless-cli`, `add-positioning-strategy-interface`, `add-privacy-and-retention-controls`, `add-product-availability-and-relocation`, `add-read-only-editor-mode-for-viewers`, `add-recording-anonymisation-tool`, `add-routing-and-search-performance-benchmarks`, `add-simulation-lab-core`, `add-store-release-gate`, `add-store-scoped-catalog`, `add-store-setup-checklist`, `add-store-staff-roles`, `add-swift-core-property-and-fuzz-tests`, `add-swift-spatial-conformance-runner`, `add-synthetic-store-generator`, `bound-code-built-element-geometry-in-ios-graph`, `bound-pdf-parsing-time-and-memory`, `complete-compound-word-list-for-common-products`, `consolidate-backend-test-service-reachability-probes`, `establish-shared-api-contract`, `evaluate-beacon-plans-by-simulation`, `evaluate-continuous-truth-in-positioning-lab`, `extend-ci-test-coverage`, `extend-pdf-decoded-size-guard-to-patterns-and-type3`, `extend-positioning-lab-for-benchmarks`, `extend-recording-format-provenance`, `extract-search-quality-availability-decision`, `fix-admin-dashboard-contract-drift`, `fix-ios-contract-and-spec-drift`, `fix-layout-decoding-number-overflow`, `fix-no-truth-warning-for-continuous-only-recordings`, `fix-positioning-pipeline-defects`, `fix-recording-marker-combining-scalars`, `harden-field-scripts`, `harden-platform-security-baseline`, `hide-unavailable-products-in-offline-store-package`, `ignore-layout-elements-without-coordinates`, `ignore-non-positive-element-sizes-in-ios-graph`, `import-external-ble-datasets`, `improve-admin-ui-accessibility`, `improve-product-search-relevance`, `improve-search-compound-query-matching`, `keep-all-run-origins-in-lab-export-and-reimport`, `label-lab-aisle-figure-in-csv-export`, `lazy-load-store-only-editor-panels`, `limit-admin-ui-route-js-in-bundle-budget`, `make-aisle-label-at-total-for-non-finite-input`, `make-backend-tests-port-safe`, `make-runaway-pdf-parse-threads-visible`, `optimize-backend-data-access`, `optimize-shopping-route-order`, `port-navigation-core-to-linux`, `prepare-pilot-ios-build`, `protect-legacy-write-endpoints`, `rebuild-admin-platform`, `record-replay-binary-provenance`, `reject-non-finite-figures-in-positioning-verdict`, `reject-same-beacon-placed-twice-under-alias-ids-in-layout-validator`, `release-pilot-backend`, `split-admin-ui-bundle-by-route`, `stabilize-ios-navigation-pipeline`, `stabilize-ios-store-card-opening-in-ui-tests`, `stabilize-upsell-quality-and-request-lifecycle`, `strip-punctuation-before-compound-split`, `unify-api-error-model`, `wire-generated-store-families-into-benchmark-corpus`

## 3 Ledgers per capability group

### Ledger g1-platform (all paths relative to the repository root)

| capability | requirement | action | what and why | evidence |
|---|---|---|---|---|
| data-retention | (Purpose) | PURPOSE | TBD replaced | `backend/indooro_server/src/main/java/at/htl/admin/service/RetentionPolicy.java` |
| backend-observability | (Purpose) | PURPOSE | TBD replaced | `backend/indooro_server/src/main/java/at/htl/config/RequestContextFilter.java` |
| backend-integration-testing | (Purpose) | PURPOSE | TBD replaced | `backend/indooro_server/pom.xml` |
| backend-test-port-safety | (Purpose) | PURPOSE | TBD replaced | `scripts/ci/check_backend_test_ports.py` |
| backend-performance-benchmarks | (Purpose) | PURPOSE | TBD replaced | `backend/indooro_server/src/test/java/at/htl/perf` |
| backend-property-testing | (Purpose) | PURPOSE | TBD replaced | `backend/indooro_server/src/test/java` |
| ci-test-gates | (Purpose) | PURPOSE | TBD replaced | `.github/test-inventory.json` |
| contract-compatibility | (Purpose) | PURPOSE | TBD replaced | `scripts/contract/check-breaking.mjs` |
| local-dev-stack | (Purpose) | PURPOSE | TBD replaced | `scripts/dev/stack.sh` |
| demo-store-seed | (Purpose) | PURPOSE | TBD replaced | `backend/indooro_server/src/main/java/at/htl/config/DemoStoreSeeder.java` |
| documentation-integrity | (Purpose) | PURPOSE | TBD replaced | `scripts/docs/check-doc-references.mjs` |
| ops-script-tests | (Purpose) | PURPOSE | TBD replaced | `scripts/ops/tests` |
| benchmark-documentation-claims | (Purpose) | PURPOSE | TBD replaced | `scripts/docs/check-benchmark-claims.mjs` |
| admin-role-access-control | (Purpose) | PURPOSE | Purpose named three roles; now five | `backend/indooro_server/src/main/java/at/htl/admin/service/AdminRole.java` |
| backend-core | Mapped API errors use one envelope and are recorded | UPDATE | 5-field text replaced by RFC 9457 members, `code`, `violations`, 409 DUPLICATE, problem+json, Bean Validation answered with the envelope; error logging scope moved to "Error persistence is bounded". Archived change `2026-12-12-unify-api-error-model` | `backend/indooro_server/src/main/java/at/htl/resource/admin/ApiProblems.java`, `ApiThrowableExceptionMapper.java`, `ApiViolationExceptionMapper.java` |
| backend-core | Server errors do not reveal internals | UPDATE | scenario used an untranslated unique violation; those are 409 now | `ApiThrowableExceptionMapper.java` |
| backend-core | Error persistence is bounded | UPDATE | added the stored fields and the 12 000 character stack trace limit (moved from the envelope requirement) | `at/htl/admin/service/ErrorLogService.java` |
| backend-core | Scope decisions are centralized | STATUS | PARTLY MET: `AuditEventService` and `BeaconAdminService.isVisibleInScope` branch on role and scope themselves | `at/htl/admin/service/AuditEventService.java`, `BeaconAdminService.java` |
| backend-core | Records follow explicit lifecycles | STATUS | PARTLY MET: region archive does not cascade, stores can be created in an archived region | `at/htl/admin/service/RegionAdminService.java` |
| backend-core | Anonymous cost-bearing routes are throttled | STATUS | PARTLY MET: key is the client-controlled first `X-Forwarded-For` hop | `backend/indooro_server/src/main/java/at/htl/config/MobileRateLimitFilter.java` (`clientKey`) |
| backend-core | Layout version writes resolve concurrent publication | STATUS | PARTLY MET: publish is optimistic, draft saves have no base version | `at/htl/admin/service/StoreLayoutAdminService.java` |
| admin-role-access-control | Admin data mutations respect scope | UPDATE | "global product catalog mutations admin only" narrowed to `POST /api/products*`; `/api/admin/products` is store-scoped and writable by store roles. Archived change `2026-12-12-add-store-scoped-catalog` | `resource/ProductResource.java`, `resource/admin/AdminProductResource.java` |
| admin-role-access-control | Admin data mutations respect scope (scenarios) | UPDATE | "Non-admin attempts product mutation" split into global (rejected) and store-scoped (allowed in own store); beacon scenario: unassigned beacon may be assigned to the own store | `AdminProductResource.java`, `BeaconAdminService.java` (`requireBeaconAccess(..., true)`) |
| admin-authentication | Admin platform requires login | STATUS | UNVERIFIED: no test against a real OIDC provider | `backend/indooro_server/src/main/resources/application.properties` (`%test.quarkus.oidc.enabled=false`) |
| admin-authentication | Logout ends admin session | STATUS | UNVERIFIED, same reason | same |
| admin-authentication | Unauthorized behavior is explicit | UPDATE | scenario listed three roles; now five | `AdminRole.java` |
| keycloak-deployment | Local Keycloak dev setup is reproducible | UPDATE | five realm roles; demo users only for the first three | `keycloak/realm/indooro-realm.json` |
| keycloak-deployment | Production Keycloak runs in production mode with persistent storage | STATUS | NOT MET live (per ABSCHLUSS: 24.0.5, start-dev, no volume); manifest meets it. Live facts UNVERIFIED by me | `k8s/keycloak.yaml`, `docs/engineering/ABSCHLUSS.md` |
| keycloak-deployment | Production realm contains no preset credentials | STATUS | PARTLY MET: repo files clean; live demo logins and old secrets not rotated per ABSCHLUSS item 8 (live UNVERIFIED) | `k8s/keycloak-realm-prod.json`, `docs/engineering/ABSCHLUSS.md` |
| keycloak-deployment | Verification covers protected and public paths | STATUS | PARTLY MET: no automated test with real Keycloak | `.github/workflows/admin-e2e.yaml`, `application.properties` |
| deployment-operations | Local development stack is reproducible | UPDATE | names `scripts/dev/stack.sh`; base compose has no PostgreSQL | `scripts/dev/stack.sh`, `docker-compose.dev.yml` |
| deployment-operations | Kubernetes manifests define runtime components | STATUS | PARTLY MET: live Keycloak is not the manifest; NetworkPolicy and ConfigMap equality UNVERIFIED | `k8s/keycloak.yaml` |
| deployment-operations | Backend image rollout is traceable | UPDATE | added: rollout is manual `kubectl set image`, no branch protection | `.github/workflows/ci.yaml` (`build-and-push`), `docs/pilot-readiness/operations/RELEASES.md` |
| deployment-operations | Runtime documentation separates local and cloud behavior | STATUS | PARTLY MET: `DEPLOYMENT.md` outdated (date, live tag, Keycloak version, no `stack.sh`) | `DEPLOYMENT.md` |
| deployment-operations | Hosted web surfaces are explicit | UPDATE | admin is the React SPA under `/admin/next/`, legacy paths redirect, `?legacy=1` | `backend/indooro_server/src/main/resources/META-INF/resources/admin/route-cutover.js` |
| deployment-operations | Java 24 build flag is documented | UPDATE | obsolete wording replaced: flag kept in `.mvn/jvm.config` and pom for local JDK 24; baseline JDK 21, release 17 | `backend/indooro_server/.mvn/jvm.config`, `pom.xml`, `src/main/docker/Dockerfile` |
| deployment-operations | Production has no insecure authentication defaults | UPDATE | CORS default is three origins, overridable by `CORS_ORIGINS` (archived change `2026-12-12-release-pilot-backend`, phase B) | `application.properties` (`quarkus.http.cors.origins`) |
| deployment-operations | Database backup and restore are scripted and rehearsed | STATUS | PARTLY MET: manual only, no schedule, rehearsal not recorded | `scripts/ops/backup_postgres.py`, `docs/pilot-readiness/operations/BACKUP_RESTORE.md` |
| domain-model | Operational logs: error scenario | UPDATE | "client error" wording replaced by recording policy | `ErrorLogService.shouldPersist` |
| domain-model | Admin domain uniqueness constraints are explicit | UPDATE | case-insensitive unique indexes (V18), one ACTIVE assignment per subject (V4) | `backend/indooro_server/src/main/resources/db/migration/V18*.sql` |
| domain-model | Error logs capture failed API requests | UPDATE | recording scope: 5xx and authenticated 4xx | `ErrorLogService.java` |
| domain-model | Store release state and per-store records are persisted with the store | UPDATE | new descriptive requirement for `released`, `readiness_profile`, publications, underlays, offers, import tables, audit scope. Each part already has a spec elsewhere | `db/migration/V15, V20, V19, V25, V26, V28` |
| project-overview | MVP boundaries are maintained | UPDATE | removed "one-product route guidance" and "analytics"; added pilot profile with four tabs; recipes, upsell, AR belong to profile `full` | `swift/indooro-EinkaeuferFinal/indooroApp/Info.plist`, `App/AppEnvironment.swift`, `Views/Main/ContentView.swift` |
| project-overview | Stakeholder roles are documented | UPDATE | five roles | `AdminRole.java` |
| backend-property-testing | Backend property tests use one pinned library | UPDATE | four property test classes, not three | `backend/indooro_server/src/test/java/at/htl/service/route/ShoppingRouteOrderPlannerPropertyTest.java` |
| local-dev-stack | No secret is stored in the repository | STATUS | PARTLY MET: secret check test is exempt from CI | `.github/test-inventory.json` |
| backend-integration-testing | Backend tests probe service ports through one helper | STATUS | PARTLY MET: `ServiceProbeTest.listeningPortIsReachable` failed locally on macOS | `backend/indooro_server/src/test/java/at/htl/testsupport/ServiceProbeTest.java`, `execution.md` |
| documentation-integrity | All living entry points are covered by the reference check | STATUS | OPEN DECISION: `DEPLOYMENT.md`, `HANDOFF.md` stale in facts | `DEPLOYMENT.md`, `HANDOFF.md`, `scripts/docs/doc-reference-check.json` |

Counts: PURPOSE 14, UPDATE 24 edits (incl. 1 added requirement), STATUS 15, REMOVE 0, MERGE 0.

#### Unspecified implemented behaviour
- `GET /api/admin/audit-events` (+ detail, cursor paging, `USER_ACCESS` hidden for non-admin, `actorSubject` admin-only): `backend/indooro_server/src/main/java/at/htl/resource/admin/AuditEventResource.java`. The audit-readability sentence in backend-core covers who may read, not the API.
- `GET /api/admin/me/identity` is covered in admin-role-access-control; `GET /api/admin/health` (returns UP without dependency check) and search-index maintenance under `/api/admin`: `resource/AdminResource.java`.
- Route-order rate-limit group (60 per 600 s): `MobileRateLimitFilter` and `application.properties` (`indooro.ratelimit.route-order.*`); not named in the throttle requirement.
- `PUBLISH_BASE_CONFLICT:` message prefix with generic code `CONFLICT` for publish conflicts: `StoreLayoutAdminService.java`; `ApiErrorCode` has no entry.
- Layout versions: ARCHIVED versions can be re-activated (rollback), restore creates a new DRAFT: `StoreLayoutAdminService.java`.
- `DataRetentionJob` re-declares the same eight `@ConfigProperty` keys as `RetentionPolicy` (two sources of truth).
- `AuditLogService.currentActor()` records `SYSTEM` when the actor cannot be resolved instead of failing.
- Client `indooro-admin-web` in the dev realm has `directAccessGrantsEnabled: true` (prod realm false, as the spec requires).
- `/q/openapi` is not restricted by a permission rule (UNVERIFIED for production ingress).
- Legacy `LayoutResource`/`LayoutService` (OpenSearch layouts) deprecated until 2027-05-28.
- Legacy root scripts `start:a`/`start:b` (`scripts/orchestrator.js`) do not match the PostgreSQL/OIDC backend.

#### Could not verify
- Live LeoCloud state (Keycloak version and persistence, realm ConfigMap content, NetworkPolicy applied, secret rotation, restore rehearsal done): no cluster access; statements are attributed to `docs/engineering/ABSCHLUSS.md` and marked UNVERIFIED.
- Store release gate holes (only `MobileStoreService` store list and mobile offers check `released`): no requirement in my capabilities states the gate behaviour; domain-model only states the flag. Belongs to the store-layout / store release specs of other groups.
- Draft-save "newest draft wins in editor-context": taken from `backend-a.md`, not re-read in `StoreLayoutAdminService`.
- Region archive: "stores can be created in an archived region" and "archived stores can be updated" taken from `backend-a.md` (only `archiveRegion` was read).
- backend-performance-benchmarks, backend-test-coverage-reporting, ci-test-gates, contract-compatibility, benchmark-documentation-claims: existence of files and workflow steps checked; individual scenarios (budget numbers, rule R1 to R6 behaviour) not re-run.
- demo-store-seed: "four beacons, 15 products, readiness GREEN" not re-checked in data files.
- backend-test-coverage-reporting: JaCoCo excludes `at/htl/config/**`, which contains filters with logic (`MobileRateLimitFilter`, `RateLimiter`); the requirement "Low-signal Java artifacts" only names DTOs, entities, simple config. Not changed.
- Product writes: `/api/admin/products` allows `store-editor` and the three managers; whether `region-manager` may write across stores of its region was not traced beyond `requireStoreAccess`.
- Hosted web surfaces / Admin redesign verification requirements: paths now redirect to `/admin/next/...`; scenarios still list the legacy paths and were left as is (they resolve through the redirect).

### Ledger g2-catalog

| capability | requirement | action | what and why | evidence path |
|---|---|---|---|---|
| mobile-upsell-quality-gates | Purpose | PURPOSE | Purpose claimed "empty results instead of deterministic fallbacks" and had no cross-reference; rewritten with files and pointer to quality-control | `backend/indooro_server/src/main/java/at/htl/admin/service/UpsellSuggestionService.java` |
| mobile-upsell-quality-gates | Plan fallback must not invent deterministic suggestions | STATUS (OPEN DECISION) | Code returns `fallback` suggestions (`fallbackPlanRank`), tests assert it. Archived `harden-upsell-prefilter-quality` ticked removal (tasks 3.6, 4.1) but code kept it since 2026-06-03; no later change keeps it deliberately; `mobile-upsell-suggestions` and `backend-core` allow "fallback or empty" | `UpsellSuggestionService.java` (`plan`, `fallbackPlanRank`), `UpsellSuggestionServiceTest` |
| mobile-upsell-quality-gates | Upsell plan ranking must be AI-first | MERGE + STATUS | Absorbed the duplicate AI-first requirement and the "unknown semantic class" scenario from quality-control; PARTLY MET note: `openai.upsell.enabled` default false in `application.properties`, true in `k8s/backend.yaml`, live state UNVERIFIED | `application.properties`, `k8s/backend.yaml` |
| mobile-upsell-quality-gates | Client must avoid duplicate in-flight AI plan requests | STATUS (PROFILE full ONLY) | `UpsellModel` guards on `allowsExtendedFeatures`; shipped profile `pilot` | `swift/.../indooroApp/Managers/UpsellModel.swift`, `Info.plist` |
| mobile-upsell-quality-gates | iOS cache must distinguish missing, empty, and populated opportunities | STATUS (PROFILE full ONLY) | same | `UpsellModel.swift`, `IndooroUpsell/UpsellPlanLogic.swift` |
| mobile-upsell-quality-gates | Upsell debug output must support cost and timing evaluation | UPDATE | Debug object reduced to `requestId`, `responseSource`, `fallbackReason`, `retryable` for non-admin callers incl. iOS; full debug only for `admin` | `MobileUpsellResource.withDebugForCaller` |
| mobile-upsell-quality-control | Purpose | PURPOSE | Replaced "TBD" | `UpsellSuggestionService.java`, `UpsellModel.swift` |
| mobile-upsell-quality-control | Upsell semantic ranking remains AI-first | MERGE (REMOVE) | Duplicate of gates' AI-first requirement; content moved into gates (SHALL NOT use broad deterministic complement rules; unknown class scenario). No other spec referenced the name (grep) | n/a |
| mobile-upsell-quality-control | Handled opportunities are idempotent...; Upsell request shopping state is canonical; Transient plan retry is bounded... | STATUS (PROFILE full ONLY) | client logic exists and is tested, unreachable in `pilot` | `UpsellModel.swift`, `UpsellPlanLogic.swift` |
| mobile-upsell-quality-control | Quality and cost decisions are observable | STATUS (PARTLY MET) + UPDATE | Debug scenario updated for non-admin reduction; token usage/timings not visible on the device | `MobileUpsellResource.withDebugForCaller` |
| mobile-upsell-suggestions | Mobile upsell suggestions are requested after product completion | STATUS (PROFILE full ONLY) | app sends nothing in `pilot`; plan flow is used, single-product `/suggestions` deprecated | `UpsellModel.swift`, `MobileUpsellResource.java` |
| mobile-upsell-suggestions | Store-aware candidate selection is preferred | STATUS (PARTLY MET) | plan resolves trigger/list/completed products through `getProductsByNumericIds`, no store filter, first by `storeCode` | `OpenSearchService.getProductsByNumericIds`, `UpsellSuggestionService.resolveProducts` |
| mobile-upsell-suggestions | Invalid or unavailable AI does not break shopping | STATUS (OPEN DECISION) | points to the gates decision; the two specs contradict each other | see gates |
| mobile-upsell-suggestions | Suggestion responses remain bound...; Upcoming upsell opportunities can be preloaded; Shopping-session upsells are planned per station; Suggestion prompts are throttled; Customer can add or dismiss suggestions | STATUS (PROFILE full ONLY) | all client-side, hidden in `pilot` | `UpsellModel.swift`, `ContentView.swift` |
| recipe-catalog-shopping | Ingredient product mapping is explicit | STATUS (NOT MET) | synonym scenario: `ingredient_synonyms` entity and repository referenced nowhere | `RecipeService.mappingSuggestions`, `IngredientSynonymEntity` |
| recipe-catalog-shopping | Store context affects mapping availability | STATUS (PARTLY MET) | store-specific preferred, but global fallback, unscoped product lookup and snapshot fallback: no store check; V8 seeds global mappings | `RecipeService.preferredMappings`, `mappedProductFor`, `OpenSearchService.getProductsByIds`, `V8__expand_recipe_catalog.sql` |
| recipe-catalog-shopping | Recipe add-to-list uses local mobile shopping-list state | STATUS (PROFILE full ONLY) | Rezepte tab hidden in `pilot` | `ContentView.swift`, `ShoppingListManager.addRecipeIngredients` |
| recipe-catalog-shopping | Recipe product mappings are catalog-backed | STATUS (PARTLY MET) | snapshot from catalog works, ignores client name/layout; `requireProduct` lookup not store scoped | `RecipeService.confirmMapping`, `requireProduct`, `validateProductStoreContext` |
| admin-recipe-product-mapping-selection | Admin recipe ingredient mappings use catalog product selection | STATUS (PARTLY MET) | option shows id, name, layout code; no price, no store identity, cannot clear selection | `admin-ui/src/RecipesPage.tsx` |
| admin-recipe-product-mapping-selection | Mapping search control exposes operational states | STATUS (PARTLY MET) | error state only; no loading, no empty state | `RecipesPage.tsx` (`searchMapping`) |
| admin-recipe-product-mapping-selection | Mapping confirmation uses product id as source of truth | STATUS (PARTLY MET) | UI also sends name/layout/store; backend ignores name and layout; lookup not store scoped | `RecipesPage.tsx` (`saveMapping`), `RecipeService.confirmMapping` |
| store-offers | Purpose | PURPOSE | Replaced "TBD" | `StoreOfferAdminResource.java`, `MobileOfferResource.java`, `OffersPage.tsx` |
| store-offers | Customer apps read the offers valid today | STATUS (NOT WIRED) | backend works with `released` gate; iOS app target has no reference to `StoreOffersEndpoint`/`StoreOffer`/`OfferStopRules` | `swift/.../Packages/IndooroKit/Sources/IndooroNetworking/StoreOffersEndpoint.swift`; tracked `add-ios-offer-stop-in-route` |
| mobile-offline-store-package | Purpose | PURPOSE | Replaced "TBD" | `MobileOfflinePackageResource.java`, `service/offline/` |
| mobile-offline-store-package | Store offline package manifest | STATUS (PARTLY MET) | `released` not checked (javadoc says so); not in any spec | `OfflinePackageService.java` |
| mobile-offline-store-package | Clients store the package as a verified set | STATUS (NOT WIRED) | `IndooroOfflinePackage` has no reference from the app target; tracked `add-ios-offline-store-package-client`, `add-ios-offline-store-detection-from-stored-packages` | `Packages/IndooroKit/Sources/IndooroOfflinePackage` |
| shopping-route-order | Purpose | PURPOSE | Replaced "TBD" | `MobileRouteResource.java`, `routing/route-order-rule.json` |
| shopping-route-order | The backend orders shopping stops as a tour on the walkable graph | STATUS (NOT WIRED) | no client calls it, app uses on-device `TourPlanner`; endpoint does not check `released` (uses `getCurrentLayoutWithEtag`) | `ShoppingRouteOrderService.order`, `IndooroNavigation/ShoppingStopResolver.swift` |
| shared-api | Shared HTTP contract is documented as OpenAPI | UPDATE + STATUS (PARTLY MET) | five access classes (added `role:admin\|region-manager`); authority statement: `openapi.yaml` hand-written, `api/openapi/indooro-mobile.yaml`, `schema.d.ts`, `types/api.d.ts` generated; access drift for `listAdminProducts`, `upsertAdminProduct`, `deleteAdminProduct`, `getAdminProduct`, `bulkImportAdminProducts`, `adminHealth`; 129 operations | `openspec/specs/shared-api/openapi.yaml`, `AdminProductResource.java`, `AdminResource.java` |
| shared-api | Client types are generated from the contract | UPDATE | names generator `scripts/export-mobile-openapi.mjs`, 20 `ios` operations | `scripts/export-mobile-openapi.mjs`, `api/openapi/indooro-mobile.yaml` |
| shared-api | Generated and reviewed contracts stay in parity | STATUS (PARTLY MET) | parity ignores `x-*`, descriptions, examples, response codes; 26 known diffs | `scripts/contract/check-parity.mjs`, `parity-known-diffs.json` |
| product-catalog-search | Store-aware catalog data is preferred | UPDATE | scenario "no store scope" rewritten to the fail-closed behaviour (newer requirement "Products belong to exactly one store" already says single store) | `OpenSearchService.applyReadScope` |
| product-catalog-search | Products belong to exactly one store | UPDATE + STATUS (PARTLY MET) | default-store rule stated with `indooro.catalog.default-store-code`, fail-closed fallback; legacy-document guard not applied to bulk and import-session apply | `ProductResource.effectiveStoreCode`, `LegacyDocumentGuard`, `AdminProductResource` |
| product-catalog-search | German product search handles compounds, umlauts, prefixes and synonyms | STATUS (PARTLY MET) | precision@3 >= 0.85 activation gate not implemented (`activateIndex` compares document counts, `force` overrides); alias switch met; 125 queries vs committed baseline | `OpenSearchService.activateIndex`, `SearchQualityTest`, `src/test/resources/search-quality/queries.csv` |
| product-catalog-search | Search latency target is documented | STATUS (UNVERIFIED) | no latency measurement in repo | `perf/budgets.json` |
| catalog-maintenance-operations | Product write endpoints maintain catalog documents | UPDATE | legacy paths are deprecated (Sunset 2027-05-28, successors) | `application.properties`, `ApiResponseHeadersFilter.java` |
| catalog-maintenance-operations | Admin product writes use protected catalog maintenance API | UPDATE | write roles are admin, region-manager, store-manager, store-editor within scope, store required; reads add store-viewer | `AdminProductResource.java` |
| catalog-maintenance-operations | Catalog health check is available for operations | UPDATE | requires role `admin` | `AdminResource.health` |
| catalog-maintenance-operations | Store staff can import product spreadsheets safely | STATUS (PARTLY MET) | CSV only (XLSX deliberately unsupported); legacy guard not applied to session apply | `ProductCsvImport.tsx`, `catalogCsv.ts`, `CatalogImportService` |
| catalog-maintenance-operations | The bulk endpoint validates layout codes against the active layout | STATUS (PARTLY MET) | validation exists; no legacy-document guard | `ProductBulkService.java` |
| pdf-catalog-import | Purpose | PURPOSE | said "planned"; Belegplan session import exists | `BelegplanImportService.java`, `PdfImportService` |
| pdf-catalog-import | Digital text-layer PDFs...; Half imports are avoided; Imported products preserve layout mapping fields; PDF imports are auditable | UPDATE | "planned PDF import pipeline" replaced by "PDF import pipeline (Belegplan import session and legacy conversion utility)"; requirement names kept | `BelegplanImportService.java` |

#### Unspecified implemented behaviour

- `LegacyDocumentGuard` (409 on writes while documents without `storeCode` exist): `backend/indooro_server/src/main/java/at/htl/service/LegacyDocumentGuard.java`
- Mobile rate limits: 20 plan requests per 10 min, 120 events per 10 min per client key, route-order 60 per 10 min; key is the client-controlled first `X-Forwarded-For` hop (bypassable): `backend/indooro_server/src/main/java/at/htl/config/MobileRateLimitFilter.java`
- `released` store gate: enforced in `MobileStoreService.listStores` and offers only; not applied to layout, by-beacon, offline package, route-order (in no spec of this group; store specs belong to another group)
- `size` clamping of product list/search (1..100 / 1..500) with the contract advertising min/max as validation: `ProductResource.java`
- `GET /api/admin/products` paged list parameters `sort`, `routable`: `AdminProductResource.listProducts`
- `storeId` upper-case normalisation: `OpenSearchService.normalizeStoreIdFilter`
- Catalog import limits not in spec text: 8 MiB body, 3 open sessions per store (the latter is specified), idempotency header: `CatalogImportService`
- `PUT /api/categories/{code}` and `createOnly` flag: `CategoryResource`
- Upsell `max-candidates` code default 50 vs `application.properties` 150: `UpsellSuggestionService` `@ConfigProperty`
- Dead code: `ingredient_synonyms` table, entity, repository (no references); `at.htl.DTO.ProductJson` duplicate
- Rate-limit-free, anonymous product search with fuzzy and n-gram queries: `ProductResource`
- `oasdiff-accepted-breaking.txt` ledger (2084 stale lines) for `check-breaking.mjs`: `api/openapi/oasdiff-accepted-breaking.txt`

#### Could not verify

- Whether production runs with `OPENAI_UPSELL_ENABLED=true` (k8s manifest says true; live state not checked).
- Whether legacy documents without `storeCode` still exist in the production index.
- iOS upsell numbers (10 prompts per session, 8 s cooldown, four-opportunity scenario) and request lifecycle behaviour: left unchanged, code not run.
- Shared-api requirement "Contract tests validate real and mocked responses": README states httpYac validates 2xx bodies in suites 01, 05, 06 only; mock validation in admin smoke not checked.
- Remaining detail requirements of catalog-maintenance-operations (apply batches of 500, STALE detection, rollback, availability row validation, retention) and pdf-catalog-import (stream cache caps, decoded-size guard, abandoned-parse meters): only constants spot-checked (10 000 rows, 3 sessions, 24 h, 10 min heartbeat, 50 % mass removal, 10 MiB/50 pages); rest left unchanged.
- Admin recipe mapping combobox accessibility and `price`/store display on a running page.
- Search latency, and the quality of the 125-query set outside the demo catalogue.

### Ledger g3-admin-web

| capability | requirement | action | what and why | evidence |
|---|---|---|---|---|
| admin-dashboard | (Purpose) | PURPOSE | Purpose said build-free static JS; now states live React SPA at /admin/next/, all cutover flags true, legacy only with ?legacy=1, Maven does not build SPA | `admin-ui/vite.config.ts`, `.../admin/route-cutover.js` |
| admin-dashboard | Admin navigation is role-aware | UPDATE | 5 roles; Produkte for all 5; Kategorien/Rezepte/Suchindex/Diagnose/Zugänge admin only; Änderungsprotokoll admin/RM/SM; scenarios replaced | `admin-ui/src/routes.ts` staffRoutes, candidateAccess |
| admin-dashboard | Admin navigation is role-aware | STATUS | PARTLY MET: store-viewer sees write controls on Beacons/Products | `BeaconsPage.tsx`, `ProductsPage.tsx` (no canWrite); active change hide-write-controls-for-store-viewer-on-beacons-and-products-pages |
| admin-dashboard | Admin UI bootstraps from the current-user endpoint | UPDATE | 401 shows "Sitzung abgelaufen" + sign-in button, no redirect; 403 shows "Zugriff verweigert" + identity; removed "Kein Zugriff auf diesen Workflow" | `main.tsx`, `PageState.tsx`, `ForbiddenIdentity.tsx` |
| admin-dashboard | Dashboard shows operational readiness in scope | UPDATE | quick actions include layout editor; audit panel admin only confirmed | `Dashboard.tsx` |
| admin-dashboard | Admin data tables expose defined columns... | STATUS | PARTLY MET: page size 20 (not 25/30); column/filter lists not re-checked | `StoresPage.tsx`, `ProductsPage.tsx`, `RecipesPage.tsx` |
| admin-dashboard | Destructive admin actions require confirmation | UPDATE+STATUS | dialog wording replaced; PARTLY MET: native window.confirm | `BeaconsPage.tsx`, `StoreDetailPage.tsx`, `RegionsPage.tsx` etc. |
| admin-dashboard | Admin bulk actions use explicit parse-then-commit flows | UPDATE | products go to /api/admin/products/bulk?storeCode in blocks; categories created one by one via POST /api/categories?createOnly=true (no /api/categories/bulk call); message wording generic | `catalogImportRunner.ts`, `CategoriesPage.tsx` |
| admin-dashboard | Admin forms validate before submitting | UPDATE | exact German messages not present in React admin; scenarios made generic. Field lists not re-verified | grep admin-ui/src |
| admin-dashboard | Layout editor distinguishes store mode and legacy mode | UPDATE | undo history 80 (not 50); validation function name | `editor/model.ts` MAX_HISTORY |
| admin-dashboard | Diagnostics page is admin-only | UPDATE | limit 50 for both logs (not 30); URL /admin/next/server-logs/ | `DiagnosticsPage.tsx` |
| admin-dashboard | Admin lists page, search, and filter on the server | UPDATE | scenario page size 25 -> 20 | `StoresPage.tsx` |
| admin-dashboard | Admin list input stays responsive | UPDATE | renamed "(legacy admin)"; DOM/action-registry/debounce applies to legacy admin only (no debounce in React pages) | `R/admin/app.js` |
| admin-dashboard | Admin dialogs are accessible | STATUS | PARTLY MET: only recipe editor has role=dialog; others native confirm | `RecipesPage.tsx` |
| admin-dashboard | Smoke-test mocks follow the shared contract | UPDATE | renamed "(legacy admin)"; legacy smoke server | `scripts/serve-admin-smoke.mjs` |
| admin-dashboard | Layout editor renders untrusted text as text | UPDATE | React escaping or legacy textContent | `admin-ui/src/editor` |
| admin-dashboard | Admin UI works under the Content-Security-Policy | UPDATE | covers React and legacy; CSP verified in application.properties | `application.properties` |
| admin-dashboard | Admin frontend supports a staged typed rebuild | UPDATE | rewritten to current state: flags all true, ?legacy=1 hatch | `route-cutover.js` |
| admin-platform-management | Admin Platform is the staff management surface | UPDATE | /admin/ redirects to React SPA, not "static Admin Platform" | `route-cutover.js` |
| admin-platform-management | Admin product management is available | UPDATE+STATUS | non-admin scenario replaced (Produkte visible to all roles); PARTLY MET store-viewer write controls | `routes.ts`, `ProductsPage.tsx` |
| admin-platform-management | Admin Platform uses real protected subpages | UPDATE | pages redirect to /admin/next/ | `route-cutover.js` |
| admin-platform-management | Admin navigation is role-aware across pages | UPDATE | matrix corrected | `routes.ts` |
| admin-platform-management | Rebuilt staff workflows preserve capability parity | UPDATE | product removed from admin-only list | `routes.ts` |
| admin-platform-management | Audit page in the Admin UI | UPDATE | path /admin/next/audit/ (no legacy page or redirect) | `candidate-paths.mjs` |
| store-layout-management | Store readiness report covers layout, products and beacons | UPDATE | all 5 roles; report is advisory, nothing checks verdict | `StoreReadinessResource.java`, `StoreLayoutAdminService` |
| store-layout-management | Editor supports version save, publish, and preview | UPDATE+STATUS | draft save always creates new version; PARTLY MET: no concurrent-draft detection, last writer wins, only publish has expectedActiveLayoutId | `StoreLayoutAdminService.java`; active change add-staged-store-readiness |
| store-layout-management | The publication history can be listed | UPDATE | roles now all 5 staff roles | `StoreLayoutAdminResource.java` class-level RolesAllowed |
| store-layout-management | Layout version history shows author, note and size | UPDATE | roles all 5 staff roles | same |
| customer-web-experience | (Purpose) | PURPOSE | added /showcase/, web-quality scope | `web-quality/`, `pilot-showcase/` |
| customer-web-experience | Customer finder and landing visual regressions fail CI | STATUS | PARTLY MET: web-quality gates backend index.html + /customer/ only; docs/index.html untested | `web-quality/server.mjs` |
| customer-web-experience | Public web accessibility violations fail CI | STATUS | PARTLY MET: same | same |
| ui-quality | (Purpose) | PURPOSE | TBD replaced | `design-tokens/` |
| ui-quality | Web applications consume generated CSS tokens | STATUS | PARTLY MET: legacy admin CSS and docs/index.html do not use tokens | `design-tokens/build.mjs` outputs |
| admin-ui-e2e | (Purpose) | PURPOSE | TBD replaced | `admin-ui/tests/e2e/` |
| admin-ui-bundle-gate | (Purpose) | PURPOSE | TBD replaced | `admin-ui/scripts/` |
| admin-ui-bundle-gate | Editor code is split into dependency-ordered chunk groups | UPDATE | group list now includes editor-store (exists in code) | `chunk-groups.mjs` |
| editor-floorplan-underlay | (Purpose) | PURPOSE | expanded to cover all requirements | |
| editor-floorplan-underlay | Optional vector PDF stage follows the same rules | STATUS | OPEN DECISION: no PDF code; SVG only | `admin-ui/src/editor` |

No REMOVE or MERGE: the archive merge left no duplicate requirement pairs in these specs; the three rebuild requirements at the end of admin-dashboard were reworded, not removed. Requirements held for the legacy admin only were labelled, not deleted.

#### Unspecified implemented behaviour
- Access assignments page `admin-ui/src/AccessAssignmentsPage.tsx` (`/api/admin/access-assignments`): no requirement in main specs.
- Offers page `admin-ui/src/OffersPage.tsx` and store offers admin (`StoreOfferAdminResource`): admin side not in these specs (store-offers spec may cover backend).
- Readiness page `ReadinessPage.tsx` is partly specified (store-layout-management); anchors/QR print page `AnchorPrintPage.tsx` has no requirement in my specs.
- Catalog import sessions (preview/apply/rollback) `CatalogImportSessionPanel.tsx`, Belegplan PDF import `BelegplanImportPanel.tsx`, product availability dialog `ProductAvailabilityDialog.tsx`.
- Layout plan review overlay `PlanReviewPanel.tsx`, coverage overlay `coverage.ts` (partly beacon-placement-planning), global search-index page covered.
- Theme switch `ThemeControl.tsx`.
- Role helpers `canWrite`, `canManageStore`, `canManageOffers` in `admin-ui/src/routes.ts`: store-editor cannot update/archive the store, offers only for admin/RM/SM.
- Setup checklist is pure frontend derivation (`storeSetup.ts`), consistent with its requirement; no backend support.
- Release gate enforcement scope: `released` is checked only in `MobileStoreService` list and mobile offers; layout, by-beacon, offline package and route-order do not check it. The admin-platform-management requirement only claims the list, so no status note was added.
- Layout editor state in localStorage (`localDraft.ts`, 30 days, 2M chars) is specified; server autosave does not exist.
- `web-quality/` package, `docs/guides/ui-quality-gates.md`: ui-quality covers tokens only; a11y gates (admin, showcase, web-quality) are specified in admin-platform-management and customer-web-experience; the nightly iOS accessibility audit workflow (`.github/workflows/ios-a11y-audit.yaml`, failing since 2026-12-05) is in no spec.
- Legacy customer finder JS A* route (`customer/route.js`), showcase A* copy: duplicated routing, no spec.
- Marketing landing `docs/index.html` (GitHub Pages): no requirement except via the "landing" gates above.

#### Could not verify
- admin-dashboard table column/filter/sort lists for React pages (only page size checked).
- admin-dashboard form field lists (store/beacon/product/recipe validation) against React pages.
- admin-dashboard "Admin mutations report failures": danger toast text not verified.
- admin-platform-management "Store detail page guides the operator" step list and link to `MARKT_EINRICHTEN.md` (code derives from read endpoints, order not checked).
- admin-platform-management "Direct navigation after create" (store create goes to detail page with notice).
- admin-ui-bundle-gate "Total JavaScript and CSS budgets follow decision D-14": reset after the seven blocked changes not checked (needs a build); budget totalJS 805000 differs from the 640879 in the scenario.
- `docs/guides/ui-quality-gates.md` says admin and showcase axe run at 390 and 1440 only and showcase a11y is not in CI test:e2e; code: `pilot-showcase/package.json` test:e2e includes `--project=a11y`, `admin-ui/tests/browser/a11y.spec.ts` loops 1440/768/390 (web.md). The doc is stale; not a spec issue.
- Line-level check that Dashboard for region-manager does not request /api/admin/logs: confirmed (admin-only call in `Dashboard.tsx`).
- Customer finder unknown-store fallback and anchor handling (covered by `customer-finder.spec.mjs`, not run).

### Ledger g4-ios-app

| capability | requirement | action | what and why | evidence path |
|---|---|---|---|---|
| ios-client-architecture | Purpose | PURPOSE | "five-tab shell" now "feature-profile tab shell (4 pilot / 5 full)" | `indooroApp/Views/Main/ContentView.swift` |
| ios-client-architecture | iOS build baseline is declared | UPDATE | build scenario now names swift-openapi-runtime/generator and `-skipPackagePluginValidation` | `Packages/IndooroKit/Package.swift`, `.github/workflows/ios.yaml` |
| ios-client-architecture | App shell uses a five-tab navigation | UPDATE | states both profiles, pilot ships, 4 tabs; light scheme (dark only Debug test arg); scenarios split pilot/full | `Info.plist`, `ContentView.swift`, `AppEnvironment.swift`, `UITestSupport.swift` |
| ios-client-architecture | Start dashboard summarizes the shopping context | UPDATE | recipe entry card only in `full` | `HomeDashboardView.swift` |
| ios-client-architecture | Feature stores are owned by the root view | UPDATE | `UpsellSuggestionStore` -> `UpsellModel`; root view syncs on `layoutRevision`/list revision only (position sync in `NavigationSession.attach`) | `ContentView.swift` |
| ios-client-architecture | Cross-tab navigation actions are centralized | STATUS | PROFILE full ONLY for upsell parts | `UpsellModel.swift` |
| ios-client-architecture | Runtime permissions are declared | UPDATE | scenarios: authorization requested on switch to "Mit Ortung", not at init | `BeaconManager.requestLocationAuthorizationIfNeeded` |
| ios-client-architecture | Pilot flows are covered by UI tests in fixture mode | UPDATE | UI tests use `scripts/dev/mock_mobile_api.py` on 127.0.0.1:18090; CI branches main/eng/integration | `MCindooroAppUITests/UITestSupport.swift`, `ios.yaml` |
| ios-client-architecture | iOS layout and copy consistency | UPDATE | light mode only in shipped app | `UITestSupport.colorScheme` |
| ios-client-architecture | Main iOS screens are audited for accessibility | STATUS | PARTLY MET: nightly audit failing since 2026-12-05 on zone labels | `.github/workflows/ios-a11y-audit.yaml` |
| ios-backend-integration | iOS app targets the LeoCloud API base URL | UPDATE | stable local list UUID `shoppingListId` named as the one client-generated id (resolves tension with swift-client) | `UpsellModel.swift` |
| ios-backend-integration | iOS app consumes a fixed set of anonymous routes | UPDATE | adds `GET /products/{productId}` (study mode); upsell routes `full` only; by-ids/offers/offline code not called | `Views/Study/StudySessionView.swift` |
| ios-backend-integration | Upsell timeouts / payload / events | STATUS | PROFILE full ONLY (3 notes) | `UpsellModel.swift` |
| ios-backend-integration | By-ids request refuses more than 100 ids | STATUS | NOT WIRED: no app caller | `ProductEndpoints.swift`, no ref in `indooroApp/` |
| ios-backend-integration | All iOS requests validate HTTP status | STATUS | PARTLY MET: BeaconManager builds URLs, uses `LegacyGETEndpoint`; generated OpenAPI types only in contract tests | `BeaconManager.swift`, `LegacyGETEndpoint.swift` |
| ios-product-planning | all | none | checked search thresholds, sizes 80/500, categories, 7-item preview: match | `ShoppingFeatureViews.swift` |
| ios-recipe-experience | all 8 requirements | STATUS | PROFILE full ONLY (tab hidden in pilot) | `ContentView.swift` |
| ios-store-map-experience | Purpose | PURPOSE | upsell preloading marked `full` | |
| ios-store-map-experience | Map tab switches between store overview and indoor map | UPDATE | adds opened-store retention (#626), tour store, offline copy; pilot detection only suggests | `StoreMapPage.swift` (`openedStoreID`, `stillShowsOpenedStore`) |
| ios-store-map-experience | Manual store selection loads the store layout | UPDATE | upsell authorization only in `full` | `StoreMapPage.selectStore` |
| ios-store-map-experience | Indoor view header and search | UPDATE | redesign #623: floating bar, "Ersatzplan", "Produkt suchen", "Keine Produkte gefunden" | `StoreMapPage.swift` |
| ios-store-map-experience | Indoor map renders the layout to scale | UPDATE | whole-store fit, min zoom = overview zoom, `maximumStartZoom`, z-order incl. shelves 60 | `MapView.swift` |
| ios-store-map-experience | Layout elements are drawn with zone styling | UPDATE | shelf titles removed (`showsTitle: false`); zone labels instead; mode names | `MapView.swift` |
| ios-store-map-experience | Target card offers route and planning actions | UPDATE | now two-detent product panel and route panel ("Route beenden"); Gang/Regal metrics gone | `StoreMapPage.productPanel` |
| ios-store-map-experience | Tour panel controls the active shopping session | UPDATE+STATUS | strings "Artikel ohne Regalposition"; upsell part PROFILE full ONLY | `ShoppingFeatureViews.swift` |
| ios-store-map-experience | Map tab preloads upsell plans | STATUS | PROFILE full ONLY | `UpsellModel.preloadPlan` |
| ios-store-map-experience | Settings sheet | UPDATE+STATUS | "Ortung"/"Mit Ortung"/"Ohne Ortung", study entry, tap toggle Debug only; AR section PROFILE full ONLY; start in "Ohne Ortung" | `SettingsSheet.swift` |
| ios-store-map-experience | Map taps / Shelf location / Ich bin hier / Untrusted positions | UPDATE | banner -> position chip "Festlegen" with menu (Ich bin hier, QR-Code scannen); mode names; panel wording | `StoreMapPage.positionControl` |
| ios-store-map-experience | One readable label per zone | STATUS | PARTLY MET: a11y nightly fails on labels | `MapZoneLabels.swift` |
| mobile-shopping-lists | Shopping lists persist in versioned local storage | UPDATE | file `Application Support/ShoppingLists/lists.json` (debounced, .bak), one-time migration from UserDefaults keys | `ShoppingListRepository.swift` |
| mobile-shopping-lists | 6 recipe-sourced requirements | STATUS | PROFILE full ONLY | `ContentView.swift` |
| mobile-shopping-lists | 2 upsell requirements | STATUS | PROFILE full ONLY | `UpsellModel.swift` |
| mobile-ar-navigation | all 9 requirements | STATUS | PROFILE full ONLY; alignment requirement also notes `manualAlignment` never supplied; no automated test | `SettingsSheet.swift`, `ARNavContainerView.swift` |
| swift-client | Purpose | PURPOSE | "strict-concurrency baseline" | |
| swift-client | Platform feature inventory | UPDATE | swift-openapi-runtime/generator are the only third-party packages | `Packages/IndooroKit/Package.swift` |
| swift-client | Customer data stays on the device | UPDATE | list UUID stable; session id always null | `UpsellModel.swift` |
| swift-client | Concurrency debt must not grow | UPDATE | 120-diagnostic baseline obsolete; app target Swift 6, strict complete, MainActor default | `project.pbxproj` |
| swift-client | API base URL and timeouts | UPDATE | per-endpoint timeouts 10/15/20/25 s (was "at most 15 s"); host literal also in xcconfig/APIEnvironment | `IndooroNetworking/*Endpoints.swift` |
| mobile-store-detection | iOS applies store lookup results to the layout | UPDATE | profile split: full loads layout, pilot only alert "Filiale erkannt ... öffnen?" and only if no store active | `BeaconManager.applyDetectedStore` |
| mobile-store-detection | iOS refreshes store-detection beacon identities | STATUS | PARTLY MET: lookups only after "Mit Ortung" (off at start) | `BeaconManager.swift` |
| mobile-store-detection | iOS app consumes beacon-based store lookup | UPDATE | profile qualifiers | same |
| pilot-study-mode | Purpose, export | PURPOSE/UPDATE | implementation paths; header reference `StudyFormat.header` instead of "this change's design" | `StudyModels.swift` |
| qr-anchor-positioning | Purpose | PURPOSE | implementation paths | |
| pilot-evaluation | Purpose, inputs | PURPOSE/UPDATE | tool path `scripts/pilot-eval/`; input format reference | |

REMOVE: none. MERGE: none.

#### Unspecified implemented behaviour
- `AppRouter`, `AppDependencies` (`indooroApp/App/`); `appDependencies` env value is never read.
- Introduction sheet `PilotIntroduction` is specified in swift-client; Debug settings (Funktionsprofil, recorder, Gangvertrauen) only partly.
- `LegacyGETEndpoint` (`indooroApp/Utilities/LegacyGETEndpoint.swift`).
- Arrival suggestion banner "Bist du bei ..." exists in specs (mobile-shopping-lists); `StoreMapPage` double-tap zoom and overview button in `MapView.swift` ("Ganzen Markt zeigen" is specified, double-tap is not).
- One-time tap hint ("Tippen setzt ...") on the map (`StoreMapPage.showTapHintBriefly`).
- Library code merged but not called by the app and without wiring requirement text here: `GuidanceBannerView`, `StoreOffersEndpoint`/`OfferStopRules`, `IndooroOfflinePackage`, `StoreEntryTracker`, device RSSI offsets, `LayoutRepository`.
- Store release gate gap (by-beacon and layout routes ignore `released`): backend, belongs to the backend group; mobile-store-detection "Mobile store list includes active stores only" does not mention it.
- Persisted UI state `StoreMapPage.openedStoreID` (static, survives view lifetime).

#### Could not verify
- Real behaviour of whole-store camera and zone labels on device (only label layout has unit tests).
- AR requirement details (marker/HUD constants checked only for 4 render defaults, texts not re-checked).
- ios-recipe-experience internals (texts, thresholds): not checked individually; only profile gating verified.
- mobile-shopping-lists arrival-suggestion radius/dwell and active-stop requirements: not re-checked.
- User marker animation timing (spec 0.5 s; code shows `.easeInOut(duration: 0.16)` for heading, position animation not located) in "User marker shows heading only when reliable": left unchanged.
- Nightly a11y failure and AUD-08 status taken from the reports, not rerun.

### Ledger g5-positioning

Finding: `mobile-positioning-navigation` was already merged with the later delta (`fix-positioning-pipeline-defects`) correctly. The requirements "Positioning pipeline parameters have documented defaults", "RSSI samples are windowed and filtered per beacon", "iBeacon ranging measurements are stabilized" and "Displayed position suppresses implausible jumps" match `StabilizedNavigationConfig` and the pipeline (checked every constant: 0.35/1.2/2.0/6.0/3/0.35-11/2.8/-72/2.0 s time constant/0.85/0.55/alpha 0.46-0.18/2.5 m/s/0.85/3/1.275/1.5/3.0/4.0 m/2.5 s/0.01/50/0.35/0.55). No MapMatcher, display filter, state machine, 20 Hz prediction, compare CLI, Kalman-default or 8 m/6 s/20 s reroute text remains in the spec. The report text in ios-positioning.md section 5.1 was written against the pre-archive spec. A* determinism, turn penalty, nearestNode tie-break and graph geometry rules confirmed in code, not touched.

| capability | requirement | action | what and why | evidence |
|---|---|---|---|---|
| mobile-positioning-navigation | iBeacon ranging is the primary BLE mode for MVP | STATUS (PARTLY MET) | positioning is off at app start; only the settings picker enables ranging/scan | `swift/indooro-EinkaeuferFinal/indooroApp/Managers/BeaconManager.swift` `trackingMode`, `setTrackingMode` |
| mobile-positioning-navigation | Positioning is smoothed and confidence-aware | UPDATE (scenarios) + STATUS (NOT WIRED) | scenarios named map matching and sensor prediction, both gone; motion-aided mode exists but app never feeds steps/heading, flag off | `StabilizedNavigationConfig.swift` `MotionConfig`, `PositioningPipeline.motionAid`, `BeaconManager.startMotionUpdates` |
| mobile-positioning-navigation | Routes recalculate when the user leaves the path | UPDATE | removed a misplaced duplicate scenario "Android support is requested" (same scenario stays in "Mobile platform scope is iOS first") | spec |
| mobile-positioning-navigation | Off-route rerouting is rate-limited | STATUS (PARTLY MET) | name kept (active change add-reroute-on-deviation MODIFIES it by name); code has no rate limit; extra aisle gate exists only with the DEBUG-toggled flag | `NavigationSessionCore.evaluateOffRoute`, `aisleEvidenceHolds` |
| mobile-positioning-navigation | Walkable graph is derived from the layout grid | UPDATE + STATUS (PARTLY MET) | non-blocking set now defers to spatial-store-model (beacon, entrance, anchor, poi); iOS exempts anchor but not poi; A* wording points to turn penalty requirement | `IndoorGraph.swift` `footprintCells` |
| mobile-positioning-navigation | Elements without usable geometry block no cell | UPDATE | dropped the stale parenthesis "(every element except beacon and entrance)" | `IndoorGraph.hasUsableGeometry` |
| mobile-positioning-navigation | Recordings carry anonymous session metadata | STATUS (NOT MET) | app writer emits `/2` without origin | `NavigationReplay.swift` `RecordingMetadata.schema` |
| mobile-positioning-navigation | Each beacon uses one measurement source at a time | UPDATE | scenario said "RSSI Kalman filter"; default filter is the time-constant filter | `StabilizedNavigationConfig.filterKind` |
| positioning-strategy | (Purpose) | PURPOSE | was TBD | |
| positioning-strategy | The strategy is selected by configuration and the default does not change | UPDATE | added fact: shipped Info.plist sets no key, release runs only trilateration, gridBayes practically DEBUG only. Resolution order, unknown-id fallback, exit code 2 confirmed | `AppEnvironment.positioningStrategyID`, `PositioningStrategyID.resolveForApp`, `PositioningStrategyRegistry` |
| positioning-strategy | The app obtains its strategy from the registry | STATUS (UNVERIFIED) | device before/after walk scenario has no real recording; parity only synthetic | `BeaconManagerAdapterParityTests` |
| recording-format | (Purpose) | PURPOSE | was TBD | |
| recording-format | Writers emit the origin that matches their data | STATUS (NOT MET) | iOS recorder still `/2`, no origin; Python generators conform | `RecordingMetadata.schema`; `scripts/field/make_synthetic_recordings.py`; archived `extend-recording-format-provenance` task 7.1 open |
| replay-binary-provenance | (Purpose) | PURPOSE | was TBD; requirements match `BuildStamp.swift`, `main.swift --version`, `scripts/ci/stamp-replay-build.sh` | |
| swift-core-property-testing | (Purpose) | PURPOSE | was TBD; requirements not re-verified in detail | |
| swift-spatial-conformance | (Purpose) | PURPOSE | was TBD | |
| swift-spatial-conformance | The coverage of the Swift runner is stated | STATUS (PARTLY MET) | line and TESTING.md still say aisles/aisleAt not derivable, but `SpatialAisles` + `SpatialAisleVectorTests` exist; only entrances uncompared | `SpatialGridVectorTests.coverageLine`, `SpatialAisleVectorTests` |
| swift-navigation-core-portability | (Purpose) | PURPOSE | was TBD | |
| swift-navigation-core-portability | Portable navigation targets build without Apple-only frameworks | UPDATE + STATUS (PARTLY MET) | removed `compare-positioning`; manifest set now lists the real portable targets; "six test targets" now "all ten"; local macOS `swift test` fails (fixture path, Xcode 27.2) | `Package.swift` `coreOnly`, `TestFixtures.directory`, execution.md |
| swift-navigation-core-portability | Engine sources and test helpers exist once | UPDATE (scenario replaced) | scenario "Root package still compares pipelines / IndooroPositioningCompareTests" removed with `Positioning/Compare` in #611; replaced by a check that the root package consumes the product. Duplicate scan: no identical Swift test files (checked) | root `Package.swift` |
| spatial-store-model | (Purpose) | PURPOSE | was TBD | |
| spatial-store-model | Blocking depends on the element type | STATUS (NOT MET) | iOS blocks `poi` (registered divergence); backend `StoreReadinessEvaluator.blockedCells` older rule | `IndoorGraph.footprintCells`, `SpatialGridVectorTests.knownDivergences` |
| spatial-store-model | Walkable cells and graph | STATUS (PARTLY MET) | iOS graph/access cells/aisles ignore layout `boundary` | `AccessCells.swift`, `SpatialAisles.swift`, runner skip "no outline rule" |
| spatial-store-model | Divergences of existing implementations are recorded | STATUS (PARTLY MET) | `spatial/DIVERGENCES.md` stale (see doc fixes) | tools.md section 5 |

Counts: PURPOSE 6, UPDATE 8 (incl. 2 with status), STATUS 11, REMOVE 0 requirements (1 scenario replaced, 1 duplicate scenario removed), MERGE 0.

#### Doc fixes needed (not edited)
- `spatial/DIVERGENCES.md`: stale. Backend/Editor rows say anchors and poi block, but `SpatialModel.java` and `admin-ui/src/editor/reachability.ts` exempt them (only `StoreReadinessEvaluator.blockedCells` and `coverage.ts` keep the old rule); Lab/Sim rows say adoption pending although `tools/beacon-lab/src/spatial/spatialModel.ts` and `tools/sim-lab/indooro_sim/spatial.py` exist; iOS row claims `add-grid-bayes-position-estimator` will stop `poi` blocking (no such task).
- `swift/indooro-EinkaeuferFinal/TESTING.md`: still mentions `PositioningCompare`/`compare-positioning`; says Swift has no aisle derivation (see `SpatialAisles`).
- `docs/engineering/FACTS.md` line ~37: "`Positioning/Engine` is a verbatim copy" (deleted in #611).
- `swift/indooro-EinkaeuferFinal/Package.swift`: `"Positioning"` in `exclude` is a dead entry (code, not doc).
- `swift/.../Tests/IndooroNavigationTests/SpatialAisleVectorTests.swift` lists divergence `invalid-size-ignored-and-missing-size` ("iOS does not ignore non-positive sizes"), but `IndoorGraphBuilder.hasUsableGeometry` ignores them and TESTING.md says it conforms (test table probably stale; not verified by run).
- `recording/README.md` line 4 points to `openspec/specs/recording-format`; this now exists (OK), but check the wording "after archiving".
- `docs/pilot-readiness/hardware/POSITIONING_DECISION.md`: fine (proposal, team confirmation empty).
- `docs/archive/NAVIGATION_REVIEW.md` / `swift/.../NavigationFixtures/BASELINE.md`: BASELINE note on hash-order nondeterminism is historical (A* tie-break is total).

#### Unspecified implemented behaviour
- Positioning off at app start (`BeaconManager.trackingMode = .debugNoBeacons`); covered only as a status note.
- `gridBayes` strategy (`IndooroNavigation/GridBayes/*`), DEBUG-selectable; spec only in active change `add-grid-bayes-position-estimator`.
- Positioning quality, halo, aisle tracker and aisle posterior (`PositionQuality.swift`, `AisleTracker.swift`, `NavigationSession.positionQuality`); published, no view reads it; spec only in active change `use-aisle-confidence-in-navigation`.
- Guidance model and banner (`Guidance*.swift`, `GuidanceBannerView.swift`); not wired; active changes `add-guidance-instructions-model`, `add-ios-guidance-banner-ui`.
- Store entry tracker (`IndooroNavigation/StoreEntry/`); not wired; active `add-store-entrance-detection`.
- Device RSSI offsets (`DeviceRSSIOffsets.swift`, `DeviceCalibratedStrategy.swift`, CLI `indooro-device-offsets`); CLI/replay only; active `add-device-rssi-offset-calibration`.
- Tour planning (nearest neighbour + 2-opt, `TourPlanner.swift`) beyond "Tour route has an origin" (only the 2-opt constants are in the defaults requirement).
- Shadow engine `PositioningEngine` behind `IndooroShadowPositioning` (default false), with duplicate `StoreDetectionService`/`LayoutRepository`.
- `PositionEstimate.display`/`parametersOrigin`/`solverResidualMeters`/`geometryScore` fields (not in the positioning-strategy field list).
- `indooro-device-offsets` CLI and `DeviceOffsetsCommand`.
- Scripts `scripts/field/*` (import, walk report, tune thresholds) have no capability beyond `field-recording-validation`.

#### Could not verify
- No spec value for "~1 m accuracy" exists in the spec any more; "Positioning quality targets are explicit" correctly promises no metre accuracy. No real beacon measurement in the repo; all replay figures synthetic.
- swift-core-property-testing: individual property claims (UUID, parser, geometry, filter invariants), the "+24 tests / <20 s" budget, and `property-regressions.json` replay were not run or read in detail.
- swift-navigation-core-portability: the count 402 and the 200 guard were not re-run; `swift-linux.yaml` trigger paths match the spec (and add `recording/schema/truth-at-time-vectors.json`, `spatial/vectors/**`, replay steps; superset).
- positioning-strategy: replay JSON key list, exit code 3, SHA-256 without CryptoKit, `positioning_verdict.py` "nicht berechenbar" scenarios checked only by presence of the strings, not by running tests.
- recording-format: Lab import behaviour (`real` mapping, shadow info message) not re-read; schema/sample counts not recounted.
- mobile-positioning-navigation: heading, manual calibration, product-target resolution, layout cache ("Offline-Kopie vom"), fixture-generator constants and "Position stages" read only at symbol level, not line by line. German status strings `lowConfidenceMessage` and `positionUnknownMessage` confirmed.
- Whether `spatial-store-model` entrance/access/aisle rules hold in every adopter beyond the registered poi divergence.

### Ledger g6-labs (wave 2, spec correction)

Counts: PURPOSE 16, UPDATE 4, STATUS 8, REMOVE 0, MERGE 0. All 16 specs pass `validate --strict`.

| capability | requirement | action | what and why | evidence |
|---|---|---|---|---|
| all 16 | Purpose | PURPOSE | TBD replaced (beacon-placement-planning: incomplete text replaced). Each Purpose names directory and class (research tooling vs pilot tooling) and says outputs are simulated/synthetic | tools.md section 1 |
| positioning-lab | Lab algorithms stay approximations and are described as such | UPDATE | "in this change" wording removed; states algorithms are independent re-implementations, not iOS ports, no numeric parity | `tools/beacon-lab/docs/ALGORITHMS.md` Rolle |
| synthetic-store-generation | The generator does not change the benchmark generator or product layouts | UPDATE | "The change SHALL NOT edit tools/sim-lab/benchmark/**" was false after `benchmark-store-families`; rewritten as a runtime independence rule | `tools/sim-lab/benchmark/corpus.json` suite store-families; `indooro_sim/storegen/__init__.py` |
| recording-anonymisation | Default anonymisation output does not change (+2 scenarios) | UPDATE | "before this change" replaced by the free-text-only baseline (wording only) | `scripts/field/anonymize_recording.py` |
| external-ble-datasets | Downloads are restricted, verified and safe to extract | STATUS NOT MET | all checksum pins in registry are null, fetch refuses `E_CHECKSUM_UNPINNED`; nothing downloaded | `tools/sim-lab/datasets/registry.json`, `indooro_sim/datasets/fetch.py` |
| external-ble-datasets | Verification gates conversion and calibration | STATUS NOT MET | verify cannot pass without pins, so real-data convert/calibrate cannot run | same |
| external-ble-datasets | Converters write indooro-recording/3 ... | STATUS UNVERIFIED | fixtures only, no real UJI/Pascacio/UCI conversion | archived change tasks 3.6 open |
| external-ble-datasets | The calibration report compares the simulator with real data ... | STATUS UNVERIFIED | never run on real data; committed UJI numbers come from `experiments/uji_library.py`, not from `simlab dataset calibrate` | `docs/engineering/research/beacon-signal/uji_library_results.json` |
| external-ble-datasets | A static-point benchmark mode ... | STATUS UNVERIFIED | `external-static` never run on real converted units | tasks 5.3, 7.2 open |
| beacon-plan-evaluation | The report carries an evidence envelope for staged readiness ... | STATUS NOT WIRED | producer exists (`plan_eval/evidence.py`), no consumer; tracked `add-staged-store-readiness` | grep: only admin-ui fixtures contain `coverage-planned` |
| ble-channel-model | Conformance vectors for the deterministic mean model | STATUS PARTLY MET | sim-lab rounds half up on 2 quantisation vectors (declared divergence) | `channel/README.md` Declared divergences, `observation.py` |
| field-recording-validation | Import and analysis refuse recordings with timeline errors | STATUS UNVERIFIED | CI uses `stub_swift.py`; chain with real `indooro-replay` not proven | `.github/workflows/field-tools.yaml` header |

#### Unspecified implemented behaviour
- `tools/beacon-lab` UI pages not described one by one (heatmap pages, map editor, report preview): only the behaviours listed in positioning-lab are specified; the main spec now has 51 requirements, so the brief's "few requirements" is outdated (checked: import, calibration, algorithms, metrics, replay, report, CLI, benchmark viewer are all specified).
- `scripts/field` tools without a spec: `compare_positioning.py`, `positioning_verdict.py`, `evaluate_field_day.py` (only their timeline-error refusal is specified), `walk_report.py`, `analyze_walk.py`, `check_testroom_beacons.py`, `fetch_layout.py`, `tune_quality_thresholds.py`, synthetic recording makers.
- Swift `indooro-device-offsets` CLI and `indooro-replay` (no capability spec in this group).
- `tools/sim-lab/experiments/*` research scripts and `indooro_sim/estimators.py` prototype (only labelling is specified in simulation-lab).
- `scripts/pilot-eval`, `scripts/pilot-data`, `scripts/ops`, `scripts/dev` (other groups).
- `simlab layoutgen` is covered only by positioning-benchmark "Generated scoring layouts".

#### Could not verify
- Brief item "beacon-lab golden test `src/channel/golden.test.ts` failed locally under Node 24 (CI Node 22 green)": not touched in any requirement. ble-channel-model "Adoption preserves generator output" relies on these golden hashes; locally 2 hashes differ (execution.md section 2); cause UNVERIFIED.
- positioning-benchmark: baseline revision 1 was produced locally (BASELINE.md); where revisions 2 and 3 were produced is not recorded. Put into Purpose, no status note.
- GridBayes: not baselined (`baseline.json` has trilateration and weightedCentroid only); gate requirements of GridBayes live in `grid-bayes-position-estimator` (not this group). No requirement here claims a GridBayes pass.
- Scenario count: sim-lab README "21 catalogue scenarios" is correct (`simlab describe scenarios` prints 21: 13 base, 3 crowd, 5 motion); tools.md item 6 (25) counted directories. simulation-lab lists 13 required scenarios, no contradiction.
- Not checked line by line: simulation-sensitivity-studies, benchmark-html-report, simulation-motion, simulation-crowd scenario numbers, beacon-placement-optimization stage details, positioning-lab UI scenarios (demo campaign counts, replay speeds).
- positioning-lab "no second aisle segmentation in the Lab" not re-run; `tools/beacon-lab/src/planning/walkable.ts` keeps an older blocking list (spatial adoption partial, tools.md section 2), which concerns walkable cells, not aisle segmentation.
- beacon-placement-planning: editor coverage counts vs Python planner rely on shared vectors; `admin-ui/src/editor/coverage.ts` still uses the older walkable rule (per spatial/DIVERGENCES.md, stale); not re-checked.
- Archive-time phrases left as is: benchmark-store-families "Adding the suite leaves the existing suites unchanged"; simulation-crowd "byte-identical to the output of the lab before this change"; simulation-motion likely similar. They read as history; consider rewording in a later pass.

## Independent final review (2026-12-12)

Two fresh agents without project knowledge checked the result.

- Cold-start test, ten concrete tasks using only `AGENTS.md` and `docs/agents/`: 5 pass, 4 partial, 1 fail (the store release gate was missing from the knowledge base). All reported gaps were closed in the knowledge-base pages.
- Adversarial audit against code, about 115 sampled claims: 10 wrong. Corrected: the weakened "confirmation in a dialog" requirement in `admin-dashboard` was restored to its original text; the upsell AI-first note now names the deterministic complement table; the `ios-backend-integration` note, a new `pilot-study-mode` note, FSD FR-029, FR-091, FR-092, FR-102, FR-106, FR-108 and OP-01, and three rows in `docs/agents/STATE.md` and `KNOWN-ISSUES.md`.
- Not checked by the audit: recording anonymisation, pilot evaluation and replay-binary provenance code; anything that needs a device, a live cluster or GitHub settings.

An error rate of roughly one in eleven sampled claims means the remaining unsampled status values can still contain errors of the same kind. Treat `Stand` values and status notes as reviewed pointers, and check the named code before relying on one.

## Documentation folders and agent benchmark (2026-12-12, second pass)

**Folders.** `documentation/` and `presentations/` are dissolved. Living how-to pages are in `docs/guides/`, superseded documents in `docs/archive/`; `docs/README.md` is the map. 400 files moved, references in 54 files rewritten. Left in place on purpose, because scripts, tests or contract files name them: `docs/admin-rebuild/`, `docs/engineering/`, `docs/pilot-readiness/`, `docs/audit/`, `docs/RUNBOOK.md`, root `DEPLOYMENT.md` and `HANDOFF.md`. References inside `openspec/changes/archive/` were not rewritten (history).

**FSD coverage.** The FSD has 136 functional requirements that point to 45 of the 77 OpenSpec capabilities. The other 32 are technical capabilities (tests, CI, simulation, tools, contracts) and are listed in FSD section 9 as outside its scope. Status of the 136 after the state check below: 75 `erfüllt`, 26 `umgesetzt, ungeprüft`, 14 `nur Profil full`, 12 `teilweise`, 8 `nicht verdrahtet`, 1 `offen` (before: 65, 46, 10, 7, 7, 1).

**Agent benchmark.** Eleven questions, each answered once by a small model (Haiku) with the knowledge base (this branch) and once without (checkout of `57ba5533`). Measured: tool calls, wall time, tokens, and correctness judged against code.

| Question set | Condition | Correct | Tool calls | Time | Tokens |
|---|---|---|---|---|---|
| 8 code-location questions | with knowledge base | 8 of 8 | 30 | 108 s | 659k |
| 8 code-location questions | without | 8 of 8 | 30 | 115 s | 636k |
| 3 project-state questions | with knowledge base | 3 of 3, complete | 10 | 41 s | 256k |
| 3 project-state questions | without | 1 complete, 1 incomplete, 1 partly wrong | 12 | 61 s | 268k |

Reading: for plain "where is this code" questions the knowledge base gives no measurable speed gain; the code is named well enough for search. The gain is on questions about state (what is wired, what is proven, what is contradictory): about one third less time and no wrong answers, where the run without it named four used types as unused and missed four of eight unwired features.

Limits: one run per question, one model, eleven questions, four of them similar to the earlier cold-start test that the pages were corrected for. The baseline agents may have seen `AGENTS.md` through automatically loaded project instructions. This is an indication, not a reliable measurement.

## FSD reconstruction and state check (2026-12-12, third pass)

**Reconstruction.** Four agents saw only `AGENTS.md`, `docs/agents/` and `openspec/`; the FSD, this record, the code and the git history were blocked. Content: given only the FSD section headings, they found 110 of the 136 requirements, 18 more partly, and missed 8 (FR-005, FR-030, FR-048, FR-051, FR-068, FR-080, FR-085, FR-105). State: given title and content, they gave the same `Stand` for 76 of 136 (56 %). All 18 requirements marked `nur Profil full`, `nicht verdrahtet` or `offen` matched; the 60 differences were almost all between `erfüllt`, `umgesetzt, ungeprüft` and `teilweise`.

**State check.** Every one of the 60 differences was judged against code, tests and CI workflows (one agent per area, file and line evidence). Result: the FSD value was right in 18, the reconstruction in 28, both were defensible in 3, neither in 11. The FSD `Stand` was changed in 40 rows. Main causes:

- Many backend and admin requirements were marked `umgesetzt, ungeprüft` although a resource test, a Postgres integration test or a Playwright test in CI asserts the behaviour (for example FR-111, FR-115, FR-119 to FR-122, FR-126, FR-141, FR-142).
- Several iOS requirements were marked `erfüllt` although only a related part has a test (FR-004, FR-008, FR-035, FR-036, FR-044) or the feature is gated to profile `full` (FR-016, FR-017, FR-019, FR-039).
- Some requirements are only partly built: FR-006 (accepting a suggestion has no effect in `pilot`), FR-042 (60-second refresh only with tracking on), FR-104 (no namespace manifest, manual rollout), FR-114 (no all-stores overview), FR-117 (no PDF underlay), FR-127 (the app never sets availability, so the routing filter never fires).
- FR-106 and KI-10 were too strict: `swift-linux.yaml` runs the portable `IndooroKit` core tests on pushes to `main`; only the full suites and UI tests are pull-request only.
- `docs/agents/STATE.md` listed "position quality halo" as not wired, which led an agent to mark FR-032 (untrusted-position banner and ring) as partial. The row now names the aisle confidence halo and says the banner is wired.

Rows that had no difference were not re-checked. The earlier random audit found about one wrong claim in eleven, so some unchanged `Stand` values may still be wrong. The root cause stays: neither the FSD nor the knowledge base records which test proves each requirement, so `erfüllt` and `umgesetzt, ungeprüft` depend on how far the reviewer searched. Corrected rows now name their tests.
