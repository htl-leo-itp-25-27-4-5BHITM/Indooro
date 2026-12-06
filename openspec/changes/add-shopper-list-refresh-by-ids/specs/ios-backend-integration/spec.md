## MODIFIED Requirements

### Requirement: iOS app consumes a fixed set of anonymous routes
The iOS app SHALL consume only the following backend routes: `GET /mobile/stores`, `GET /mobile/stores/beacon-identities`, `GET /mobile/stores/by-beacon?uuid&major&minor`, `GET /mobile/stores/{storeId}/layout/current` with the lowercase store UUID, `GET /layout/current`, `GET /layout/history?limit`, `GET /layout/versions/{layoutId}` with a path-encoded id, `GET /products/search?q&size`, `GET /products?size`, `GET /products/by-ids?ids[&storeId][&storeCode]` with at most 100 comma-separated ids, `GET /mobile/recipes?page&size[&tag]`, `GET /mobile/recipes/search?q&page&size`, `GET /mobile/recipes/{recipeId}`, `GET /mobile/recipes/{recipeId}/product-mapping[?storeId&storeCode]`, `POST /mobile/upsell/plan`, `POST /mobile/upsell/events`, and `POST /mobile/upsell/dismiss`.

#### Scenario: A new backend route is needed by the app
- **GIVEN** a feature requires data from a route not in this list
- **WHEN** the change is proposed
- **THEN** the proposal adds the route to this requirement and states whether the route is anonymous

#### Scenario: Backend changes a consumed route
- **GIVEN** a backend change alters the path, parameters, or response of a listed route
- **WHEN** the change is proposed
- **THEN** it lists the iOS models and call sites that must change

#### Scenario: By-ids request is built
- **GIVEN** the ids 7, 3 and 3 and the store code `S1`
- **WHEN** the endpoint is built
- **THEN** the path is `/products/by-ids` and the query is `ids=3,7` followed by `storeCode=S1`

## ADDED Requirements

### Requirement: Product availability fields are decoded tolerantly
The iOS app SHALL decode the optional product fields `availability` (`AVAILABLE`, `UNAVAILABLE`, `RELOCATED`) and `availabilityReason` (`OUT_OF_STOCK`, `DISCONTINUED`) so that a missing, unknown or wrongly typed value yields no availability and never makes the product undecodable, and SHALL NOT write the fields when they are absent.

#### Scenario: Unknown availability value
- **GIVEN** a product answer with `"availability": "PAUSED"`
- **WHEN** it is decoded
- **THEN** the product is returned with no availability

#### Scenario: Wrong type
- **GIVEN** a product answer with `"availabilityReason": 5`
- **WHEN** it is decoded
- **THEN** the product is returned with no reason

#### Scenario: Known values
- **GIVEN** a product answer with `"availability": "UNAVAILABLE"` and `"availabilityReason": "OUT_OF_STOCK"`
- **WHEN** it is decoded
- **THEN** the product has availability unavailable and reason out of stock

### Requirement: List refresh responses never overwrite newer list state
The iOS app SHALL tag each list refresh with a generation per list, SHALL discard an answer whose generation is no longer the latest or whose store is no longer the selected store, and SHALL apply an accepted answer to the list state at the time of arrival.

#### Scenario: Store changes during refresh
- **GIVEN** a refresh for store A is in flight
- **WHEN** the customer selects store B and the store A answer arrives
- **THEN** the answer is discarded

#### Scenario: Second refresh overtakes the first
- **GIVEN** two refreshes for the same list were started
- **WHEN** the older answer arrives after the newer one
- **THEN** the older answer is discarded
