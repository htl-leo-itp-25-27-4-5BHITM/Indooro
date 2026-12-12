## Why

The pilot retailer runs weekly promotions (Aktionen). The system cannot represent them: a `Product` (`at.htl.model.Product`) has only `id`, `name`, `price`, `layoutCode`, `storeId`, `storeCode`; there is no second price, no validity period and no place other than the regular shelf. A search for "offer", "Angebot" and "promotion" in `backend/`, `admin-ui/src` and `swift/` finds no domain concept (only the German word "Aktion" as a UI label for row actions). Verified consequences:

- Promotions are often shown on a second place (end cap, Aktionsfläche, cooler island), not at the regular shelf. The route target of a product is derived only from its `layoutCode` (`at.htl.admin.readiness.ShelfMatching`, mirrored in Swift `LayoutElement.matchesProductLayoutCode`), so the app cannot send a shopper to an offer place.
- Writing the offer price into `Product.price` would destroy the regular price at the next re-import (AD-12, `add-catalog-import-sessions`), and a time-limited price would need a manual change on the last day.
- Re-imports must not lose offers. `add-catalog-stable-product-key` (EP-21) keeps the integer `id` stable and adds `productKey`; offers can therefore point at products safely.

## What Changes

- New capability `store-offers`: a store-scoped offer with `productId` (and the `productKey` of the product when it has one), `label` (German text, 1 to 80 characters), `offerPrice` (EUR, 2 decimals), validity `validFrom` and `validTo` (inclusive calendar days in the store's local zone `Europe/Vienna`, at most 366 days), optional `placement.layoutCode` (a second place in the store, same code format and matching rule as product layout codes) and flag `routeStop` (offer may be offered as an optional stop in a route). Status `ACTIVE` or `WITHDRAWN`.
- New Flyway migration (next free number at merge time) creating table `store_offers` (PostgreSQL). Offers are not stored in OpenSearch and the product document is not changed, so re-imports cannot overwrite them.
- Admin API (roles `admin`, `region-manager`, `store-manager`, scope check `AdminAccessService.requireStoreAccess`): `GET/POST /api/stores/{storeId}/offers`, `PUT /api/stores/{storeId}/offers/{offerId}`, `POST /api/stores/{storeId}/offers/{offerId}/withdraw`. Validation with reason codes `OFFER_PRODUCT_UNKNOWN`, `OFFER_PERIOD_INVALID`, `OFFER_PRICE_INVALID`, `OFFER_LABEL_INVALID`, `OFFER_OVERLAP` (409), `PLACEMENT_NO_SHELF`, `NO_ACTIVE_LAYOUT`. Non-blocking list warnings `OFFER_NOT_CHEAPER`, `PLACEMENT_NO_SHELF` (layout changed later), `PRODUCT_MISSING` (product removed by an import).
- Audit entries through `AuditLogService.log` with entity type `OFFER`.
- Mobile read API `GET /api/mobile/stores/{storeId}/offers` (public like the other `/api/mobile/stores` endpoints, store must be active and released): offers valid today with product name, regular price, offer price, validity end, resolved place (`layoutCode`, `shelfElementId`) and `routeStop` (true only when a place was resolved). The app decides whether to show an offer or add its stop; this change does not change route computation.
- Place resolution reuses `ShelfMatching.matches` against the active layout version (category base plus meter). Pure class `OfferPlacementResolver` (no layout schema change, AD-4 unaffected).
- Store-scoped batch lookup `OpenSearchService.getProductsByStoreAndIds` (the existing `getProductsByNumericIds` is not store-scoped and ids repeat across stores).
- Admin UI: page "Angebote" per store (`/admin/next/stores/offers/?storeId=`), pure module `offers.ts` for validation and status derivation, API types, German texts.
- Contract: new schemas and paths in `openspec/specs/shared-api/openapi.yaml`, regenerated types.

## Capabilities

### New Capabilities

- `store-offers`: offers with validity period, optional second place in the store and optional route stop flag; admin API, mobile read API, resolution rules.

### Modified Capabilities

- None. `product-catalog-search`, `catalog-maintenance-operations` and `store-layout-management` are not modified; the change only reads products and the active layout.

## Impact

- Backend (new): `at.htl.admin.entity.StoreOfferEntity`, `at.htl.admin.repository.StoreOfferRepository`, `at.htl.admin.dto.OfferDtos`, `at.htl.admin.service.StoreOfferService`, `at.htl.admin.service.OfferPlacementResolver` (pure), `at.htl.admin.service.OfferRules` (pure validation), `at.htl.resource.admin.StoreOfferAdminResource`, `at.htl.resource.mobile.MobileOfferResource`, `src/main/resources/db/migration/V<next>__store_offers.sql`.
- Backend (small edits): `service/OpenSearchService.java` (one new read method, shared with the catalog lane: add only, no edits to existing methods), `admin/service/MobileStoreService.java` is read only (store checks copied, not changed).
- Admin UI (new): `offers.ts`, `OffersPage.tsx`, `api/offers.ts`, tests. Small edits: `main.tsx` (route), `routes.ts` (navigation entry for the store page), `StoreDetailPage.tsx` (link).
- Contract: `openspec/specs/shared-api/openapi.yaml` (one contract change at a time, whatever the lane). Swift decodes unknown endpoints never; no client breaks.
- Depends on: EP-21 `add-catalog-stable-product-key` (hard: `productKey` is stored with the offer and used to re-find a product; EP-21 also fixes id stability on re-import). Soft: EP-44 (availability and relocation; an unavailable product must not be offered, see design decision 9, resolved there by a rule on read, not by a code dependency).
- Lane `catalog` (queue assignment). It also adds `resource/mobile/MobileOfferResource.java`, which lies inside the `backend-shopper` lane paths (`resource/mobile/**`): implement it only while no `backend-shopper` change is in progress, or after EP-38/EP-41 are merged; only that one new file is written there. Files that can conflict: `OpenSearchService.java`, `openapi.yaml`, `main.tsx`, `routes.ts` (EP-21, EP-22, EP-44, EP-15). Flyway number is taken at merge time (TD-7).
- Cloud class 1: PostgreSQL via the existing test setup (entities with H2 or the service container as used by `UnderlayPostgresIT`), OpenSearch stubbed through a small interface in unit tests, the OpenSearch container as in CI for one integration test.
- NOT in this change: the iOS UI and route insertion (app shows offers and adds an optional stop; split-off idea, cloud 2, lane `swift`, depends on this change and EP-38/EP-07), push notifications, coupons, loyalty prices, quantity scales ("3 für 2"), per-shopper targeting, offer images, bulk import of offers from a file, price history, automatic deletion of expired offers (retention is a team question), multi-store offer templates, changes to the layout schema, to product documents, to route computation or to readiness.
