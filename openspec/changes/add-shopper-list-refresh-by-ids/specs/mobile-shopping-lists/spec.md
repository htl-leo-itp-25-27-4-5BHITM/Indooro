## ADDED Requirements

### Requirement: Open list items are refreshed from the backend by product id
The iOS app SHALL refresh the open items of a shopping list that have a `productID` through `GET /products/by-ids`, at most 100 distinct ids per request in ascending order, for the selected store only. For every answered product it SHALL overwrite the item's `layoutCode` with the answered `layoutCode`, keep the answered availability (`AVAILABLE`, `UNAVAILABLE`, `RELOCATED`; absent or unknown means available) and reason, and set `availabilityCheckedAt`. It SHALL NOT change items that are not open at the time the answer is applied, items without `productID`, items whose product is absent from the answer, the item status, name, price or quantity. A refresh SHALL run when the list screen appears, when a tour starts and when the app becomes active during a tour, and SHALL NOT run for an item group checked less than 300 seconds ago.

#### Scenario: Product was moved
- **GIVEN** an open item with `layoutCode` `310/1/1/1` and the answer for its product has `layoutCode` `450/2/1/1` and `availability` `RELOCATED`
- **WHEN** the answer is applied
- **THEN** the item has `layoutCode` `450/2/1/1`, `availability` relocated, `previousLayoutCode` `310/1/1/1`, and its status and name are unchanged

#### Scenario: Product is back in place
- **GIVEN** a relocated item and the answer has no availability and `layoutCode` `310/1/1/1`
- **WHEN** the answer is applied
- **THEN** the item has `layoutCode` `310/1/1/1` and no availability, no reason and no `previousLayoutCode`

#### Scenario: Item completed while the request was in flight
- **GIVEN** the request included an open item that the shopper marked done before the answer arrives
- **WHEN** the answer is applied
- **THEN** that item is not changed

#### Scenario: Product absent from the answer
- **GIVEN** an open item whose product id is not in the answer
- **WHEN** the answer is applied
- **THEN** the item is unchanged and its id is reported as unknown, not marked unavailable

#### Scenario: More than 100 products
- **GIVEN** an open list with 230 distinct product ids
- **WHEN** the refresh runs
- **THEN** three requests with 100, 100 and 30 ids are sent in sequence

#### Scenario: Refresh fails
- **GIVEN** the device is offline or the backend answers 404 or 5xx
- **WHEN** the refresh runs
- **THEN** no item is changed, no error is shown to the customer and `availabilityCheckedAt` is not set

#### Scenario: Throttled
- **GIVEN** all open items were checked 120 seconds ago
- **WHEN** the list screen appears
- **THEN** no request is sent

### Requirement: Unavailable items are not route stops
The iOS app SHALL NOT create a route stop, an unresolved entry or a remaining-product count for an open item whose `availability` is `UNAVAILABLE`. It SHALL list such items separately in the route snapshot (`unavailableItems`), SHALL exclude their quantity from `totalProductCount` so that progress can reach 100 percent, SHALL NOT change their status, and SHALL treat them as routable again as soon as a refresh no longer reports `UNAVAILABLE`. A `RELOCATED` item SHALL be resolved to a stop with its current `layoutCode`.

#### Scenario: One of three items is unavailable
- **GIVEN** three open items on three shelves and one of them has `availability` unavailable
- **WHEN** the route snapshot is built
- **THEN** it has two stops, the unavailable item is in `unavailableItems`, `unresolvedItems` is empty and `status` of the item is still open

#### Scenario: Only unavailable items remain
- **GIVEN** all routable items are done and one open item is unavailable
- **WHEN** the route snapshot is built
- **THEN** there is no current stop, `remainingProductCount` is 0 and `progressFraction` is 1

#### Scenario: Shelf holds only an unavailable item
- **GIVEN** a list with two shelves where the items of shelf B are all open and unavailable
- **WHEN** the route snapshot is built and the item of shelf A is done
- **THEN** `totalStopCount` is 1, `remainingStopCount` is 0 and `currentStopNumber` is nil

#### Scenario: Product returns
- **GIVEN** an unavailable open item and a refresh answer without availability
- **WHEN** the route snapshot is built again
- **THEN** the item is grouped into a stop at its shelf

#### Scenario: Relocated item
- **GIVEN** a relocated item whose `layoutCode` matches a shelf
- **WHEN** the route snapshot is built
- **THEN** the item is part of the stop at that shelf and is ordered by the tour planner like any other item

### Requirement: Availability notices are shown in customer language
The iOS app SHALL show, on the list row and on the stop card of an item, the German text "Verlegt – neuer Platz in der Karte" for relocated items, "Derzeit nicht verfügbar" for unavailable items with reason out of stock or without reason, and "Nicht mehr im Sortiment" for reason discontinued, SHALL list unavailable items in a separate section "Nicht verfügbar", SHALL give each notice a VoiceOver label that starts with the item name, and SHALL NOT show a layout code in these texts.

#### Scenario: Out of stock
- **GIVEN** an item with `availability` unavailable and reason out of stock
- **WHEN** the list is shown
- **THEN** the row shows "Derzeit nicht verfügbar" and the item is in the section "Nicht verfügbar"

#### Scenario: Discontinued
- **GIVEN** an item with reason discontinued
- **WHEN** the list is shown
- **THEN** the row shows "Nicht mehr im Sortiment"

#### Scenario: Relocated
- **GIVEN** a relocated item
- **WHEN** the stop card is shown
- **THEN** it shows "Verlegt – neuer Platz in der Karte" and no layout code

### Requirement: Availability fields are optional in stored lists
The iOS app SHALL decode list items without `availability`, `availabilityReason`, `previousLayoutCode` and `availabilityCheckedAt` as available items without notice, SHALL write these keys only when they have a value, SHALL keep `schemaVersion` 2 of the list file, and SHALL NOT include them in the `.indoorolist` transfer package.

#### Scenario: Item from an older app version
- **GIVEN** a stored item without any of the four keys
- **WHEN** lists are loaded
- **THEN** the item decodes as available with no notice and the list is persisted unchanged until a refresh changes it

#### Scenario: Item without news is encoded as before
- **GIVEN** an available item that was never refreshed
- **WHEN** it is encoded
- **THEN** its JSON has exactly the keys it had before this change
