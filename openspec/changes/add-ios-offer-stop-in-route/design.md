## Context

Server side as specified by EP-45 (`openspec/changes/add-offers-and-promotion-placements`, design decisions 5 to 9, requirement "Customer apps read the offers valid today", not yet implemented): `GET /api/mobile/stores/{storeId}/offers`, public, 404 for unknown, inactive or unreleased stores, 503 with a German message when the catalogue lookup fails; response `{ "storeId": uuid, "date": "YYYY-MM-DD", "offers": [ { "id", "productId", "productKey", "productName", "regularPrice", "offerPrice", "label", "validTo", "placement": { "layoutCode", "shelfElementId" } | null, "routeStop": boolean } ] }`; only offers valid on `date` (store zone `Europe/Vienna`), at most 200, sorted by `validTo` then `productName`, `Cache-Control: no-cache`; `routeStop` is true only when the retailer flagged the offer and a place resolved against the active layout; the server names a shelf element but not the access point ("The mobile client resolves the exact access point itself (AD-4 derivation)").

Client side (verified): see proposal "Why". Tour logic is list driven (resolver, `TourPlanner`, `markItems`, `ShoppingSyncEvent.listChanged`). `ShoppingListItem` is `Codable` with `decodeIfPresent` for optional keys; `productID` and `addedAt` are `let`.

## Goals / Non-Goals

Goals: the shopper sees what is on offer in the current store and can choose to add a stop at the offer place; nothing is added without the shopper's action; the existing tour logic is reused unchanged; honest about validity and place.

Non-goals: see proposal "NOT in this change".

## Decisions

### D1. An accepted offer is an ordinary list item

Alternatives: (a) a new stop kind in `ShoppingStop` and the snapshot (offer stops that carry no items): touches every consumer of `orderedStops` and `currentStop` (`StoreMapPage` lines around 81, 369, 883 to 960, `ShoppingFeatureViews` around 57 and 1394, `ShoppingListManager` around 1087 to 1245), completion, progress and VoiceOver; rejected as too wide and as a second concept for one outcome. (b) Change the item of the same product to the offer place: collides with the EP-79 refresh (it would revert `layoutCode`) and loses the regular place. (c) Add a separate item at the offer place: chosen. The planner, completion, counts and texts need no change, and the shopper can delete the item like any item.

Item shape (`ShoppingListItem.init(offer: StoreOffer, now: Date)`): `id = UUID()`, `productID = nil`, `name = productName`, `price = offerPrice`, `layoutCode = placement.layoutCode`, `quantity = 1`, `status = .open`, `offerID = offer.id`, `offerLabel = offer.label`, `offerValidTo = offer.validTo` (string `YYYY-MM-DD`), other optional fields nil, `addedFromUpsell = false`. `productID == nil` makes the EP-79 refresh and the upsell plan treat it like a free item: nothing overwrites its place or price. The duplicate rule of the add flow (an open product with the same layout code is not added twice) does not apply because there is no product id; the one-item-per-offer rule below applies instead.

### D2. Which offers can be a stop

`OfferStopRules.canBeStop(offer, shelves: [LayoutElement], list: ShoppingList) -> StopDecision`:
1. `offer.routeStop == true` and `offer.placement != nil`; else `.notOffered(.noRouteStop)` (shown as information only).
2. The loaded layout contains an element `e` with `String(e.id) == placement.shelfElementId` and `e.matchesProductLayoutCode(placement.layoutCode)`; else `.notOffered(.placeNotInLayout)` (the app has an older or different layout than the server; the stop would be unresolved).
3. The list has no item with `offerID == offer.id` that is open (open means `status == .open`; a done or skipped item allows adding again, the shopper may want it next week); else `.alreadyAdded`.
4. The list has fewer than `maxOpenOfferItems` (5, provisional) open offer items; else `.limitReached`.
`shelfElementId` is treated as an opaque string; task 0.2 checks its JSON type in the merged EP-45 code (string or number) and the comparison is adjusted there. The type of `id` of an offer is opaque, too.

### D3. Validity on the client

The server filters by its own date. The client keeps the response in memory with `date` and `fetchedAt`. `OfferCachePolicy.isUsable(responseDate, fetchedAt, now, timeZone)`: usable when `responseDate` equals the calendar day of `now` in `Europe/Vienna` and `now - fetchedAt <= 6 h`; otherwise the offers are hidden until the next successful fetch. An offer item that already exists stays on the list after the offer ended (the shopper chose it). `OfferValidity.hasEnded(validTo: String, on: Date, timeZone:)` (string day compare in the store zone, no `Date` parsing of an offset-less string) decides whether a list item shows the note "Aktion beendet". The app never changes price or place of an existing offer item; it only shows the note.

### D4. Fetching

`OffersService.load(store:)` → `GET /mobile/stores/{id}/offers` through `APIClient` (`RawJSON`, tolerant decode in the model, timeout 10 s, `RetryPolicy.idempotentRead`). `OffersCoordinator` (`@MainActor`, `ObservableObject`) publishes `offers: [StoreOffer]`, `isStale`, `lastUpdated`. Triggers: after `BeaconManager` applied a store layout from the server, when a tour starts, when the app becomes active (scene phase) with an active store; minimum interval per store 10 minutes (pure `OffersSchedule`, injected time); one request in flight; a result is accepted only when the generation of the request equals the current one and the store is still the active store (requirement "Stale responses never overwrite newer state" of `ios-backend-integration`). Errors (offline, 404, 503, decoding) keep the previous usable copy and show nothing. No persistence to disk: offers are time critical and small; offline start shows no offers. No fetch for the default (no-store) layout.

### D5. Decoding

`StoreOffer` fields as in the EP-45 response; `regularPrice` optional; prices `Double` (decoded from number; a decimal string is accepted too); `validTo` must match `^\d{4}-\d{2}-\d{2}$` and be a real calendar date, else the offer is dropped. An offer with blank `label`, non-positive or non-finite `offerPrice`, or blank `productName` is dropped. `StoreOffersResponse.droppedCount` is logged by count only (no names). Unknown keys ignored. At most 200 offers are read, the view shows the first 5 of the offers that can be a stop or give information (sorted as the server sends them). Text from the server is plain text; SwiftUI `Text` with a `String` does not interpret markup, and the card does not use `AttributedString(markdown:)` or `LocalizedStringKey` for server text.

### D6. UI

Where: the list detail view and the tour preview (`ShoppingFeatureViews.swift`), as a section "Aktionen in diesem Markt" above the open items, hidden when there are no usable offers. Card (`OfferCardView`): title `label`, second line product name, regular price struck through when present, offer price, "bis 12.12.2026" (from `validTo`), place text from the shelf title when the stop is possible ("Aktionsplatz: <shelf title>"), button "Als Stopp hinzufügen" (only when `canBeStop == .offered`), caption for the other decisions: "Nur zur Information" (`noRouteStop`), "Platz in der Karte nicht gefunden" (`placeNotInLayout`), "Schon in der Liste" (`alreadyAdded`), "Höchstens 5 Aktions-Stopps pro Liste" (`limitReached`). After adding, the normal list change flow replans (also during an active tour, `ShoppingSyncEvent.listChanged`); the stop card of that item shows the item name and the line "Aktion: <label>". Offer items in the list show the same line, and "Aktion beendet" (secondary style, not colour only) when `hasEnded`. Accessibility: the card is one element with the label "<label>, <product>, Aktionspreis <price> Euro, gültig bis <date>" plus the state caption; the button has its own label "<product> als Stopp zur Liste hinzufügen"; Dynamic Type wraps, no truncation of the price; existing tokens, no new colour. German texts in one place (`OfferTexts`). Price format: `Double` with the existing price formatter of the list views.

### D7. Interplay with other changes

- EP-79: offer items have no `productID`, so `ShoppingListRefresh` (open items with a product id) never selects them, and `isRoutable` stays true (no availability fields). A test in this change pins that.
- EP-75 (sync client): `ShoppingListItem` wire fields of EP-43 are `name`, `price`, `layoutCode`, `quantity`, `note`, `sortOrder`, `status` and ids; the offer fields are local only and not sent. After a sync round trip on another device the item is an ordinary item at the same place. Stated, not tested here.
- EP-74 (offline package): not used; offline there are no offers.
- Upsell: no change; the plan payload is built from list state and sees offer items as items without product id.

## Risks / Trade-offs

- A retailer-flagged stop can mean a detour; the card does not show the detour length (the planner decides the order, the shopper sees the stop). Open Question 2.
- A shopper can end with the same product twice (regular and offer): intended, the shopper chooses; no automatic merge.
- The price on the list is the offer price at adding time; after the offer ended the checkout price differs. The note "Aktion beendet" is the only signal. Legal price indication wording is a team task.
- Client and server layout can differ for a moment; rule 2 of D2 turns it into information instead of an unresolved stop.
- `shelfElementId` comparison depends on the merged EP-45 type; task 0.2.

## Migration

Additive: three optional item keys (`decodeIfPresent`), schema of `lists.json` stays 2, `.indoorolist` unchanged. Older app versions reading a newer `lists.json` ignore unknown keys (as already relied on by earlier additive fields). Rollback: remove the section and the coordinator; offer items remain ordinary items.

## Open Questions for the team (not decided here)

1. Maximum of 5 open offer stops per list: acceptable?
2. Show the extra walking distance of an offer stop (needs a planner call per card)?
3. Should an ended offer item be removed automatically after the tour?
4. Is "Aktion" the right customer word, or "Angebot"?
5. Should offers be shown also when the shopper has no list yet (a start screen section)?
