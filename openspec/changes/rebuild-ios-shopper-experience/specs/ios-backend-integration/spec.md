# ios-backend-integration delta

## MODIFIED Requirements

### Requirement: Layout requests validate HTTP status
`StoreContext` SHALL treat a store list or layout response as a failure WHEN there is a transport error, the status is outside 200–299, or the body cannot be decoded, and SHALL expose a German reason: „Der Server meldet einen Fehler (HTTP <code>).“, „Die Anfrage hat zu lange gedauert.“, „Die Verbindung zum Server ist nicht verfügbar.“, „Der Marktplan konnte nicht gelesen werden.“ for a layout and „Filialen konnten nicht gelesen werden.“ for the store list.

#### Scenario: Server returns 500
- **GIVEN** `/mobile/stores/{id}/layout/current` returns HTTP 500 and no offline copy of that store exists
- **WHEN** the response is processed
- **THEN** the selection fails with „Der Server meldet einen Fehler (HTTP 500).“

### Requirement: iOS app consumes a fixed set of anonymous routes
The iOS app SHALL consume only the following backend routes: `GET /mobile/stores`, `GET /mobile/stores/beacon-identities`, `GET /mobile/stores/by-beacon?uuid&major&minor`, `GET /mobile/stores/{storeId}/layout/current` with the lowercase store UUID, `GET /layout/current`, `GET /layout/history?limit`, `GET /layout/versions/{layoutId}` with a path-encoded id, `GET /products/search?q&size[&storeId&storeCode]`, `GET /products?size[&storeId&storeCode]`, `GET /products/by-ids?ids[&storeId&storeCode]` (at most 100 ids per request), `GET /mobile/recipes?page&size[&tag]`, `GET /mobile/recipes/search?q&page&size`, `GET /mobile/recipes/{recipeId}`, `GET /mobile/recipes/{recipeId}/product-mapping[?storeId&storeCode]`, `POST /mobile/upsell/plan`, `POST /mobile/upsell/events`, and `POST /mobile/upsell/dismiss` (the three upsell routes are called in profile `full` only), and `GET /products/{productId}` (study mode only: `StudySessionView` resolves task products through `LegacyGETEndpoint`). Further client code exists for store offers and the offline package, but the app target does not call it. WHEN a store is active, product searches and category requests SHALL include its `storeId` and `storeCode`.

#### Scenario: A new backend route is needed by the app
- **GIVEN** a feature requires data from a route not in this list
- **WHEN** the change is proposed
- **THEN** the proposal adds the route to this requirement and states whether the route is anonymous

#### Scenario: Backend changes a consumed route
- **GIVEN** a backend change alters the path, parameters, or response of a listed route
- **WHEN** the change is proposed
- **THEN** it lists the iOS models and call sites that must change

#### Scenario: Search inside a selected store
- **GIVEN** the active store has id `ad61389a-7486-48fa-afa2-9b5e4132f6a8` and code `SPAR-Leonding-001`
- **WHEN** the customer searches „milch“
- **THEN** the request contains `storeId=ad61389a-7486-48fa-afa2-9b5e4132f6a8` and `storeCode=SPAR-Leonding-001`

#### Scenario: Search without store context
- **GIVEN** no store is active
- **WHEN** the customer searches „milch“
- **THEN** the request contains only `q` and `size`

### Requirement: Product responses accept array or page shapes
The iOS product search store SHALL decode product results from a bare array or from an object with `content`, `products`, or `items`, SHALL decode each product independently with `id`, `name`, `price`, and `layoutCode`, and SHALL skip products that cannot be decoded instead of discarding the whole result.

#### Scenario: Paged product response
- **GIVEN** the backend returns `{ "content": [ … ] }`
- **WHEN** the „Suchen“ tab receives it
- **THEN** the products in `content` are shown

#### Scenario: One product lacks a price
- **GIVEN** the backend returns three products and the second has `"price": null`
- **WHEN** the response is decoded
- **THEN** the first and third products are shown

### Requirement: All iOS requests validate HTTP status
Every iOS request whose response is used by the UI SHALL treat transport errors, non-HTTP responses, status codes outside 200–299, and empty bodies as failures, and SHALL expose a German error message that includes the HTTP status code WHEN one is available.

> **Status 2026-12-22 — PARTLY MET:** networking is migrated halfway. Product, recipe and upsell calls go through the typed endpoints of `IndooroNetworking`; `StudySessionView` still builds its product URL as a string and sends it through `LegacyGETEndpoint` (`indooroApp/Utilities/LegacyGETEndpoint.swift`), and generated OpenAPI types are used only by the upsell and recipe endpoints (feature profile `full`) and in contract tests. Both paths go through `APIClient`; the open part is the unfinished migration, not a known missing status check. Tracked: KI-20.

#### Scenario: Recipe route returns 503
- **GIVEN** `GET /mobile/recipes` returns HTTP 503 with an HTML body
- **WHEN** the recipe tab loads
- **THEN** the error state shows a message containing „503“ instead of a decoding error

### Requirement: Store and layout metadata fields are decoded
The iOS app SHALL decode `address` from mobile store summaries and use it as the store subtitle when present, and SHALL decode `source` and `fallback` from mobile layout responses and keep them with the applied layout.

#### Scenario: Store with address
- **GIVEN** a store with `"address": "Poststraße 10, 4060 Leonding"`
- **WHEN** its row in the store picker is rendered
- **THEN** the subtitle reads „Poststraße 10, 4060 Leonding“

#### Scenario: Layout response marked as fallback
- **GIVEN** `GET /mobile/stores/{id}/layout/current` returns `"fallback": true`
- **WHEN** the layout is applied
- **THEN** the app knows that the layout is not the store's persisted active layout
