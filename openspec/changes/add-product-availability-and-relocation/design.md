## Context

Verified state (code at the base of this branch; EP-15 and EP-21 are specified but not merged, their names are taken from their `design.md`):

- `at.htl.model.Product`: `id`, `name`, `price`, `layoutCode`, `storeId`, `storeCode`, all `@JsonProperty`. Document id `OpenSearchService.documentId(storeCode, id)` = `<storeCode>:<id>`.
- Writes: `OpenSearchService.indexProduct` and `indexProducts` replace the whole document (`IndexRequest`/`index` bulk operation). Callers: `AdminProductResource.upsertProduct`, `ProductResource.indexProduct` (legacy), `ProductBulkService.write` (admin bulk and legacy bulk), and later the EP-15 session apply and rollback. `reindexProducts` copies documents server-side and does not call them.
- Reads: `ProductResource` (`/api/products`, `/search`, `/{id}`, public, store scope fail-closed via `applyReadScope`), `AdminProductResource.listProducts` (paged through `searchAdminProductsPage`, un-paged through `searchProducts`/`getAllProducts`, so the same service methods serve shopper and admin; the view therefore has to be applied in the resource layer, not in the service).
- Shopper-facing consumers of product documents besides the public reads: `UpsellSuggestionService` (`resolveProduct`, `loadCandidates`, plan candidates; candidates come from `OpenSearchService.findUpsellCandidates` and `findUnscopedUpsellCandidates`) and `RecipeService` (`toMappedProduct`, status computation around `UNAVAILABLE_IN_STORE`, `MAPPED`, `PRODUCT_WITHOUT_LAYOUT`).
- The routable test of the admin list (`ROUTABLE_LAYOUT_SCRIPT`) accepts `1-4 / 1-3 / 1-2 / 1-2` digit groups; the admin UI parses `^\d{3}/\d+/\d+/\d+$` (`parseLayoutCode` in `ProductsPage.tsx`).
- The iOS app keeps `layoutCode` in each list item (`ShoppingListItem.layoutCode`), decodes `Product` with the four known fields and ignores unknown keys; `ShoppingListItemStatus` already has `skipped` and `missing`.
- `ProductBulkService.write` reports rows through `CatalogBulkResult.Row(row, id, status, reason)`; the same record is reused here.
- From EP-15: `LayoutCodeChecker` (validates a code against the ACTIVE layout, fach/reihe format) and the store writer lock. From EP-21: `ProductKeys.normalize`, `ProductKeyIndex.findOwners(storeCode, keys)`, the additive mapping method `ensureProductKeyMapping` called from `OpenSearchStartup.prepare()`.

## Goals / Non-Goals

**Goals:**
- Record "not available" and "temporarily somewhere else" per product without losing the home shelf, the id, or references to the product.
- Existing clients route to the temporary place without an update; shoppers are not offered unavailable products by upsell and recipes.
- Spreadsheet re-imports and rollbacks never change availability by accident.
- One request can change up to 500 products (a daily out-of-stock list).

**Non-Goals:**
- Stock counts, a stock feed, expiry by date (open question), notifications.
- App and customer-web changes (see proposal, suggested split-off). Until the app change exists, an `UNAVAILABLE` product that is already on a shopper's list is still routed to its home shelf; this is stated, not hidden.
- Hiding unavailable products from search: the shopper must still find them to see why they are not offered.

## Decisions

### 1. Data shape (`Product`, OpenSearch mapping)

| Field | Type / mapping | Rule |
|---|---|---|
| `availability` | string, `keyword` | absent or `AVAILABLE` = available and in place; `UNAVAILABLE`; `RELOCATED`. Never stored as `AVAILABLE`: setting it back clears all four fields (stored as null). |
| `availabilityReason` | string, `keyword` | `OUT_OF_STOCK` or `DISCONTINUED`; required with `UNAVAILABLE`, forbidden otherwise. |
| `relocatedLayoutCode` | string, `keyword` | required with `RELOCATED`, forbidden otherwise; checked against the layout (decision 4). |
| `availabilityUpdatedAt` | ISO-8601 string, `date` | set by the server on every change (UTC, `Instant.now().toString()`); there is no client input. |

`Product` gets the four fields as `String` with `@JsonProperty` and `@JsonInclude(JsonInclude.Include.NON_NULL)` (the other fields of `Product` are serialised as `null` when empty; these four must not be, so that a product without availability has exactly the response keys of today; EP-42 `improve-product-search-relevance` requires "no new field" in the search response and stays true for available products). Verified in task 2.1: round trip with and without fields, old JSON without the fields deserialises, no new key for an available product. A stored unknown `availability` value (hand-edited document) is treated as `AVAILABLE` and logged once per request.
- Alternative rejected: nested object `availability: {status, reason, to}`. Needs an `object` mapping and a different projection in every query; flat keywords are queried with one `term`.
- Alternative rejected: overwrite `layoutCode` for a move and keep the old value in a new field. Every old client and every whole-document write would then see the temporary place as the truth, and a re-import (EP-21 moves shelves by file) could not tell a permanent move from a temporary one.
- Alternative rejected: separate availability index/collection per store. Reads would need a join in every shopper path.

### 2. Pure helper `ProductAvailability` (`at.htl.service`, no CDI)

- `Status statusOf(Product)`: parses `availability`, unknown or blank = `AVAILABLE`.
- `Product shopperView(Product)`: returns a copy (the input is not changed). `RELOCATED` with a non-blank `relocatedLayoutCode`: `layoutCode` = `relocatedLayoutCode`, `relocatedLayoutCode` = null, `availability` stays `RELOCATED`. `RELOCATED` without target (damaged data): treated as `AVAILABLE`, home shelf kept. `UNAVAILABLE`: unchanged (home `layoutCode` kept, so old clients behave as today). `AVAILABLE`: the same instance values.
- `Change validate(ChangeRequest)`: normalises and checks one item (decision 3) and returns the partial document or a reason code with German text.
- `boolean isUnavailable(Product)`.

### 3. Write endpoint `POST /api/admin/products/availability?storeId=|storeCode=`

Body: JSON array of 1 to 500 items `{id?: integer, productKey?: string, availability: "AVAILABLE"|"UNAVAILABLE"|"RELOCATED", reason?: string, relocatedLayoutCode?: string}`. Exactly one of `id`, `productKey`. Auth as the other admin product writes: `requireStoreAccess`, roles admin, region-manager, store-manager, `legacyDocumentGuard.requireNoLegacyDocuments`. Store is mandatory (`CatalogStoreResolver.MISSING_STORE`), otherwise 400. Request-level: empty or more than 500 items 400 with the existing text `ProductBulkService.TOO_MANY_PRODUCTS`.

Per item (row `failed` with a German reason, others continue; the request never aborts for one bad row):

| Reason code | Rule |
|---|---|
| `ADDRESS_INVALID` | not exactly one of `id` and `productKey`, or `id` below 1 |
| `KEY_INVALID`, `KEY_CHECKDIGIT`, `KEY_TOO_LONG` | from `ProductKeys.normalize` (EP-21) |
| `PRODUCT_NOT_FOUND` | no product with this id or key in this store |
| `AVAILABILITY_INVALID` | unknown status |
| `REASON_REQUIRED` | `UNAVAILABLE` without `OUT_OF_STOCK` or `DISCONTINUED`; also an unknown reason; a reason with another status is `REASON_NOT_ALLOWED` |
| `TARGET_REQUIRED` | `RELOCATED` without `relocatedLayoutCode`; a target with another status is `TARGET_NOT_ALLOWED` |
| `TARGET_INVALID` | target fails `LayoutCodeChecker` (format, and shelf exists in the ACTIVE layout; without an active layout only the format `^\d{1,4}/\d{1,3}/\d{1,2}/\d{1,2}$` is checked and the response `message` says "Regal nicht geprüft: kein aktives Layout") |
| `TARGET_SAME_AS_HOME` | target equals the product's current `layoutCode` |
| `DUPLICATE_ROW` | the same product (by resolved id) appears twice in the request: every occurrence fails, nothing is written for it |

Order: structure checks, key resolution (one `ProductKeyIndex.findOwners` call), one `getProductsInStore(storeCode, ids)` read (needed for `PRODUCT_NOT_FOUND` and `TARGET_SAME_AS_HOME`), then one OpenSearch `bulk` of `update` operations with a partial `doc`. Clearing (`AVAILABLE`) sends the four fields as null. `refresh=wait_for` as the other product writes. Rows of a failed transport are `unknown` (as in `ProductBulkService`), the response is 503 and nothing is cached. Result is the existing `CatalogBulkResult` (row `id` = the id or key as sent). The operation is idempotent (set semantics), so there is no `Idempotency-Key`. Audit: one `auditLogService.logByAdmin(..., "PRODUCT", AuditEntityIds.product(id), "AVAILABILITY", ...)` entry per saved row with before and after of the four fields (same helper pattern as `auditProductWrite`; an audit failure is logged and does not fail the row).
- Alternative rejected: add the fields to `POST /api/admin/products` and rely on the whole document. The admin UI and spreadsheets send whole products; they would clear availability silently.
- Alternative rejected: `PUT /api/admin/products/{id}/availability` only. A sold-out list has dozens of rows; one request per row is slow and has no per-row report.
- Residual race: a whole-document write and an availability update at the same moment. The update is a partial `doc`, the whole-document write carries over the availability it read a moment earlier (decision 5), so the loser is at most one change that the admin repeats. Accepted, documented.

### 4. Relocation target check and consequences

`relocatedLayoutCode` must name a shelf the app can route to, otherwise the shopper would be sent nowhere. The check reuses EP-15's `LayoutCodeChecker` (same rules as for `layoutCode` on import) so there is one rule. A later layout change can make the target invalid; this is not re-checked (a stale target behaves as any stale `layoutCode` today: the app shows "Regal nicht gefunden"). The home `layoutCode` of a `RELOCATED` product is not validated again.

### 5. Whole-document writes keep availability

`OpenSearchService.indexProduct` and `indexProducts` call a private `carryOverAvailability(List<Product>)` before writing: one `search` with `terms id` + `term storeCode`, `_source` limited to the four fields; each product to be written gets the stored four values (or null when none); values in the request are ignored. Products without `storeCode` (legacy documents) are skipped. A failure of the lookup fails the write (an `IOException` as for the write itself), never writes without the carry-over. EP-15 apply and rollback use `ProductBulkService`/`indexProducts` and are therefore covered; availability is operational state, not catalogue content, so a rollback intentionally does not restore it (stated in the runbook text, task 8.1). EP-15 compares "full stored document" hashes for staleness and rollback (design decision 5 of `add-catalog-import-sessions`; its task 2.1 names `id|name|priceCents|layoutCode`): the hash and the post-apply hash MUST exclude the four availability fields, otherwise an availability change after preview makes the session `STALE` and an availability change after apply makes rollback skip the row as "edited". Task 0.3 checks the merged `CatalogHash`; if it covers the full document, task 3.2 excludes the four fields there. `reindexProducts` copies full documents and is unaffected.
- Alternative rejected: `update` with `doc_as_upsert` for catalogue writes instead of `index`. Would change delete-of-removed-fields semantics of every existing write and test.

### 6. Shopper view and reads

The view is applied in the resource and service layer of shopper paths, never in `OpenSearchService` (shared with admin):
- `ProductResource.searchProducts`, `getAllProducts`, `getProductById`, `by-ids`: `ProductAvailability.shopperView` on every product.
- New `GET /api/products/by-ids?ids=1,2,3&storeId=|storeCode=` (at most 100 ids, de-duplicated, same fail-closed store scope as the other public reads, 400 for more than 100 or a non-numeric id, missing products are simply absent from the array). New `OpenSearchService.getProductsByIdsInStore(Collection<Integer>, storeId, storeCode)` (terms on `id` + `applyReadScope`). Purpose: lets an app refresh the places of the items on a list with one request (follow-up change). JAX-RS path `by-ids` is literal and wins over `/{id}`; covered by a test.
- Upsell: `findUpsellCandidates` and `findUnscopedUpsellCandidates` add `mustNot term availability=UNAVAILABLE` in `upsellCandidateRequest` (relocated products stay candidates); `UpsellSuggestionService` applies `shopperView` to the checked product and candidates it hands to the response mapping. A checked (just completed) product that is unavailable is still resolved (it was in the shopper's cart); it is only never a suggestion.
- Recipes: `RecipeService.toMappedProduct` uses `shopperView`; before the status decision, resolved products with `UNAVAILABLE` are removed from `candidates`; when nothing remains because of availability the existing status `UNAVAILABLE_IN_STORE` with the message "Produkt ist derzeit nicht verfügbar." is returned (the existing branch for products that cannot be resolved in the catalogue keeps its message "Das gemappte Produkt konnte im Katalog nicht aufgeloest werden.") (no new enum value, so the Swift `RecipeModels` enum and the mobile contract stay valid).
- Admin: `listProducts` returns raw documents; new optional query parameter `availability` (`AVAILABLE`, `UNAVAILABLE`, `RELOCATED`) on the paged list only (400 with the un-paged form, like `sort` and `routable`); `AVAILABLE` = `mustNot exists availability`.

### 7. Mapping rollout

`products-index.json` gets the four fields (`keyword`, `keyword`, `keyword`, `date`). `OpenSearchService.ensureProductKeyMapping()` of EP-21 is generalised to `ensureProductMappings()` which adds every missing field of a fixed list (`productKey`, the four availability fields) with one `putMapping` and fails the preparation loudly on a type clash, as EP-21 decision 3. No reindex. Risk as EP-21: documents written before the mapping update carry no field, harmless.

### 8. Admin UI

`ProductsPage.tsx`: column "Verfügbarkeit" (badge "Nicht verfügbar – ausverkauft|ausgelistet", "Verlegt nach 310/2/1/1"), filter "Verfügbarkeit" (Alle, Verfügbar, Nicht verfügbar, Verlegt) wired to the new list parameter in `productListPath`/`readProductFilters`, button "Verfügbarkeit" per row opening `ProductAvailabilityDialog.tsx`. The dialog posts a one-item request, shows the German row reason on failure and reloads the page. Pure helpers in `productAvailability.ts` (`availabilityLabel`, `buildAvailabilityRequest`, `validateAvailabilityDraft`) with unit tests. `productPayload`/the product edit form do not send the four fields (the server would ignore them anyway).

### 9. Error cases

Unknown store 400; no access 403; more than 500 items 400; per-row reasons above; OpenSearch down 503 (nothing written, rows `unknown`); lookup failure on a whole-document write 500 as today's index failure; `by-ids` with more than 100 ids 400.

## Risks / Trade-offs

- Old app versions and list snapshots: a list item added before the relocation keeps the old `layoutCode` until the app refreshes it (follow-up). Mitigation: `by-ids` exists, shopper view needs no client change for new loads.
- `UNAVAILABLE` products keep their home `layoutCode` in the shopper view, so an old app still shows a shelf for them. Mitigation: the `availability` field is there for the follow-up; an alternative (blanking `layoutCode`) would make old clients show "Keine Regalposition" which is truthful but breaks the product row for a product that returns tomorrow. Open question 1.
- Extra search per whole-document write (carry-over). Bounded by 500 ids per request; negligible next to the write with `wait_for` refresh.
- Relocation target typo: caught by `LayoutCodeChecker` when a layout is active.
- Shared files with EP-15 and EP-21 (`OpenSearchService`, `ProductBulkService`, `OpenSearchStartup`): this change starts after both are merged.

## Migration Plan

No data migration. Deploy backend (mapping is added at start-up), then admin UI. Existing documents have no fields = available. Rollback: redeploy the previous image; extra fields and mapping are ignored by old code, but old whole-document writes would drop the fields (availability is then silently lost, which equals "available"), so roll the backend back only together with a note to the store staff.

## Test Strategy

- Default Linux suite (no OpenSearch): `ProductAvailabilityTest` (every status, shopper view table, damaged data, unknown value, immutability of the input); `Product` JSON round trip; `AdminProductAvailabilityResourceTest` with a stubbed `OpenSearchService` (every reason code, duplicate rows, key addressing, store access, 400/503); carry-over unit test with a mocked client (`OpenSearchCarryOverAvailabilityTest`); `ProductResource` tests for shopper view and `by-ids` (literal path vs `/{id}`, limit, scope); `UpsellSuggestionService` and `RecipeService` unit tests with stubs; UI unit tests for the helpers and `productListPath`.
- OpenSearch service container (CI, skip locally if unreachable, fail when `CI=true`, like `StoreIsolationOpenSearchIntegrationTest`): `ProductAvailabilityOpenSearchTest`: mapping update on an index without the fields, partial update keeps name/price/shelf, clear sets fields absent, whole-document upsert and bulk keep availability, shopper view of a relocated product, upsell query excludes unavailable, admin filter.
- `npm run contract:check` (repository root) after the OpenAPI change.

## Definition of Done

- A product marked `OUT_OF_STOCK` keeps id, name, price and shelf; is absent from upsell suggestions; its recipe mapping reports `UNAVAILABLE_IN_STORE`; it is still found by search with `availability: "UNAVAILABLE"`.
- A product marked `RELOCATED` to `310/2/1/1` is returned by the public reads with `layoutCode` `310/2/1/1`, by the admin read with the home shelf and the target; a re-import that changes its name or price does not change its availability; setting `AVAILABLE` restores the home shelf for shoppers.
- 500 items in one request give 500 rows; one invalid row does not stop the others.
- `openspec validate add-product-availability-and-relocation --strict` green.

## Open Questions

- (Mensch: Team-Entscheid) Should `UNAVAILABLE` products keep their home `layoutCode` in the shopper view (this change, safe for old apps) or have it blanked? Affects what an old app shows.
- (Mensch: Team-Entscheid) Should a relocation or an unavailability expire automatically on a date (`until`)? Not built: a forgotten entry would then stay for ever, but an automatic return needs a clock source on the read path or a job.
- (Mensch: Team-Entscheid) Does the retailer deliver a stock or out-of-stock list that should become an import source? If yes, a later change turns it into calls of this endpoint (by `productKey`).
- Should the "ALT / NEU" relocation list of `assets/Demo_Belegplan.pdf` (see EP-22 open question) map to permanent shelf changes (EP-21 import) or to temporary relocations (this endpoint)? Not decided here.
