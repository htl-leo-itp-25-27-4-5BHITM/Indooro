## Context

Verified state:

- `ShoppingListItem` (`IndooroModels/ShoppingModels.swift`): `productID: Int?`, `layoutCode: String?` (snapshot), `status` (`open`, `done`, `missing`, `skipped`), custom `init(from:)` with `decodeIfPresent` for optional keys; `ShoppingList` holds `items`; `ShoppingRouteSnapshot` has `orderedStops`, `unresolvedItems`, `completedItems`, `totalProductCount`, derived counts and `progressFraction`.
- `Product` (`IndooroModels/Product.swift`): `id`, `name`, `price`, `layoutCode`, synthesised `Codable`. The app decodes lists leniently with `LossyDecodableArray<Product>` (`ProductSearchStore.decodeProducts`): a product that fails to decode is dropped.
- `ShoppingStopResolver.resolve` (app target): open items sorted by list order; item without `layoutCode` or without a matching shelf goes to `unresolvedItems`; the rest is grouped per shelf into `ShoppingStop`s (`orderSeed` = minimum sort order); `totalStopCount` and `totalProductCount` are computed from all items. `orderedStops` calls `TourPlanner.order` with `TourPlanStop`s derived from stops.
- Persistence: `ShoppingListSnapshot` schema 2 (`lists.json`), standard `JSONEncoder`; items without new keys must still load (spec "Item from an older app version").
- Networking (Apple only): `Endpoint` structs (`ProductListEndpoint`, `ProductCollectionEndpoint` with `storeID` and `storeCode`), `RawJSON` responses for tolerant decoding. `IndooroModels`, `IndooroNavigation`, `IndooroUpsell` build on Linux (`Package.swift`, `coreOnly`); `IndooroNetworking` and `IndooroPersistence` do not.
- Backend contract of EP-44 (its `design.md` decision 6): `GET /api/products/by-ids?ids=1,2,3&storeId=|storeCode=`, at most 100 ids, 400 above that or for a non-numeric id, missing products absent from the array, public, store scope fail-closed. Shopper view: `RELOCATED` returns `layoutCode` = temporary place and `availability: "RELOCATED"`; `UNAVAILABLE` returns the home `layoutCode` plus `availability` and `availabilityReason` (`OUT_OF_STOCK`, `DISCONTINUED`); an available product has none of the new keys.

## Goals / Non-Goals

**Goals:**
- A list item shows and routes to the current place of its product without the shopper re-adding it.
- An unavailable product is never a tour stop and never blocks "tour finished"; the shopper still sees it and why.
- All decisions are pure functions on Linux; wiring is thin.
- Old stored lists, old transfer files and an old backend (no `by-ids`, no fields) keep working.

**Non-Goals:** see proposal "NOT in this change". Until EP-44 is deployed the refresh request fails with 404 and changes nothing (decision 6).

## Decisions

### 1. Model shapes

```swift
public enum ProductAvailability: String, Codable, Sendable { case available, unavailable, relocated }   // wire: AVAILABLE|UNAVAILABLE|RELOCATED
public enum ProductUnavailableReason: String, Codable, Sendable { case outOfStock, discontinued }         // wire: OUT_OF_STOCK|DISCONTINUED
```
- Wire values are upper case; `init(wire:)` maps them, unknown or wrong type gives `nil` (= available for routing). A custom `init(from:)` on `Product` reads both keys with `try?` so that no value can make the whole product undecodable (the lossy array would otherwise drop it). `Product.init` gets `availability: ProductAvailability? = nil, availabilityReason: ProductUnavailableReason? = nil` (existing call sites unchanged). Encoding writes the keys only when set (`encodeIfPresent`), so existing request bodies and fixtures do not change.
- `ShoppingListItem` additions (all optional, `decodeIfPresent`, encoded only when set): `availability: ProductAvailability?` (`nil` = available), `availabilityReason: ProductUnavailableReason?`, `previousLayoutCode: String?` (place before a relocation, shown nowhere as a code, used only to detect "moved again"), `availabilityCheckedAt: Date?`.
- Alternative rejected: storing the wire strings. Enums give exhaustive `switch` in the notice code and tests.
- Alternative rejected: changing `ShoppingListItemStatus` to add `unavailable`. A status the shopper or the server flips would make stored lists non-backward-compatible (`status` is a required key with a closed enum), and completed-count logic treats statuses as the shopper's own decisions.

### 2. Which ids to refresh

`ShoppingListRefresh.productIDs(in list: ShoppingList) -> [Int]`: `productID` of items with `status == .open`, de-duplicated, ascending. `batches(_ ids: [Int], size: Int = 100) -> [[Int]]` splits for the backend limit. Free-text items (`productID == nil`) and completed items are never requested. Empty list gives no request.

### 3. Applying an answer (pure)

`ShoppingListRefresh.apply(_ products: [Product], to list: ShoppingList, now: Date) -> Result` where `Result { list, changedItemIDs: [UUID], unknownProductIDs: [Int] }`. For every item that is open at apply time with a `productID` present in `products` (first occurrence wins when the backend repeats an id):

| Answer | Item after |
|---|---|
| no availability or `available` | `layoutCode` = answer, `availability`, `availabilityReason`, `previousLayoutCode` = nil |
| `relocated` | `previousLayoutCode` = old item place if it differs from the answer, else keep the stored one when the item was already `relocated`, else nil; `layoutCode` = answer (the temporary place, shopper view); `availability` = `relocated`; reason nil |
| `unavailable` | `layoutCode` = answer (home shelf, kept for display); `availability` = `unavailable`; `availabilityReason` = answer; `previousLayoutCode` nil |

`availabilityCheckedAt` = `now` for every answered item. `updatedAt` = `now` only when one of the other fields changed (so a refresh without news does not reorder anything or look like an edit). Items whose id is not in the answer are untouched and their ids are reported in `unknownProductIDs` (a deleted product is not "unavailable": the backend answer is absence, and EP-44 deliberately keeps products readable instead of deleting them). Items that are `done`, `missing` or `skipped` at apply time are untouched even if they were open when the request started (the response is applied to the current list, never to a copy taken earlier).
- Name and price are not overwritten. Open question 3.
- Duplicate detection in `ShoppingListManager.addProduct` compares `layoutCode`; after a refresh the stored place equals what a new search returns (the shopper view), so the comparison stays consistent.

### 4. Skip in the tour

`ShoppingListItem.isRoutable` = `status.isRoutable && availability != .unavailable`. `ShoppingItemRouting.partition(openItems:) -> (routable, unavailable)` is the single place that decides. `ShoppingStopResolver.resolve` calls it before grouping: only `routable` items become stops or `unresolvedItems`; `unavailable` goes to `ResolvedShoppingList.unavailableItems` and `ShoppingRouteSnapshot.unavailableItems` (new init parameter with default `[]`). Counts:
- `totalProductCount` = quantity of all items except unavailable open ones, so `progressFraction` can reach 1 and the tour can finish when only unavailable items remain.
- `totalStopCount` counts only shelves that hold at least one item that is not an open unavailable item (the existing computation in `ShoppingStopResolver.resolve` looks at all `list.items`; it must skip the unavailable open ones), so `currentStopNumber` ("Stopp k von N") and `completedStopCount` stay consistent with `orderedStops`.
- `remainingProductCount` unchanged (stops + unresolved); new `unavailableProductCount`.
- `ShoppingList.openItemCount` is a list screen figure and stays as it is; the list row shows "n offen, m nicht verfügbar" (task 5.2).
Status is not changed (alternative rejected: set `skipped` automatically: it is irreversible from the shopper's view, would count as "completed" and would hide a product that returns tomorrow). A relocated item is routable and sits at its new shelf, so `TourPlanner` and its order are unaffected.
- Interaction with EP-38: if the app later sends stops to `POST /api/mobile/stores/{storeId}/route-order`, it must build them from routable items only; the backend does not know about the list.

### 5. When to refresh (app wiring)

`ShoppingListRefreshService` (app target, `@MainActor`): `refreshIfDue(listID:)` when the list screen appears, when a tour starts (`startSession`) and when `scenePhase` becomes active with a tour running. Rule `ShoppingListRefresh.isDue(items:now:minInterval: 300)`: due when any requested item has no `availabilityCheckedAt` or the oldest check is older than 300 s. Needs the selected store (`storeCode` or `storeID` as `ProductCollectionEndpoint`); without a store no request is made (the public read is fail-closed, an unscoped request would only fail). One in-flight request per list; the response is dropped if the generation changed (spec "Stale responses never overwrite newer state"); after applying, `ShoppingListManager` persists once and, when a tour is active and any `changedItemIDs` exists, replans through the existing `sync`/`replan` path (a place change is a planning event). A tour in progress is not interrupted by a refresh without changes.

### 6. Errors and old backend

Any failure (offline, 404 because EP-44 is not deployed, 429, 5xx, undecodable body) leaves the list untouched, writes one log line without ids, and shows nothing; the next trigger retries after the throttle interval (a failed request does not set `availabilityCheckedAt`). 400 for more than 100 ids cannot happen (batches). Several batches run sequentially; a failure of one batch keeps the results of earlier batches.

### 7. Notices (customer text, German, du form where addressed)

| State | Row and stop card text | VoiceOver |
|---|---|---|
| `relocated` | "Verlegt – neuer Platz in der Karte" | "<Name>, verlegt, neuer Platz in der Karte" |
| `unavailable`, `outOfStock` | "Derzeit nicht verfügbar" | "<Name>, derzeit nicht verfügbar" |
| `unavailable`, `discontinued` | "Nicht mehr im Sortiment" | "<Name>, nicht mehr im Sortiment" |
| `unavailable`, no reason | "Derzeit nicht verfügbar" | as above |

Texts live in `ShoppingItemNotice` (`IndooroModels`, pure), never show the layout code (the same rule as `ShelfLocationDescriptor`). A section "Nicht verfügbar" lists unavailable items in the list and tour view, with the existing swipe actions "Entfernen" and manual status changes. Information is not conveyed by colour alone.

### 8. Persistence and transfer

Additive optional keys, `schemaVersion` stays 2; an older app that reads a file written by this version ignores the keys (Swift `JSONDecoder` ignores unknown keys). `ShoppingTransferModels` is not changed: a transferred item arrives without availability and is refreshed on the receiver's first trigger.

## Risks / Trade-offs

- Until EP-44 deploys the whole feature is inert (decision 6). Accepted, tested with a 404 stub.
- UNAVAILABLE keeps the home `layoutCode` in the backend shopper view (EP-44 open question 1). If the team blanks it, `layoutCode` would be empty in the answer; this change then keeps the stored place when the answer's `layoutCode` is blank (task 2.2 covers it), so the item still shows where it normally is.
- A shopper who sees "Derzeit nicht verfügbar" may still find the product (stock lists are never perfect). Mitigation: the item stays on the list and can be handled by hand; a "go anyway" action is open question 2.
- Refresh traffic: one GET per 100 ids per 5 minutes per list while the screen is used; below the existing product reads.
- Lane `swift` conflicts in `ShoppingListManager.swift` and `ShoppingFeatureViews.swift`; this change starts only when no other change of the lane that edits them is in progress.

## Migration Plan

None for data. Roll out the app after EP-44 is deployed. Rollback: app downgrade; extra keys in `lists.json` are ignored.

## Test Strategy

- Linux (`swift test`, portable targets): decoding of `Product` with and without the fields, unknown value, wrong type, encode without new keys; item decoding of an old stored item; `ShoppingListRefresh` (ids, batches, every table row, stale item no longer open, unknown ids, duplicate answer, blank layout code, relocation chain, `isDue`); `ShoppingItemRouting` and `ShoppingRouteSnapshot` counts (finish with only unavailable items, `progressFraction`); notice texts.
- `(Lokal: macOS/Xcode)`: `ProductsByIdsEndpointTests` (URL, ids sorted and joined, store parameters, `RawJSON`), `ShoppingListRefreshServiceTests` with a stub client (throttle, stale generation, 404, partial batch failure, replan only on change), resolver test with a layout (unavailable item is no stop and no unresolved item), UI check of the notice and section.
- `(Gerät: iPhone + Beacons)`: not required.

## Definition of Done

- A list item whose product was relocated shows "Verlegt – neuer Platz in der Karte" and the tour leads to the new shelf; after the backend sets the product available again, the next refresh restores the home shelf and removes the notice.
- A list item whose product is marked unavailable is not a stop, does not keep the tour open, and is listed under "Nicht verfügbar"; it becomes a stop again when the product is available again.
- Old stored lists load unchanged; a failing refresh changes nothing.
- `openspec validate add-shopper-list-refresh-by-ids --strict` green; Linux tests green; the `(Lokal)` tasks are left unticked for a human.

## Open Questions

1. (Mensch: Team-Entscheid) Refresh interval and triggers (5 minutes, list open, tour start, foreground)? Background refresh is not built.
2. (Mensch: Team-Entscheid) Should the shopper be able to put an unavailable item back into the tour ("trotzdem anfahren")? Not built; default is skip.
3. (Mensch: Team-Entscheid) Should the refresh also update `name` and `price` of the item from the answer? Not done here; a price change on a list is a customer-visible effect (EP-45 offers touch the same question).
4. What to show for a product that the backend no longer returns (deleted)? Items stay unchanged now; a hint "nicht mehr gefunden" is possible later.
5. EP-75 (list sync): which of the four new item fields travel to the server? They are derived data and could be left out.
