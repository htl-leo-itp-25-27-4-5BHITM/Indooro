# store-offers Specification

## Purpose
Defines store-local offers: per-store admin management with validity period and overlap rules, optional second placement on a layout shelf, the public list of offers valid today for released stores, honest admin warnings, and the admin page. Backend: `backend/indooro_server/src/main/java/at/htl/resource/admin/StoreOfferAdminResource.java`, `.../resource/mobile/MobileOfferResource.java`, `.../admin/service/StoreOfferService.java`; admin UI: `admin-ui/src/OffersPage.tsx`; client library only: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNetworking/StoreOffersEndpoint.swift`.
## Requirements
### Requirement: Staff can manage offers per store
The backend SHALL provide `GET` and `POST /api/stores/{storeId}/offers`, `PUT /api/stores/{storeId}/offers/{offerId}` and `POST /api/stores/{storeId}/offers/{offerId}/withdraw` for the roles `admin`, `region-manager` and `store-manager` within their store scope. An offer SHALL carry `productId`, `label` (1 to 80 characters), `offerPrice` (greater than 0, at most 2 fraction digits, at most 99999.99), `validFrom` and `validTo` (calendar days, inclusive, `validTo` not before `validFrom`, period at most 366 days), optional `placementLayoutCode`, `routeStop` (default false) and a status `ACTIVE` or `WITHDRAWN`. A request outside the caller's store scope SHALL answer 403; an offer id that belongs to another store SHALL answer 404. Every create, update and withdraw SHALL write an audit entry of entity type `OFFER`. An offer SHALL NOT change the product document or its regular price.

#### Scenario: Store manager creates an offer
- **GIVEN** a store manager of store S and a product 17 of store S with price 1.99
- **WHEN** they POST an offer with label `Wochenangebot`, price 1.49, `validFrom` today and `validTo` today plus 6 days
- **THEN** the response is 201 with state `VALID`, the product document and its price 1.99 are unchanged, and an audit entry `CREATE` of type `OFFER` exists

#### Scenario: Other store is refused
- **GIVEN** a store manager scoped to store S
- **WHEN** they GET `/api/stores/{T}/offers` for another store T
- **THEN** the response is 403

#### Scenario: Offer id of another store
- **GIVEN** offer O belongs to store T
- **WHEN** an admin calls `PUT /api/stores/{S}/offers/{O}` for store S
- **THEN** the response is 404 and O is unchanged

#### Scenario: Invalid period
- **GIVEN** an offer request with `validTo` before `validFrom`
- **WHEN** it is posted
- **THEN** the response is 400 with reason code `OFFER_PERIOD_INVALID` and nothing is stored

#### Scenario: Period longer than a year or already over
- **GIVEN** a request with a period of 400 days, and another whose `validTo` lies before today
- **WHEN** each is posted
- **THEN** both answer 400 with `OFFER_PERIOD_INVALID`

#### Scenario: Invalid price or label
- **GIVEN** requests with price 0, price 1.499, price 100000 and a label of 81 characters
- **WHEN** each is posted
- **THEN** each answers 400 with `OFFER_PRICE_INVALID` or `OFFER_LABEL_INVALID` respectively

#### Scenario: Unknown product
- **GIVEN** no product with id 999 in store S
- **WHEN** an offer for product 999 is posted
- **THEN** the response is 400 with `OFFER_PRODUCT_UNKNOWN`; a product with id 999 in another store does not count

#### Scenario: Withdraw
- **GIVEN** a valid offer
- **WHEN** it is withdrawn
- **THEN** its status is `WITHDRAWN`, the mobile list no longer contains it, and withdrawing twice answers 200 without a second audit entry

### Requirement: Offers of one product do not overlap
The backend SHALL refuse to create or update an `ACTIVE` offer when another `ACTIVE` offer of the same store and product covers at least one of the same days, answering 409 with reason code `OFFER_OVERLAP` and the id and period of the other offer. Withdrawn offers SHALL NOT count. The check SHALL run in the same transaction as the write.

#### Scenario: Overlapping period
- **GIVEN** an ACTIVE offer for product 17 from 2026-12-07 to 2026-12-13
- **WHEN** another offer for product 17 from 2026-12-13 to 2026-12-20 is posted
- **THEN** the response is 409 `OFFER_OVERLAP`

#### Scenario: Adjacent period
- **GIVEN** the same first offer
- **WHEN** an offer for product 17 from 2026-12-14 to 2026-12-20 is posted
- **THEN** it is created

#### Scenario: Withdrawn offer does not block
- **GIVEN** a withdrawn offer for product 17 covering 2026-12-07 to 2026-12-13
- **WHEN** an ACTIVE offer for the same product and days is posted
- **THEN** it is created

#### Scenario: Update ignores itself
- **GIVEN** an ACTIVE offer
- **WHEN** it is updated with a shorter period inside its old period
- **THEN** the update succeeds

### Requirement: Offer state follows the store-local day
The backend SHALL derive the state of an offer from the current day in zone `Europe/Vienna`: `UPCOMING` before `validFrom`, `VALID` from `validFrom` to `validTo` inclusive, `EXPIRED` after `validTo`, and `WITHDRAWN` when the status is `WITHDRAWN`. The admin list SHALL support the filter `state` with values `valid`, `upcoming`, `expired`, `withdrawn`, `all`.

#### Scenario: Last day is still valid
- **GIVEN** an offer with `validTo` 2026-12-13 and the clock at 2026-12-13 23:30 in Vienna (2026-12-13 22:30 UTC)
- **WHEN** the state is derived
- **THEN** it is `VALID`

#### Scenario: Day boundary uses the store zone
- **GIVEN** the same offer and the clock at 2026-12-13 23:30 UTC (2026-12-14 00:30 in Vienna)
- **WHEN** the state is derived
- **THEN** it is `EXPIRED`

#### Scenario: Filter
- **GIVEN** one valid, one upcoming and one expired offer
- **WHEN** the list is requested with `state=upcoming`
- **THEN** only the upcoming offer is returned

### Requirement: An offer may have a second place in the store
An offer MAY carry `placementLayoutCode`. The backend SHALL accept it only when the active layout version of the store contains at least one shelf for which `ShelfMatching.matches(category, meter, placementLayoutCode)` is true, where a shelf is an element whose type is neither `beacon` nor `entrance` and whose category has a non-empty base. Without a placement the place of the offer is the `layoutCode` of its product. The place SHALL be resolved to the shelf element id; if several shelves match, the one with the smallest element id in string order SHALL be chosen. A placement SHALL be refused with `NO_ACTIVE_LAYOUT` when the store has no active layout version and with `PLACEMENT_NO_SHELF` when no shelf matches. `routeStop` true SHALL be refused with `PLACEMENT_NO_SHELF` when neither placement nor product code resolves.

#### Scenario: Placement on an end cap
- **GIVEN** an active layout with a shelf `id` `s-9`, category `520/2`, and a product 17 with layout code `120/1/1/1`
- **WHEN** an offer for product 17 with placement `520/2/1/1` is created
- **THEN** the offer resolves to shelf `s-9` and the product's own shelf is not used

#### Scenario: Placement without shelf
- **GIVEN** an active layout without a shelf for base `777`
- **WHEN** an offer with placement `777/1/1/1` is posted
- **THEN** the response is 400 with `PLACEMENT_NO_SHELF`

#### Scenario: Base is compared exactly
- **GIVEN** a layout with a shelf of category `310` only
- **WHEN** an offer with placement `31/1/1/1` is posted
- **THEN** it is refused with `PLACEMENT_NO_SHELF`

#### Scenario: Two shelves match
- **GIVEN** shelves `s-b` and `s-a` both category `520/2`
- **WHEN** the placement `520/2/1/1` is resolved
- **THEN** the shelf element id is `s-a`

#### Scenario: No active layout
- **GIVEN** a store without an active layout version
- **WHEN** an offer with a placement is posted
- **THEN** the response is 400 with `NO_ACTIVE_LAYOUT`, while an offer without placement and without `routeStop` is created

#### Scenario: Layout changes later
- **GIVEN** an existing offer with placement `520/2/1/1` and a new active layout that has no such shelf
- **WHEN** the admin list and the mobile list are read
- **THEN** the admin entry carries warning `PLACEMENT_NO_SHELF`, and the mobile entry has `placement` null and `routeStop` false

### Requirement: Customer apps read the offers valid today
The backend SHALL provide `GET /api/mobile/stores/{storeId}/offers` without login for active, released stores. It SHALL return only offers with state `VALID` whose product still exists in the store (and whose stored `productKey`, if any, equals the product's key), each with `id`, `productId`, `productKey`, `productName`, `regularPrice`, `offerPrice`, `label`, `validTo`, `placement` (`layoutCode`, `shelfElementId`, or null) and `routeStop`. `routeStop` SHALL be true only when the offer is flagged and a place was resolved. The list SHALL be limited to 200 entries, sorted by `validTo`, then `productName`, and SHALL carry `Cache-Control: no-cache`. An unknown, inactive or unreleased store SHALL answer 404. When the product catalogue is unreachable the endpoint SHALL answer 503 and SHALL NOT return a list without product names.

> **Status 2026-12-12 — NOT WIRED:** the backend endpoint `MobileOfferResource` works and applies the `released` gate. The iOS app never calls it: `StoreOffersEndpoint`, `StoreOffer` and `OfferStopRules` in IndooroKit have no reference in `swift/indooro-EinkaeuferFinal/indooroApp`. No customer sees an offer. Tracked: `add-ios-offer-stop-in-route`.

#### Scenario: Only valid offers
- **GIVEN** one valid, one upcoming, one expired and one withdrawn offer in store S
- **WHEN** the app reads the list
- **THEN** only the valid offer is returned

#### Scenario: Product removed by an import
- **GIVEN** a valid offer for product 17 and an import that removed product 17
- **WHEN** the app reads the list
- **THEN** the offer is not returned and the admin list shows `PRODUCT_MISSING`

#### Scenario: Product id reused for another article
- **GIVEN** an offer that stored key K for product 17 and a product 17 that now carries key L
- **WHEN** the app reads the list
- **THEN** the offer is not returned

#### Scenario: Offer survives a re-import
- **GIVEN** a valid offer for product 17 and a re-import that keeps id 17 and moves its layout code to another shelf
- **WHEN** the app reads the list
- **THEN** the offer is returned with the new regular place when it has no placement, and with its placement otherwise

#### Scenario: Route stop only with a place
- **GIVEN** an offer flagged `routeStop` whose place resolves, and another flagged offer whose place no longer resolves
- **WHEN** the app reads the list
- **THEN** the first has `routeStop` true and a `shelfElementId`, the second has `routeStop` false and `placement` null

#### Scenario: Unavailable or relocated product (EP-44)
- **GIVEN** a valid offer for a product marked `UNAVAILABLE`, and another for a product marked `RELOCATED` to a temporary shelf
- **WHEN** the app reads the list
- **THEN** the first offer is not returned, and the second resolves to the temporary shelf unless the offer has its own placement

#### Scenario: Store not released
- **GIVEN** a store with `released = false`
- **WHEN** the app reads its offers
- **THEN** the response is 404

#### Scenario: Catalogue down
- **GIVEN** the product lookup throws an I/O error
- **WHEN** the app reads the list
- **THEN** the response is 503 with a German message

### Requirement: Offers carry honest warnings
The admin list SHALL add `warnings` per offer: `OFFER_NOT_CHEAPER` when `offerPrice` is not below the regular price of the product, `PRODUCT_MISSING` when the product is gone or its key differs, `PLACEMENT_NO_SHELF` when the placement or flagged route stop no longer resolves. Warnings SHALL NOT block saving or reading.

#### Scenario: Not cheaper
- **GIVEN** a product with price 1.99
- **WHEN** an offer with price 1.99 is saved and listed
- **THEN** it is saved and carries `OFFER_NOT_CHEAPER`

### Requirement: Admin UI manages offers
The admin UI SHALL provide a page "Angebote" for a store with a table (label, product, regular and offer price, period, place, state, warnings), a state filter, a create and edit form with the same validation limits as the backend, and a withdraw action with confirmation. All texts SHALL be German; inputs SHALL have labels and the page SHALL be operable by keyboard. Backend reason codes SHALL be shown as German messages.

#### Scenario: Form validation matches the backend
- **GIVEN** the shared fixture cases `offers-cases.json`
- **WHEN** the TypeScript validation and the Java `OfferRules` run over them
- **THEN** both give the same accept or reason code for every case

#### Scenario: Overlap message
- **GIVEN** the backend answers 409 `OFFER_OVERLAP`
- **WHEN** the form is submitted
- **THEN** the page shows a German message naming the period of the other offer and keeps the entered values

#### Scenario: Withdraw needs confirmation
- **GIVEN** a valid offer in the table
- **WHEN** the user chooses withdraw and declines the confirmation
- **THEN** nothing is sent

