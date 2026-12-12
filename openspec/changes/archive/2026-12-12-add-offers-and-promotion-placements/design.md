## Context

Verified state of the code base:

- `at.htl.model.Product`: `id` (Integer), `name`, `price` (Double), `layoutCode`, `storeId`, `storeCode`. Document id `OpenSearchService.documentId(storeCode, id)` = `<storeCode>:<id>`; the same integer id can exist in two stores. `OpenSearchService.getProductById(id, storeId, storeCode)` is store-scoped (fail closed); `getProductsByNumericIds(Collection<Integer>)` is not store-scoped.
- Stores live in PostgreSQL (`StoreEntity`, table `stores`, UUID ids via `AuditableEntity`: `id`, `createdAt`, `updatedAt`). Latest Flyway migration in the tree is `V20__store_released.sql`; tests run with Flyway off (see `PersistenceIndexMigrationTest`), so migration text is checked as text and entities by Hibernate in tests.
- Admin store scope: `AdminAccessService.requireStoreAccess(UUID)`; roles `admin`, `region-manager`, `store-manager` on resources (`StoreReadinessResource`, `AdminProductResource`). Audit: `AuditLogService.log(entityType, entityId, action, summary, before, after)`.
- Mobile read: `MobileStoreResource` (`@PermitAll`, `/api/mobile/stores`), store must be `RecordStatus.ACTIVE` (`getCurrentLayoutWithEtag` checks only this; `released = true` is checked only in the store list query of `MobileStoreService`). Errors are `WebApplicationException` subclasses mapped by `ApiWebApplicationExceptionMapper` to `ErrorLogDtos.ApiErrorResponse` with a German message.
- Active layout: `LayoutVersionRepository.findActiveByStoreId(storeId)` returns `LayoutVersionEntity` with `layoutJson` (JsonNode, `elements[]` with `type`, `id`, `category`, `meter`, `label`). The readiness evaluator treats an element as shelf when `type` is not `beacon` or `entrance` and `ShelfMatching.categoryBase(category)` is non-null (its `isShelf` is private). Matching a product code to a shelf is `ShelfMatching.matches(category, explicitMeter, layoutCode)` (public static).
- No offer concept exists in backend, admin-ui or swift (search for `offer`, `Angebot`, `promotion`).
- Admin UI pages are routed in `admin-ui/src/main.tsx` by `window.location.pathname` (e.g. `/stores/readiness` renders `ReadinessPage`), API access goes through `admin-ui/src/api/client.ts`, tests run with `node --import tsx --test` (`admin-ui/package.json`, script `test`).

## Goals / Non-Goals

**Goals:**
- A store manager can create a time-limited offer for a product with its own price, optionally at a second place, in under a minute, and the app can read the currently valid offers with a resolved place.
- Offers survive catalogue re-imports and shelf moves; they never change `Product.price`.
- All rules testable on Linux without a device.

**Non-Goals:** see proposal "NOT in this change". In particular no route computation, no iOS code, no price truth: the offer price is what the store manager typed, it is not verified against the retailer's till system.

## Decisions

### 1. Storage: PostgreSQL table, not the product document

Table `store_offers`:

| column | type | note |
|---|---|---|
| `id` | uuid PK | `AuditableEntity` |
| `store_id` | uuid NOT NULL, FK `stores(id)` | |
| `product_id` | integer NOT NULL | OpenSearch product id within the store |
| `product_key` | varchar(40) NULL | `productKey` of the product at write time (EP-21), canonical form |
| `label` | varchar(80) NOT NULL | |
| `offer_price` | numeric(10,2) NOT NULL, CHECK > 0 | EUR |
| `valid_from` | date NOT NULL | inclusive, store-local day |
| `valid_to` | date NOT NULL, CHECK >= valid_from | inclusive |
| `placement_layout_code` | varchar(40) NULL | second place; NULL = at the product's own shelf |
| `route_stop` | boolean NOT NULL DEFAULT false | |
| `status` | varchar(12) NOT NULL | `ACTIVE`, `WITHDRAWN` |
| `created_at`, `updated_at` | timestamptz | from `AuditableEntity` |

Indexes: `(store_id, valid_to)`, `(store_id, product_id)`. Migration file `V<next>__store_offers.sql` (next free number at merge time, TD-7), additive.
- Alternatives: (a) fields on the product document: re-import overwrites them, one period per product, needs reindex mapping work. (b) OpenSearch index of offers: no search need, no transactions for the overlap rule. Rejected both.

### 2. Product reference and re-finding

An offer stores `productId` and, when the product has a `productKey`, that key. On read the service loads products with `getProductsByStoreAndIds(storeId, storeCode, ids)`. A product is "found" when the id exists and either the offer has no key or the product's key equals the offer's key. If the id exists but carries a different key (the id was reused for another article), the offer is `PRODUCT_MISSING` and is not shown to shoppers. If the offer has a key and the id is absent, one fallback term lookup by key (EP-21 `ProductKeyIndex`) may resolve a new id; the offer row is not rewritten on read. Without EP-21 keys everything falls back to id only.

### 3. Validity

`validFrom`, `validTo` are `LocalDate`, inclusive, evaluated as "today" in zone `Europe/Vienna` (constant in `OfferRules.STORE_ZONE`; `java.time.Clock` is injected so tests fix the day). Derived state: `UPCOMING` (today < validFrom), `VALID` (inside), `EXPIRED` (today > validTo), `WITHDRAWN` (status). Rules: `validTo >= validFrom`, period length at most 366 days, `validFrom` may be in the past on create (record a running offer) but `validTo` must not be before today on create (`OFFER_PERIOD_INVALID`). Update may shorten or extend but keeps the same rules.
- Alternative: Instants with time of day. Rejected: retail promotions run per calendar day; time zones add error cases.

### 4. Overlap rule

At most one non-withdrawn offer per (store, product) may cover a given day. Create or update with a period that intersects another `ACTIVE` offer of the same product returns 409 `OFFER_OVERLAP` naming that offer id and its period. Checked inside the same transaction with `SELECT ... FOR UPDATE` on the store row's offers of that product (lock by `PESSIMISTIC_WRITE` query on `store_id, product_id`); a unique constraint cannot express date overlap in plain PostgreSQL without extensions, so no `EXCLUDE` constraint (would need `btree_gist`, avoided as a new extension).

### 5. Price and label

`offerPrice`: decimal string or number with at most 2 fraction digits, `> 0`, `<= 99999.99`, else `OFFER_PRICE_INVALID`. Stored as `BigDecimal`; the mobile and admin JSON write it as a number with 2 decimals. If the product's regular price (Double) is known and `offerPrice >= price`, the admin response carries warning `OFFER_NOT_CHEAPER` (not an error: a "bundle" or a data lag can be legitimate). `label`: trimmed, 1 to 80 characters, no control characters, plain text (clients must not render HTML), else `OFFER_LABEL_INVALID`.

### 6. Placement (`OfferPlacementResolver`, pure)

Input: layout JSON (nullable), the offer's `placementLayoutCode` or else the product's `layoutCode`. Output: `Resolved(layoutCode, shelfElementId, shelfLabel)` or `Unresolved(reason)`.
1. Code format: segments split by `/`, at least two, first non-empty, second an integer (same as `ShelfMatching.matches`); a placement code must be accepted by `ShelfMatching.matches` for at least one shelf, else `PLACEMENT_NO_SHELF`.
2. Shelf candidates: elements of the active layout with `type` not `beacon` and not `entrance` and `ShelfMatching.categoryBase(category) != null` (same predicate as the evaluator; copied into the resolver with a test that pins both, because the evaluator's `isShelf` is private and lives in the layout lane).
3. Several shelves may match (several elements with the same category and meter). Pick deterministically: the one with the smallest element `id` in natural string order. The mobile client resolves the exact access point itself (AD-4 derivation); the server only names the shelf element.
4. No active layout: a placement code cannot be validated; create with a placement is refused with `NO_ACTIVE_LAYOUT`. Offers without placement need no layout.
5. Read time: a placement that no longer matches (layout changed) turns into `Unresolved`; the mobile response keeps the offer, sets `placement` to null and `routeStop` to false; the admin list shows warning `PLACEMENT_NO_SHELF`.
- Alternative: free text place ("Eingang links"). Rejected: not routable. Alternative: coordinates. Rejected: second source of truth next to the layout (AD-4).

### 7. API shapes

Admin `OfferResponse`: `id`, `storeId`, `productId`, `productKey`, `productName` (nullable), `regularPrice` (nullable), `label`, `offerPrice`, `validFrom`, `validTo`, `placementLayoutCode`, `routeStop`, `status`, `state` (derived), `warnings[]`, `updatedAt`. Request body for POST and PUT: `productId`, `label`, `offerPrice`, `validFrom`, `validTo`, `placementLayoutCode` (optional), `routeStop` (optional, default false). `GET` takes `state` (`valid|upcoming|expired|withdrawn|all`, default `all`), `page` (0-based), `size` (1..100, default 50), sorted by `validTo` ascending then `id`. `routeStop=true` requires a resolvable place (own shelf or placement), else 400 `PLACEMENT_NO_SHELF`.

Mobile `GET /api/mobile/stores/{storeId}/offers` response: `{ "storeId": uuid, "date": "YYYY-MM-DD", "offers": [ { "id", "productId", "productKey", "productName", "regularPrice", "offerPrice", "label", "validTo", "placement": { "layoutCode", "shelfElementId" } | null, "routeStop": boolean } ] }`, only `VALID` and found offers, at most 200, sorted by `validTo`, `productName`. Header `Cache-Control: no-cache`. 404 for unknown, inactive or unreleased store (German message as in `MobileStoreService`). When OpenSearch is down the endpoint answers 503 like the admin product reads (no partial list without names).

### 8. Auditing and access

Every create, update and withdraw writes `AuditLogService.log("OFFER", id, "CREATE"|"UPDATE"|"WITHDRAW", summary, before, after)`; summary German, no price secrets exist. `requireStoreAccess(storeId)` first on every admin method; an offer id of another store answers 404 (never 403 with detail).

### 9. Availability (EP-44)

EP-44 (`add-product-availability-and-relocation`) is merged, so the hook is filled: `StoreOfferService.isOfferable(Product)` returns false for a product with availability `UNAVAILABLE` (`ProductAvailability.isUnavailable`); such an offer is not shown to shoppers but stays in the admin list. For an offer without placement the mobile place is resolved from `ProductAvailability.shopperView(product).getLayoutCode()`, i.e. the temporary shelf of a `RELOCATED` product; an explicit placement of the offer wins. No new field.

### 10. Admin UI

`offers.ts` (pure): `validateOfferForm`, `deriveState(offer, today)`, `offerWarnings`, same limits as the backend, with shared fixture cases in `admin-ui/src/fixtures/offers-cases.json` that the Java test also reads (tests read `../../admin-ui/src/fixtures/offers-cases.json`; if a path moves, both tests fail). `OffersPage.tsx`: table (label, product, regular and offer price, period, place, state), filter by state, create/edit dialog with product search through the existing product API, withdraw button with confirmation. All texts German. Keyboard operable, labelled inputs (patterns of `ReadinessPage.tsx`).

## Risks / Trade-offs

- Offer price is manual and unverified. Mitigation: warning `OFFER_NOT_CHEAPER`, audit entries, label in the app says "Angebot" only, no legal price statement. Whether Austrian price-indication rules need more (e.g. reference price) is a team and legal question.
- Placement shelf choice among duplicates is deterministic but may differ from what the store means. Mitigation: only the category and meter code is the contract; the editor shows shelves with the same code.
- Layout changes silently unresolve placements. Mitigation: read-time warning; no cascade.
- OpenSearch lookup per mobile read (at most 200 ids, one request). Mitigation: size cap; caching is a later optimisation, not needed for pilot volumes (no numbers claimed).
- Duplicate predicate `isShelf`: guarded by a pinning test (task 1.6).

## Migration

Additive migration, no data change, no feature flag needed: without offers the mobile endpoint returns an empty list. Rollback: drop table (no other table references it).

## Open Questions (for the team)

1. Time zone: is `Europe/Vienna` correct for every store, or does a store need its own zone field?
2. Should an offer have a maximum count per store or a per-role rule (store manager may create, region manager only view)? Today every staff role with store access may write.
3. Retention of expired offers: keep forever, or purge after N days (belongs to the retention work, EP-47)?
4. Legal wording and reference price display in the app (Preisangabenrecht) before the first real offer is shown to shoppers: `(Mensch: Team-Entscheid)`.
5. Should "routeStop" be a per-offer retailer choice or only a shopper opt-in in the app? This change stores the retailer's permission; the shopper side is the split-off app change.
