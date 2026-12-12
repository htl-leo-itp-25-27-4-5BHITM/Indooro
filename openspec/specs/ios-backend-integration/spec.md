# ios-backend-integration Specification

## Purpose
Defines the client-side contract between the iOS app and the Indooro backend: base URL, the complete list of consumed anonymous routes, tolerant decoding of store, layout, product, and recipe payloads, stale-response protection, HTTP status handling, upsell timeouts, payload content, and telemetry event semantics.
## Requirements
### Requirement: iOS app targets the LeoCloud API base URL
The iOS app SHALL send all backend requests over HTTPS to the base URL `https://it220209.cloud.htl-leonding.ac.at/api` and SHALL NOT send authentication headers, cookies set by the Admin Platform, device identifiers, or customer identifiers with any request.

> **Status 2026-12-12 — OPEN DECISION:** in profile `full` the upsell plan payload carries `shoppingListId`, the stable local UUID of the list (`UpsellModel`), identical across requests for the same list. The team must decide whether that counts as a customer identifier under this requirement; the shipped profile `pilot` sends no such payload. Tracked: OD-7.

#### Scenario: Any backend call is made
- **GIVEN** the app performs a store, layout, product, recipe, or upsell request
- **WHEN** the request URL is built
- **THEN** it starts with `https://it220209.cloud.htl-leonding.ac.at/api/`

#### Scenario: Request headers are inspected
- **GIVEN** a request produced by the iOS app
- **WHEN** its headers are inspected
- **THEN** it contains no `Authorization` header and no customer or device identifier

### Requirement: iOS app consumes a fixed set of anonymous routes
The iOS app SHALL consume only the following backend routes: `GET /mobile/stores`, `GET /mobile/stores/beacon-identities`, `GET /mobile/stores/by-beacon?uuid&major&minor`, `GET /mobile/stores/{storeId}/layout/current` with the lowercase store UUID, `GET /layout/current`, `GET /layout/history?limit`, `GET /layout/versions/{layoutId}` with a path-encoded id, `GET /products/search?q&size[&storeId&storeCode]`, `GET /products?size`, `GET /mobile/recipes?page&size[&tag]`, `GET /mobile/recipes/search?q&page&size`, `GET /mobile/recipes/{recipeId}`, `GET /mobile/recipes/{recipeId}/product-mapping[?storeId&storeCode]`, `POST /mobile/upsell/plan`, `POST /mobile/upsell/events`, and `POST /mobile/upsell/dismiss` (the three upsell routes are called in profile `full` only), and `GET /products/{productId}` (study mode only: `StudySessionView` resolves task products through `LegacyGETEndpoint`). Further client code exists for `GET /products/by-ids`, store offers and the offline package, but the app target does not call it (see the by-ids requirement). WHEN an active layout store or detected store is known, product searches SHALL include its `storeId` and `storeCode`.

#### Scenario: A new backend route is needed by the app
- **GIVEN** a feature requires data from a route not in this list
- **WHEN** the change is proposed
- **THEN** the proposal adds the route to this requirement and states whether the route is anonymous

#### Scenario: Backend changes a consumed route
- **GIVEN** a backend change alters the path, parameters, or response of a listed route
- **WHEN** the change is proposed
- **THEN** it lists the iOS models and call sites that must change

#### Scenario: Search inside a selected store
- **GIVEN** the active layout store has id `ad61389a-7486-48fa-afa2-9b5e4132f6a8` and code `SPAR-Leonding-001`
- **WHEN** the customer searches „milch“
- **THEN** the request contains `storeId=ad61389a-7486-48fa-afa2-9b5e4132f6a8` and `storeCode=SPAR-Leonding-001`

#### Scenario: Search without store context
- **GIVEN** no store is active or detected
- **WHEN** the customer searches „milch“
- **THEN** the request contains only `q` and `size`

### Requirement: Store and layout responses are decoded tolerantly
The iOS app SHALL decode store lists from a bare array or from an envelope with `stores`, `items`, or `data`; SHALL decode store coordinates from `latitude`/`lat`, `longitude`/`lng`/`lon`, nested `coordinate` or `location` objects, and numeric or string values; SHALL decode layouts from a bare layout object, from `MobileLayoutResponse.layout`, or from an envelope with `layout`, `data`, `current`, or `version`; and SHALL decode layout history from a bare array or an envelope with `versions`, `history`, `items`, or `data`. Tolerance SHALL cover shape and number spelling only: a JSON number that is not finite or does not fit the integer type it is converted to SHALL NOT be converted by a trapping conversion and SHALL make the decoding throw `DecodingError.dataCorrupted` (see the requirement "Layout numbers outside their range are rejected, not trapped").

#### Scenario: Coordinates arrive as strings
- **GIVEN** a store response contains `"latitude": "48.2680495"`
- **WHEN** the app decodes the store
- **THEN** `latitude` equals 48.2680495

#### Scenario: Layout is wrapped
- **GIVEN** `/mobile/stores/{id}/layout/current` returns `{ "storeId": …, "layoutId": …, "layout": { … } }`
- **WHEN** the app decodes the response
- **THEN** the nested layout is applied

#### Scenario: Layout id is numeric
- **GIVEN** a layout history entry has `"layoutId": 1718000000000`
- **WHEN** the app decodes it
- **THEN** the id is stored as the string `"1718000000000"`

### Requirement: Layout elements accept beacon identity aliases
The iOS app SHALL decode layout element beacon identity from `beaconUUID`, `uuid`, or the first segment of `identityKey`; major from `beaconMajor`, `major`, or the second segment of `identityKey`; minor from `beaconMinor`, `minor`, or the third segment of `identityKey`; and the beacon label from `beaconId` or `beaconCode`. Beacon UUIDs SHALL be normalized to lowercase hyphenated form from hyphenated, braced, or 32-character hexadecimal input, and invalid UUIDs SHALL decode as absent.

#### Scenario: Identity key only
- **GIVEN** a beacon element has `"identityKey": "e2c56db5dffb48d2b060d0f5a71096e0:1:7"`
- **WHEN** the element is decoded
- **THEN** UUID is `e2c56db5-dffb-48d2-b060-d0f5a71096e0`, major is 1, and minor is 7

#### Scenario: Malformed UUID
- **GIVEN** a beacon element has `"beaconUUID": "not-a-uuid"`
- **WHEN** the element is decoded
- **THEN** the element has no beacon UUID and is not used as an iBeacon ranging constraint

### Requirement: Layout meter is derived from category when missing
WHEN a layout element has no `meter` value and its `category` contains a slash-separated second segment, the iOS app SHALL use the integer value of that segment as the element meter.

#### Scenario: Category carries meter
- **GIVEN** an element with `"category": "310/2"` and no `meter`
- **WHEN** it is decoded
- **THEN** `effectiveMeter` is 2 and `resolvedCategoryCode` is `310/2`

### Requirement: Product responses accept array or page shapes
The iOS product search store SHALL decode product results from a bare array or from an object with `content`, `products`, or `items`, SHALL decode each product independently with `id`, `name`, `price`, and `layoutCode`, and SHALL skip products that cannot be decoded instead of discarding the whole result.

#### Scenario: Paged product response
- **GIVEN** the backend returns `{ "content": [ … ] }`
- **WHEN** the planning tab receives it
- **THEN** the products in `content` are shown

#### Scenario: One product lacks a price
- **GIVEN** the backend returns three products and the second has `"price": null`
- **WHEN** the response is decoded
- **THEN** the first and third products are shown

### Requirement: Recipe responses accept array or page shapes
The iOS recipe store SHALL decode recipe lists from a bare array or from `RecipePageResponse` with `content`, `page`, `size`, and `totalElements`, SHALL decode timestamps of recipes as plain strings, and SHALL decode mapping states `MAPPED`, `UNMAPPED`, `MULTIPLE_CANDIDATES`, `UNAVAILABLE_IN_STORE`, and `PRODUCT_WITHOUT_LAYOUT`.

#### Scenario: Recipe page is returned
- **GIVEN** `/mobile/recipes` returns a page with two recipes
- **WHEN** the recipe tab loads
- **THEN** both recipes are listed

### Requirement: Stale responses never overwrite newer state
Every iOS store that issues repeatable requests SHALL tag each request with a fresh request identifier or load generation and SHALL discard a response whose identifier no longer matches the latest request. This applies to product search, recipe list, recipe detail, recipe mapping, upsell plans, and all layout loads.

#### Scenario: Customer types quickly
- **GIVEN** a search for „mil“ is in flight
- **WHEN** a search for „milch“ starts and the „mil“ response arrives later
- **THEN** the „mil“ response is ignored

#### Scenario: Store changes during layout load
- **GIVEN** a layout load for store A is in flight
- **WHEN** a layout load for store B starts
- **THEN** the late store A response is ignored and logged as an outdated generation

### Requirement: Layout requests validate HTTP status
The iOS positioning manager SHALL treat a layout, store, or history response as a failure WHEN there is a transport error, the response is not an HTTP response, the status is outside 200–299, or the body is empty, and SHALL expose the German error texts „Die Layout-Antwort ist ungueltig.“, „Der Server antwortete mit Status <code>.“, „Der Server hat kein Layout zurueckgegeben.“, and „Das Layout konnte nicht decodiert werden.“.

#### Scenario: Server returns 500
- **GIVEN** `/mobile/stores/{id}/layout/current` returns HTTP 500
- **WHEN** the response is processed
- **THEN** the layout load fails with „Der Server antwortete mit Status 500.“

### Requirement: Upsell requests use bounded timeouts
The iOS upsell store SHALL send `POST /mobile/upsell/plan` with JSON content type and a 25-second timeout, and SHALL send `POST /mobile/upsell/events` and `POST /mobile/upsell/dismiss` as fire-and-forget requests with a 3-second timeout whose results do not affect the UI.

> **Status 2026-12-12 — PROFILE full ONLY:** `UpsellModel` makes no request when `AppEnvironment.allowsExtendedFeatures` is false (shipped profile `pilot`). Tracked: none.

#### Scenario: Event endpoint is unreachable
- **GIVEN** the network is unavailable
- **WHEN** the app reports a `shown` event
- **THEN** the prompt stays visible and no error is presented

#### Scenario: Plan request is slow
- **GIVEN** the backend needs 20 seconds for a plan
- **WHEN** the app waits for the response
- **THEN** the request is not aborted before 25 seconds

### Requirement: Upsell plan payload reflects local list state only
WHEN the iOS app requests an upsell plan, the request body SHALL contain `storeId`, `storeCode`, `shoppingListId` (local list UUID string), `currentListProductIds` (product ids of open items), `completedProductIds` (product ids of done, missing, or skipped items), `source`, and `opportunities` with `opportunityId`, `triggerProductIds`, and `triggerProductNames`, and SHALL contain no customer identity, device identity, or position.

> **Status 2026-12-12 — PROFILE full ONLY:** the plan is requested only in profile `full` (`UpsellModel`); the shipped profile `pilot` sends no upsell payload. `shoppingListId` is the stable local UUID of the list (`list.id.uuidString`), identical across plans of the same list. Tracked: none.

#### Scenario: Plan request is inspected
- **GIVEN** an active tour with two stops
- **WHEN** the plan request is encoded
- **THEN** it contains two `station:shelf-<id>` opportunities and no position or device fields

### Requirement: Upsell events describe prompt interactions
The iOS app SHALL report upsell events with `eventType` values `shown`, `accepted`, `dismissed`, `suppressed`, and `failed`, SHALL set `sessionId` to null, and SHALL put `opportunityId`, comma-separated `triggerProductIds`, `responseSource`, `preloaded`, or failure `stage` and `reason` into a sorted-key JSON string in `metadataJson`.

> **Status 2026-12-12 — PROFILE full ONLY:** no upsell event is sent in the shipped profile `pilot`. Tracked: none.

#### Scenario: Plan request fails
- **GIVEN** the plan response cannot be decoded
- **WHEN** the failure is handled
- **THEN** a `failed` event with metadata `{"reason":"http_or_decode","stage":"plan"}` is sent

#### Scenario: Customer accepts a suggestion
- **GIVEN** a prompt is visible
- **WHEN** the customer adds a suggestion
- **THEN** an `accepted` event with `checkedProductId` and `suggestedProductId` is sent

### Requirement: By-ids request refuses more than 100 ids without crashing
The iOS app's `ProductsByIdsEndpoint` SHALL accept at most 100 distinct product ids and SHALL report a larger number by throwing the typed error `ProductsByIdsEndpoint.IDLimitError.tooManyIDs(count:max:)` from its initialiser, where `count` is the number of distinct ids and `max` is 100. It SHALL NOT terminate the process, SHALL NOT silently drop ids and SHALL NOT build a request for such input. Ids SHALL be counted after removal of duplicates, so that input with more than 100 entries but at most 100 distinct ids is accepted.

> **Status 2026-12-12 — NOT WIRED:** the limit holds in `IndooroKit` (`ProductsByIdsEndpoint`, `ShoppingListRefreshCoordinator`), but `indooroApp/` has no caller, so the app never requests by-ids. Tracked: none (EP-79 app wiring open).

#### Scenario: 101 distinct ids
- **GIVEN** the ids 1 to 101
- **WHEN** a by-ids endpoint is created
- **THEN** creation throws `IDLimitError.tooManyIDs(count: 101, max: 100)` and no endpoint exists

#### Scenario: Duplicates do not count twice
- **GIVEN** 150 ids that contain exactly 100 distinct values
- **WHEN** a by-ids endpoint is created
- **THEN** creation succeeds and the query is `ids=` followed by the 100 values in ascending order

#### Scenario: Exactly 100 ids
- **GIVEN** the ids 1 to 100
- **WHEN** a by-ids endpoint is created
- **THEN** creation succeeds and `ids.count` is 100

#### Scenario: The limit matches the refresh batch size
- **GIVEN** the batch size of the shopping list refresh and the maximum of the by-ids endpoint
- **WHEN** they are compared
- **THEN** both are 100

### Requirement: All iOS requests validate HTTP status
Every iOS request whose response is used by the UI SHALL treat transport errors, non-HTTP responses, status codes outside 200–299, and empty bodies as failures, and SHALL expose a German error message that includes the HTTP status code WHEN one is available.

> **Status 2026-12-12 — PARTLY MET:** networking is migrated halfway. Product, recipe and upsell calls go through the typed endpoints of `IndooroNetworking`; `BeaconManager` still builds store, layout and history URLs as strings and sends them through `LegacyGETEndpoint` (`indooroApp/Utilities/LegacyGETEndpoint.swift`), and generated OpenAPI types are used only by the upsell and recipe endpoints (feature profile `full`) and in contract tests. Both paths go through `APIClient`; the open part is the unfinished migration, not a known missing status check. Tracked: KI-20.

#### Scenario: Recipe route returns 503
- **GIVEN** `GET /mobile/recipes` returns HTTP 503 with an HTML body
- **WHEN** the recipe tab loads
- **THEN** the error state shows a message containing „503“ instead of a decoding error

### Requirement: Dates are decoded with optional fractional seconds
The iOS app SHALL decode ISO-8601 timestamps from backend and transfer payloads both with and without fractional seconds and with a `Z` or numeric offset.

#### Scenario: Plan expiry with microseconds
- **GIVEN** a plan response with `"expiresAt": "2026-09-17T10:30:00.123456Z"`
- **WHEN** the response is decoded
- **THEN** decoding succeeds and the cached opportunities expire at that instant

### Requirement: Store and layout metadata fields are decoded
The iOS app SHALL decode `address` from mobile store summaries and use it as the store subtitle when present, and SHALL decode `source` and `fallback` from mobile layout responses and keep them with the applied layout.

#### Scenario: Store with address
- **GIVEN** a store with `"address": "Poststraße 10, 4060 Leonding"`
- **WHEN** the store card is rendered
- **THEN** the subtitle reads „Poststraße 10, 4060 Leonding“

#### Scenario: Layout response marked as fallback
- **GIVEN** `GET /mobile/stores/{id}/layout/current` returns `"fallback": true`
- **WHEN** the layout is applied
- **THEN** the app knows that the layout is not the store's persisted active layout

### Requirement: Upsell dismissal window is accepted by the backend
The backend SHALL accept `suppressMinutes` values from 1 to 43 200 in `POST /mobile/upsell/dismiss`, and the iOS app SHALL send 1 440 minutes WHEN the customer chooses „Nicht mehr für dieses Produkt“.

#### Scenario: One-day suppression
- **GIVEN** the customer taps „Nicht mehr für dieses Produkt“
- **WHEN** the dismissal request with `suppressMinutes=1440` is sent
- **THEN** the backend responds with a 2xx status and stores a suppression of 24 hours

#### Scenario: Excessive suppression
- **GIVEN** a client sends `suppressMinutes=43201`
- **WHEN** the backend validates the request
- **THEN** it responds with HTTP 400

### Requirement: Layout numbers outside their range are rejected, not trapped
Decoding `LayoutData`, `LayoutElement` and `LayoutVersionSummary` SHALL NOT terminate the process for any JSON input. A number for `beaconMajor`, `beaconMinor`, `measuredPowerDbm`, `major` or `minor` that is not finite or whose truncated value is outside `Int` SHALL throw `DecodingError.dataCorrupted` whose coding path ends in that key. An integral number for `layoutId` outside `Int64` SHALL throw `DecodingError.dataCorrupted`. `gridSize.width` and `gridSize.height` SHALL be finite and within 0 to 1000 inclusive, and element `x`, `y`, `width` and `height` SHALL be finite with an absolute value of at most 2000; otherwise decoding SHALL throw `DecodingError.dataCorrupted`. A fractional number within range for `beaconMajor` or `beaconMinor` SHALL keep decoding as its truncation, and strings that do not parse as `Int` SHALL keep decoding as absent. Every value that decoded before this requirement and satisfies these bounds SHALL decode to the same value.

#### Scenario: Beacon major beyond Int
- **GIVEN** a beacon element with `"beaconMajor": 1e30`
- **WHEN** the element is decoded with `JSONDecoder`
- **THEN** decoding throws `DecodingError.dataCorrupted` and the coding path ends in `beaconMajor`

#### Scenario: Value between Int64 and Double range
- **GIVEN** a beacon element with `"beaconMinor": 18446744073709551615` or `"beaconMajor": 9.3e18` or `-1e30`
- **WHEN** the element is decoded
- **THEN** decoding throws `DecodingError.dataCorrupted`

#### Scenario: Measured power and aliases use the same rule
- **GIVEN** a beacon element with `"measuredPowerDbm": 1e30`, or with `"major": 1e30` and no `beaconMajor`
- **WHEN** the element is decoded
- **THEN** decoding throws `DecodingError.dataCorrupted`

#### Scenario: Layout id beyond Int64
- **GIVEN** a layout with `"layoutId": 1e30` or `18446744073709551615`
- **WHEN** the layout is decoded
- **THEN** decoding throws `DecodingError.dataCorrupted` and the coding path ends in `layoutId`

#### Scenario: Valid numbers are unchanged
- **GIVEN** a beacon element with `"beaconMajor": 65535`, `"beaconMinor": "7"`, `"measuredPowerDbm": -59.0` and a layout with `"layoutId": 1718000000000`
- **WHEN** they are decoded
- **THEN** the values are 65535, 7, -59 and `"1718000000000"`

#### Scenario: Fraction and unparsable string keep their behaviour
- **GIVEN** a beacon element with `"beaconMajor": 1.5` and another with `"beaconMajor": "abc"`
- **WHEN** they are decoded
- **THEN** the first has major 1 and the second has no major

#### Scenario: Grid size outside the backend limit
- **GIVEN** a layout with `"gridSize": {"width": 1e30, "height": 10}`, or a negative width, or a width of 1001
- **WHEN** the layout is decoded
- **THEN** decoding throws `DecodingError.dataCorrupted` and no graph is built from it

#### Scenario: Element geometry beyond the bound
- **GIVEN** an element with `"x": 1e30` or `"width": 5000`
- **WHEN** the element is decoded
- **THEN** decoding throws `DecodingError.dataCorrupted`

#### Scenario: Token Foundation cannot hold
- **GIVEN** a beacon element with `"beaconMajor": 1e999`
- **WHEN** the element is decoded
- **THEN** the process does not terminate, and decoding either throws a `DecodingError` or yields no major

### Requirement: Display and pipeline conversions of decoded numbers never trap
Code that converts a `Double` taken from decoded data to an integer for display, sorting or validation SHALL use a total conversion (`NumericConversion`) and SHALL NOT call `Int(_:)` or `Int64(_:)` on it directly. A recipe ingredient `quantity` that is not representable as `Int` SHALL be shown through `String(Double)`; a shopping list item whose `addedAt` is out of range SHALL get a saturated `effectiveSortOrder`; a layout reference power that is not representable SHALL be skipped like any other invalid value.

#### Scenario: Huge recipe quantity
- **GIVEN** an ingredient decoded from `"quantity": 1e30` without `quantityText`
- **WHEN** `amountText` and `quantityTextForList` are read
- **THEN** both return `1e+30` and the process does not terminate

#### Scenario: Infinite recipe quantity
- **GIVEN** an ingredient built with quantity `Double.infinity`
- **WHEN** `amountText` is read
- **THEN** it returns `inf` and the process does not terminate

#### Scenario: Stored list item with an absurd date
- **GIVEN** a stored shopping list item whose `addedAt` decodes to a date of 1e30 seconds and that has no `sortOrder`
- **WHEN** `effectiveSortOrder` is read
- **THEN** it returns `Int.max`

#### Scenario: Reference power not representable
- **GIVEN** `ReferenceRSSI.select(layout: 1e30, advertisedByte: -59, advertisedLevel: nil, default: -65)`
- **WHEN** it is evaluated
- **THEN** the layout stage is skipped and the result is -59

### Requirement: Layout elements without coordinates are ignored
When the iOS app decodes a layout, an element of `elements` whose `x` or `y` is absent or `null` SHALL be ignored: it SHALL NOT appear in `LayoutData.elements`, it SHALL block no cell, and it SHALL NOT make the layout fail to decode. All other elements SHALL be kept in their original order and decoded exactly as before. Ignoring SHALL cover only an absent or `null` `x` or `y`: an element with a coordinate of another JSON type, an element that is not an object, and any other decoding error of an element that has both coordinates (a missing `id` or `type`, a value rejected by a numeric range rule) SHALL still make the layout decoding throw. Decoding a single `LayoutElement` directly SHALL still require `x` and `y`.

#### Scenario: One element without x
- **GIVEN** a layout with the elements `{"id":1,"type":"shelf","x":0,"y":0}`, `{"id":2,"type":"shelf","y":0,"width":1,"height":1}` and `{"id":3,"type":"shelf","x":2,"y":0}`
- **WHEN** the layout is decoded with `JSONDecoder`
- **THEN** decoding succeeds and `elements` has the ids 1 and 3 in this order

#### Scenario: Null coordinate
- **GIVEN** an element with `"x": 1` and `"y": null`
- **WHEN** the layout containing it is decoded
- **THEN** the element is ignored and the other elements are decoded

#### Scenario: Every element lacks a coordinate
- **GIVEN** a layout whose only elements lack `x` or `y`
- **WHEN** it is decoded
- **THEN** decoding succeeds with an empty `elements` array

#### Scenario: Wrong type is not missing
- **GIVEN** an element with `"x": "3"`
- **WHEN** the layout containing it is decoded
- **THEN** decoding throws `DecodingError.typeMismatch`

#### Scenario: Other element errors still fail the layout
- **GIVEN** an element with `x` and `y` but without `type`
- **WHEN** the layout containing it is decoded
- **THEN** decoding throws `DecodingError.keyNotFound`

#### Scenario: Directly decoded element
- **GIVEN** the JSON `{"id":1,"type":"shelf","y":0}`
- **WHEN** it is decoded as a single `LayoutElement`
- **THEN** decoding throws `DecodingError.keyNotFound`

#### Scenario: Conformance vector
- **GIVEN** the vector `invalid-size-ignored-and-missing-size`
- **WHEN** the Swift conformance runner builds the layout
- **THEN** the layout decodes, the element without `x` blocks no cell, and the case is no longer flagged as not decodable

