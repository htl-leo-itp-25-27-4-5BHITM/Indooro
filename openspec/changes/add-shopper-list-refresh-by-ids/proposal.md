## Why

A shopping list item stores a snapshot of the product place. `ShoppingListItem.layoutCode` is copied from `Product.layoutCode` when the item is added (`ShoppingModels.swift`, `init(product:)`), is never refreshed, and `ShoppingStopResolver.resolve` (`indooroApp/Managers/ShoppingListManager.swift`) turns every open item with a matching shelf into a tour stop. Verified consequences once `add-product-availability-and-relocation` (EP-44) is in the backend:

- A product that was moved after the item was added keeps the old place in the list; the shopper is routed to a shelf where it is not. EP-44 states this itself ("a list item added before the relocation keeps the old `layoutCode` until the app refreshes it") and names the split-off: refresh of list items through `GET /api/products/by-ids`, skip of `UNAVAILABLE` items in the tour, text "verlegt".
- A sold-out or discontinued product stays a tour stop (the shopper walks to an empty shelf). The only existing escape is the manual statuses `missing` and `skipped` (`ShoppingListItemStatus`), which the shopper sets after the walk.
- `Product` (`IndooroModels/Product.swift`) has four fixed fields and cannot carry the new `availability` and `availabilityReason` of EP-44, so even a freshly searched product cannot tell the app that it is unavailable.
- `TourPlanner` (`IndooroNavigation/TourPlanner.swift`) is already correct for what it gets: it orders the `TourPlanStop`s it is handed. The decision which items become stops is made earlier, in the app resolver. That is where the skip belongs; the planner and the backend route order of EP-38 stay unchanged.

## What Changes

- Models (`IndooroModels`, pure, Linux): `Product` gets optional `availability` and `availabilityReason` with tolerant decoding (unknown value = available, a broken value never drops the product); `ShoppingListItem` gets four optional fields (`availability`, `availabilityReason`, `previousLayoutCode`, `availabilityCheckedAt`) decoded with `decodeIfPresent`, so stored lists and `.indoorolist` files of older app versions stay valid.
- New pure `ShoppingListRefresh` (`IndooroModels`): which product ids to ask for (open items with a `productID`, distinct, sorted, batches of at most 100), how a response is applied to a list (layout code and availability overwritten from the answer, previous place remembered for relocated items, items missing in the answer left untouched, only items that are still open at apply time), throttle rule, German notice texts.
- Tour: `ShoppingListItem.isRoutable` (open and not `UNAVAILABLE`); the resolver puts unavailable open items into a new `unavailableItems` list of `ShoppingRouteSnapshot` (not into `unresolvedItems`, not a stop, not counted as remaining or in the progress denominator). The item status is not changed, so the item becomes routable again when the product returns.
- Network: `ProductsByIdsEndpoint` (`GET /products/by-ids?ids=…[&storeId][&storeCode]`) in `IndooroNetworking`, a `ShoppingListRefreshService` in the app that refreshes the selected list when it is opened, when a tour starts and when the app becomes active (at most once per 5 minutes per list), silent on errors.
- UI: German notice on the list row and stop card ("Verlegt – neuer Platz in der Karte", "Derzeit nicht verfügbar", "Nicht mehr im Sortiment"), a section "Nicht verfügbar" in the list and tour view, VoiceOver labels.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `mobile-shopping-lists`: refresh of item places and availability, skip of unavailable items in route stops, notices, persistence of the new optional fields (ADDED requirements).
- `ios-backend-integration`: the app consumes `GET /products/by-ids` (MODIFIED: the fixed route list), tolerant decoding of the availability fields (ADDED).

## Impact

- Swift, new files: `Packages/IndooroKit/Sources/IndooroModels/ProductAvailability.swift`, `ShoppingListRefresh.swift`, `Packages/IndooroKit/Sources/IndooroNetworking/ProductsByIdsEndpoint.swift` (Apple only), app file `indooroApp/Managers/ShoppingListRefreshService.swift`; tests `Packages/IndooroKit/Tests/IndooroModelsTests/ProductAvailabilityDecodingTests.swift`, `ShoppingListRefreshTests.swift`, `ShoppingRouteAvailabilityTests.swift`, `Packages/IndooroKit/Tests/IndooroNetworkingTests/ProductsByIdsEndpointTests.swift`, `MCindooroAppTests/ShoppingListRefreshServiceTests.swift`.
- Swift, edited: `IndooroModels/Product.swift`, `IndooroModels/ShoppingModels.swift`, `indooroApp/Managers/ShoppingListManager.swift` (`ShoppingStopResolver.resolve`, one mutation entry for the refresh), `indooroApp/Views/Main/ShoppingFeatureViews.swift` and `ShoppingTransferViews.swift` only where rows are drawn.
- Not edited: `TourPlanner.swift`, `IndooroNavigation/**`, `ShoppingTransferModels.swift` (the `.indoorolist` file does not carry availability; the receiving app refreshes itself), `ShoppingListRepository` schema (stays 2, additive optional keys).
- Backend and contract: no change here; consumes `GET /api/products/by-ids` and the fields `availability`, `availabilityReason` of EP-44 (hard dependency, the route must exist in `api/openapi/indooro-mobile.yaml`). The Swift contract copy under `IndooroNetworking/openapi.yaml` follows that file; this change regenerates it only if the repository process requires it (task 0.4).
- Dependencies by EP id: hard EP-44. Soft EP-38 (if the app one day posts stops to the backend route order, it must post only routable items; stated, not built), EP-74 (offline catalogue client: offline there is no refresh, the stored state is used), EP-75 (sync client: new item fields must be part of its merge; merge rule open).
- Shared files that can conflict (lane `swift`, one writing change at a time): `ShoppingModels.swift`, `ShoppingListManager.swift`, `ShoppingFeatureViews.swift` (EP-75, EP-74, EP-78 touch list or tour views). Cloud class 2: model, refresh logic and endpoint are testable on Linux (`swift test` with the portable targets); endpoint tests, service, resolver and views are `(Lokal: macOS/Xcode)`.
- No Flyway migration, no new dependency, no backend change. Size about 500 to 700 changed lines including tests.
- NOT in this change: backend work (EP-44), customer web, a manual "go anyway" action for unavailable items, push or background refresh, updating name or price from the answer (open question), deleting items whose product no longer exists, any change of `TourPlanner`, EP-38 route order or the transfer package, availability for free-text (non-product) items.
