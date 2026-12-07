## MODIFIED Requirements

### Requirement: iOS app consumes a fixed set of anonymous routes
The iOS app SHALL consume only the following backend routes: `GET /mobile/stores`, `GET /mobile/stores/beacon-identities`, `GET /mobile/stores/by-beacon?uuid&major&minor`, `GET /mobile/stores/{storeId}/layout/current` with the lowercase store UUID, `GET /layout/current`, `GET /layout/history?limit`, `GET /layout/versions/{layoutId}` with a path-encoded id, `GET /products/search?q&size`, `GET /products?size`, `GET /mobile/stores/{storeId}/offline-package/manifest` and `GET /mobile/stores/{storeId}/offline-package/parts/{part}` with the lowercase store UUID and `part` one of `layout`, `beacons`, `catalogue`, `GET /mobile/recipes?page&size[&tag]`, `GET /mobile/recipes/search?q&page&size`, `GET /mobile/recipes/{recipeId}`, `GET /mobile/recipes/{recipeId}/product-mapping[?storeId&storeCode]`, `POST /mobile/upsell/plan`, `POST /mobile/upsell/events`, and `POST /mobile/upsell/dismiss`. A change that needs a route that is not in this list SHALL add it to this requirement and state whether it is anonymous. A change that alters the path, parameters or response of a listed route SHALL list the iOS models and call sites that must change. Both sentences are proposal rules, checked in review.

#### Scenario: Offline package request is built
- **GIVEN** the store UUID `7F3A0000-0000-4000-8000-00000000ABCD` and the part `catalogue`
- **WHEN** the endpoint is built
- **THEN** the path is `/mobile/stores/7f3a0000-0000-4000-8000-00000000abcd/offline-package/parts/catalogue`, the method is GET and no body, no `Authorization` and no extra header is set
