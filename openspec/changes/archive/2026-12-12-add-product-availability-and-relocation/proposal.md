## Why

A shopper can be sent to a shelf where the product is not (any more). Today a product document has exactly one place, `layoutCode` (`at.htl.model.Product`), and exactly one state: it exists or it was deleted. Verified consequences:

- Sold-out, discontinued and temporarily moved products (seasonal display, promotion stack, rebuilt shelf) can only be handled by deleting the product (`DELETE /api/admin/products/{id}`), which breaks `ingredient_product_mappings.product_id` and upsell data, or by overwriting `layoutCode` through the whole-document upsert (`AdminProductResource.upsertProduct`, `ProductBulkService.write`), which loses the home shelf and is undone by the next re-import.
- Upsell candidates (`OpenSearchService.upsellCandidateRequest`) and recipe mappings (`RecipeService`, status `MAPPED`) offer products that may not be on the shelf at all.
- The app stores a snapshot of `layoutCode` in each shopping list item (`ShoppingListItem.layoutCode`, `IndooroModels/ShoppingModels.swift`) and routes to it; there is no way for the server to say "this item is somewhere else now".
- The queue idea EP-44 and the follow-up note of `add-belegplan-pdf-catalog-import` (the "ALT / NEU" relocation list of `assets/Demo_Belegplan.pdf`, "interacts with EP-44") both need a place where a move or a missing product is recorded. Audit `docs/engineering/audit/03-backend-and-digitalization.md` (catalogue lifecycle gaps) lists no model for it.

## What Changes

- Four optional fields on the product document, written only through a dedicated endpoint: `availability` (`AVAILABLE` when absent, `UNAVAILABLE`, `RELOCATED`), `availabilityReason` (`OUT_OF_STOCK` or `DISCONTINUED`, required with `UNAVAILABLE`), `relocatedLayoutCode` (required with `RELOCATED`, the temporary place), `availabilityUpdatedAt` (server time). `layoutCode` stays the home shelf and is not changed by availability.
- Admin write endpoint `POST /api/admin/products/availability` (store-scoped, 1 to 500 items, per-row result like the bulk import). A product is addressed by `id` or by `productKey` (EP-21). Writes are partial updates, so they never overwrite name, price or shelf.
- All whole-document writes (single upsert, bulk, import session apply, rollback) keep the stored availability fields and ignore availability fields in the request, so a spreadsheet re-import never clears or sets availability.
- Shopper view: public product reads (`GET /api/products`, `/search`, `/{id}`) and the new `GET /api/products/by-ids` return for a `RELOCATED` product `layoutCode` = the temporary place (existing clients route to the new place without an update) plus `availability`. `UNAVAILABLE` products stay readable with `availability` and `availabilityReason` and keep their home `layoutCode`. Admin reads return the raw fields.
- Upsell candidates exclude `UNAVAILABLE` products; recipe mappings of an `UNAVAILABLE` product report the existing status `UNAVAILABLE_IN_STORE`; relocated products carry the effective `layoutCode` in both.
- Admin UI (`ProductsPage.tsx`): availability column, filter, and a dialog to mark one product unavailable, relocated or available again.
- Contract: four fields on `Product`, the new endpoint and `by-ids`, an `availability` filter on the admin list.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `product-catalog-search`: availability fields on product documents, shopper view of relocated products, `by-ids` read, admin list filter (ADDED requirements).
- `catalog-maintenance-operations`: availability endpoint, preservation of availability on whole-document writes (ADDED requirements).
- `mobile-upsell-suggestions`: unavailable products are not suggested (ADDED requirement).
- `recipe-catalog-shopping`: an unavailable mapped product is reported as `UNAVAILABLE_IN_STORE`, a relocated one with its current place (ADDED requirement).

## Impact

- Backend: `model/Product.java` (four fields), new `service/ProductAvailability.java` (pure: status rules, validation, shopper view), `service/OpenSearchService.java` (partial-update bulk, carry-over on `indexProduct`/`indexProducts`, `by-ids` in a store, `availability` filter in `buildAdminProductQuery`, `must_not` in `upsellCandidateRequest`, additive mapping call), `config/OpenSearchStartup.java` and `resources/opensearch/products-index.json` (mapping), new `resource/admin/AdminProductAvailabilityResource.java` (kept out of the busy `AdminProductResource`), `resource/admin/AdminProductResource.java` (new `availability` query parameter of the list only), `resource/ProductResource.java` (shopper view, `by-ids`), `admin/service/UpsellSuggestionService.java` and `admin/service/RecipeService.java` (shopper view, status).
- Admin UI: `ProductsPage.tsx` and a new `ProductAvailabilityDialog.tsx` with its pure helpers.
- Contract: `openspec/specs/shared-api/openapi.yaml`, generated types and `api/openapi/indooro-mobile.yaml` (one contract change at a time, whatever the lane, see `lane_notes` in `docs/engineering/backlog.yaml`).
- Depends on EP-21 `add-catalog-stable-product-key` (hard: addressing by `productKey`, `ProductKeyIndex`, the additive mapping method), and through it on EP-15 (`LayoutCodeChecker`, import apply). Lane `catalog`. Touches the same files as EP-15 and EP-21 (`OpenSearchService`, `ProductBulkService`, `OpenSearchStartup`), so it starts after both are merged. Soft: EP-45 (offers) will use the same pure `ProductAvailability` helper to skip offers of unavailable products; this change does not touch offers. Boundary to EP-22: the "ALT / NEU" relocation list is a document format, not part of this change; it can later call the new endpoint.
- No Flyway migration (the document store is OpenSearch). Cloud class 1 (OpenSearch service container as in CI).
- NOT in this change: any Swift or customer-web change (suggested split-off: app refresh of list items by `by-ids`, skip of `UNAVAILABLE` items in the tour, text "verlegt"; the existing app already routes to the new place for freshly loaded products), automatic expiry of a relocation by date, stock quantities or a stock feed, bulk selection or spreadsheet upload of availability in the admin UI, notification of shoppers, a change of `layoutCode` semantics, removal of unavailable products from search results.
