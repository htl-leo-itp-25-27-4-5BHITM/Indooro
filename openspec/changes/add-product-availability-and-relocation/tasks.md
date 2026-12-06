## 0. Preconditions

- [x] 0.1 EP-15 `add-catalog-import-sessions` and EP-21 `add-catalog-stable-product-key` are merged: `ls backend/indooro_server/src/main/java/at/htl/admin/catalogimport` lists the session service, `grep -rn "LayoutCodeChecker" backend/indooro_server/src/main/java` and `grep -rn "ensureProductKeyMapping\|class ProductKeyIndex\|class ProductKeys" backend/indooro_server/src/main/java` each find their class. If not, stop: this change builds on them.
- [x] 0.2 No other change edits `openspec/specs/shared-api/openapi.yaml`, `OpenSearchService.java`, `ProductBulkService.java` or `ProductsPage.tsx` in parallel (`lane catalog`; one contract change at a time, see `lane_notes` in `docs/engineering/backlog.yaml`).
- [x] 0.3 Read the merged `LayoutCodeChecker` (signature, how it is told "no active layout"), `ProductKeys.normalize`, `ProductKeyIndex.findOwners` and the EP-15 apply path; adjust the names in tasks 2 to 4 to the real ones. Verify that the apply and rollback of EP-15 write through `ProductBulkService.write` or `OpenSearchService.indexProducts` (`grep -rn "indexProducts\|indexProduct(" backend/indooro_server/src/main/java`); a path that bypasses both needs the carry-over of task 3.2 as well. Check how the merged `CatalogHash`/post-apply hash of EP-15 is computed: it must not include the four availability fields (task 3.2).

## 1. Pure availability rules (tests first)

- [x] 1.1 Create `backend/indooro_server/src/test/java/at/htl/service/ProductAvailabilityTest.java`: `statusOf` for null, blank, `AVAILABLE`, `UNAVAILABLE`, `RELOCATED`, unknown value; `shopperView` table (available unchanged, unavailable keeps home code, relocated swaps `layoutCode` and nulls `relocatedLayoutCode`, relocated without target stays at home, input object not mutated); `validate` for every reason code of `design.md` decision 3 (including `TARGET_SAME_AS_HOME`, `REASON_NOT_ALLOWED`, `TARGET_NOT_ALLOWED`) and for `AVAILABLE` producing the four-null partial document.
- [x] 1.2 Create `backend/indooro_server/src/main/java/at/htl/service/ProductAvailability.java` (pure, no CDI): `Status`, `Reason`, `statusOf`, `isUnavailable`, `shopperView`, `validate(ChangeRequest, currentLayoutCode)` returning a partial-document map or `(reasonCode, germanText)`; the layout-code check is injected as a `Predicate<String>` so the class stays pure.
- [x] 1.3 Verify: `cd backend/indooro_server && ./mvnw -q test -Dtest=ProductAvailabilityTest`.

## 2. Model and mapping

- [x] 2.1 Test first: `backend/indooro_server/src/test/java/at/htl/model/ProductAvailabilityJsonTest.java`: JSON round trip with and without the four fields; JSON of an old product without them deserialises; a product never touched serialises without the four keys (the other fields serialise as `null`, so the four need `@JsonInclude(NON_NULL)`; EP-42 requires no new field in the search response of an available product), and a shopper view with `relocatedLayoutCode` set to null does not emit that key.
- [x] 2.2 Add `availability`, `availabilityReason`, `relocatedLayoutCode`, `availabilityUpdatedAt` (all `String`, `@JsonProperty` and `@JsonInclude(JsonInclude.Include.NON_NULL)`) with getters and setters to `backend/indooro_server/src/main/java/at/htl/model/Product.java`; add the four properties to `backend/indooro_server/src/main/resources/opensearch/products-index.json` (`keyword`, `keyword`, `keyword`, `date`); extend `ProductIndexDefinitionTest` to assert them.
- [x] 2.3 Test first: extend the EP-21 mapping test (`OpenSearchProductKeyMappingTest`, rename to `OpenSearchProductMappingTest`) for `ensureProductMappings()`: all fields absent, some present, one with a clashing type (fails, message names the field).
- [x] 2.4 Generalise `OpenSearchService.ensureProductKeyMapping()` to `ensureProductMappings()` with the field list (`productKey`, the four availability fields); `OpenSearchStartup.prepare()` calls the new name.
- [x] 2.5 Verify: `./mvnw -q test -Dtest='ProductAvailabilityJsonTest,ProductIndexDefinitionTest,OpenSearchProductMappingTest'`.

## 3. Write paths

- [x] 3.1 Tests first: `backend/indooro_server/src/test/java/at/htl/resource/admin/AdminProductAvailabilityResourceTest.java` (stubbed `OpenSearchService`, `ProductKeyIndex`, `LayoutCodeChecker`): one test per scenario of the spec requirements "Store staff can record availability..." and "Availability items are validated per row", plus 400 for 0 and 501 items and for a missing store, 403 without store access, 503 with `unknown` rows, audit entry written per saved row, audit failure does not fail the row.
- [x] 3.2 Test first: `backend/indooro_server/src/test/java/at/htl/service/OpenSearchCarryOverAvailabilityTest.java` (mocked client): `indexProduct` and `indexProducts` copy the stored four fields onto the written documents, ignore request values, skip products without `storeCode`, fail the write when the lookup fails. If the merged EP-15 `CatalogHash` or post-apply row hash covers the full stored document, exclude `availability`, `availabilityReason`, `relocatedLayoutCode`, `availabilityUpdatedAt` there and add a test (availability change after preview or apply neither makes the session STALE nor makes rollback skip the row). Then implement `carryOverAvailability` in `OpenSearchService.indexProduct`/`indexProducts` (one `terms id` + `term storeCode` search, `_source` limited to the four fields).
- [x] 3.3 Implement `OpenSearchService.updateAvailability(storeCode, Map<Integer, Map<String,Object>> partialDocs)` (one `bulk` with `update` operations, `refresh=wait_for`, document id `OpenSearchService.documentId(storeCode, id)`, per-row result via `CatalogBulkResult.fromResponse`) and `getProductsInStore(storeCode, Collection<Integer> ids)`.
- [x] 3.4 Create `backend/indooro_server/src/main/java/at/htl/resource/admin/AdminProductAvailabilityResource.java` (`@Path("/api/admin/products")`, method `@POST @Path("/availability")`, `@Tag(name = "admin-products")`, `operationId = "setAdminProductAvailability"`, access and legacy guard as in `AdminProductResource.bulkImport`): validation, key resolution, writes, `CatalogBulkResult` response, audit. Keep `AdminProductResource` untouched except task 4.4. Check `ResourceAnnotationCoverageTest` passes (new resource needs the same annotations as its siblings).
- [x] 3.5 Verify: `./mvnw -q test -Dtest='AdminProductAvailabilityResourceTest,OpenSearchCarryOverAvailabilityTest,AdminProductResourceTest,AdminProductBulkTest,ProductResourceBulkTest,ResourceAnnotationCoverageTest'`.

## 4. Shopper view and reads

- [x] 4.1 Tests first in `backend/indooro_server/src/test/java/at/htl/resource/ProductStoreReadTest.java` (extend) and a new `ProductByIdsTest.java`: public search, list and get return the shopper view (relocated swap, unavailable kept with fields); `by-ids` returns the view, omits unknown ids, answers 400 for 101 ids and for `ids=a,1`, respects the fail-closed store scope, and `GET /api/products/by-ids` is not captured by `/{id}`.
- [x] 4.2 Implement the view in `ProductResource` (`searchProducts`, `getAllProducts`, `getProductById`) and add `by-ids` (`operationId = "getProductsByIds"`, `@PermitAll`) with `OpenSearchService.getProductsByIdsInStore(Collection<Integer>, storeId, storeCode)`.
- [x] 4.3 Tests first in `OpenSearchUpsellCandidateQueryTest` (query contains `must_not term availability=UNAVAILABLE` in both the scoped and the unscoped request) and `UpsellSuggestionServiceTest` (unavailable candidate absent, relocated candidate carries the temporary code, unavailable checked product still resolved) and `RecipeServiceTest` (scenarios of the recipe spec). Implement: `mustNot` in `OpenSearchService.upsellCandidateRequest`; `ProductAvailability.shopperView` at the three product hand-off points of `UpsellSuggestionService` (`resolveProduct`, `loadCandidates`, the plan candidate lookup around `filterPlanCandidates`); in `RecipeService` drop `UNAVAILABLE` from `candidates` before the status decision, return `UNAVAILABLE_IN_STORE` with "Produkt ist derzeit nicht verfügbar." when none remains, and use `shopperView` in `toMappedProduct`.
- [x] 4.4 Test first (`AdminProductResourceTest` and a new `OpenSearchAdminAvailabilityFilterTest`): paged list with `availability` of each value and 400 for an invalid value and for the un-paged form. Implement the `availability` query parameter in `AdminProductResource.listProducts` and `OpenSearchService.searchAdminProductsPage`/`buildAdminProductQuery` (`AVAILABLE` = `mustNot exists availability`).
- [x] 4.5 Verify: `./mvnw -q test -Dtest='ProductStoreReadTest,ProductByIdsTest,OpenSearchUpsellCandidateQueryTest,UpsellSuggestionServiceTest,RecipeServiceTest,AdminProductResourceTest,OpenSearchAdminAvailabilityFilterTest'`.

## 5. OpenSearch integration test (class 1 with service container)

- [x] 5.1 `backend/indooro_server/src/test/java/at/htl/service/ProductAvailabilityOpenSearchTest.java` (skips locally if OpenSearch is unreachable, fails when `CI=true`, pattern of `StoreIsolationOpenSearchIntegrationTest`): mapping added to an index created without the fields; partial update keeps name, price and shelf; `AVAILABLE` removes the fields; whole-document upsert and bulk keep availability and ignore request values; EP-21 style re-import that changes the shelf keeps a relocation; two stores with the same product id are independent; upsell query excludes unavailable; admin filter totals.
- [x] 5.2 Verify: `./mvnw -q verify -Dtest=ProductAvailabilityOpenSearchTest` with the OpenSearch container started as the CI backend job does (`.github/workflows/ci.yaml`).

## 6. Contract

- [x] 6.1 In `openspec/specs/shared-api/openapi.yaml`: four nullable properties on `Product` with descriptions (enum values, shopper-view semantics); `POST /api/admin/products/availability` (request schema `ProductAvailabilityItem`, response the existing bulk result schema, 400/403/503); `GET /api/products/by-ids` with `x-indooro-consumers: [ios]` like the other public product reads; `availability` query parameter on `GET /api/admin/products`. Regenerate `npm run contract:types` and `npm run contract:mobile`.
- [ ] 6.2 Verify: `npm run contract:check` (repository root; `contract:parity` needs the exported backend OpenAPI, see `package.json`).

## 7. Admin UI

- [x] 7.1 Tests first: `admin-ui/src/productAvailability.test.ts` (labels, `buildAvailabilityRequest` for each status, `validateAvailabilityDraft` for missing reason and target and a malformed code) and extend `admin-ui/src/ProductsPage.test.ts` (`readProductFilters`/`productListPath` carry `availability`).
- [ ] 7.2 (partly done, see PR: column and filter are in; the dialog exists but its button is not wired because of the bundle budget) Create `admin-ui/src/productAvailability.ts` and `admin-ui/src/ProductAvailabilityDialog.tsx`; change `admin-ui/src/ProductsPage.tsx` (type `Product` gets the four optional fields, column "Verfügbarkeit", filter, row button, reload after save) and `admin-ui/src/productStore.ts` (path helper for the new endpoint with the store scope params).
- [x] 7.3 Verify: `cd admin-ui && npm run typecheck && npm run lint && npm test`.
- [ ] 7.4 `(Lokal: Browser)` Open the dialog in `npm run dev` against a local backend with a store that has a layout; check keyboard use and the German texts. Not ticked by the routine.

## 8. Docs

- [x] 8.1 Add a section "Verfügbarkeit und Verlegung" to the re-import runbook written by EP-15 (what the fields mean, that imports and rollbacks do not change them, how to clear them, what the shopper sees, that the list in an already installed app is refreshed only by the follow-up change).
- [ ] 8.2 `(Mensch: Team-Entscheid)` Answer the open questions of `design.md` (home shelf of unavailable products in the shopper view, expiry date, stock list as import source, role of the "ALT / NEU" list).
- [ ] 8.3 Note the suggested follow-up in `docs/engineering/routine/PLANNING-QUEUE.md` "queue" idea list when the orchestrator accepts it: app refresh of list items by `by-ids`, skip of `UNAVAILABLE` items in the tour (`ShoppingListItemStatus.skipped`), text "verlegt" (lane `swift`, needs EP-44 merged, tags `(Lokal: macOS/Xcode)`).

## 9. Final verification

- [ ] 9.1 `cd backend/indooro_server && ./mvnw -q verify` and `cd admin-ui && npm test && npm run typecheck && npm run lint` green; `npm run contract:check` green at the repository root.
- [ ] 9.2 `npx -y @fission-ai/openspec@1.3.1 validate add-product-availability-and-relocation --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` green.
- [ ] 9.3 Update `docs/engineering/backlog.yaml` status of EP-44 and the queue row in the PR that merges this change.
