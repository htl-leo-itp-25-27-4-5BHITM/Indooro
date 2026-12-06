## ADDED Requirements

### Requirement: Offers are decoded tolerantly and unusable ones are dropped
The iOS app SHALL decode the response of `GET /mobile/stores/{storeId}/offers` ignoring unknown keys, SHALL drop an offer whose `validTo` is not a real calendar date in the form `YYYY-MM-DD`, whose `offerPrice` is not a finite number above zero, or whose `label` or `productName` is blank, SHALL keep `regularPrice` and `placement` optional, SHALL read at most 200 offers, and SHALL treat all text from the server as plain text.

#### Scenario: Valid offer with place
- **GIVEN** an offer with label "Wochenaktion", product "Butter 250 g", `regularPrice` 2.49, `offerPrice` 1.79, `validTo` `2026-12-12`, a placement and `routeStop` true
- **WHEN** the response is decoded
- **THEN** the offer is returned with all fields

#### Scenario: Impossible date
- **GIVEN** an offer with `validTo` `2026-02-30`
- **WHEN** the response is decoded
- **THEN** that offer is dropped, the others are kept and the dropped count is 1

#### Scenario: Unknown keys and missing optional fields
- **GIVEN** an offer without `regularPrice` and without `placement` and with an unknown key `badge`
- **WHEN** the response is decoded
- **THEN** the offer is returned with no regular price and no placement

#### Scenario: Markup in text
- **GIVEN** a label `<b>Aktion</b> **neu**`
- **WHEN** the card text is built
- **THEN** the text is shown unchanged as plain characters

### Requirement: An offer can become a stop only when it is safe and the shopper asks
The app SHALL offer the action "Als Stopp hinzufügen" only when the offer has `routeStop` true and a placement, the loaded layout contains an element whose id equals the placement's `shelfElementId` and which matches the placement layout code, the list has no open item with the same `offerID`, and the list has fewer than 5 open offer items. Otherwise the offer SHALL be shown as information with the reason. The app SHALL NOT add an offer item without the shopper's action.

#### Scenario: Offered
- **GIVEN** an offer with a resolvable placement, `routeStop` true and an empty list
- **WHEN** the decision is made
- **THEN** the result is offered

#### Scenario: Information only
- **GIVEN** an offer with `routeStop` false
- **WHEN** the decision is made
- **THEN** the result is not offered with the reason "no route stop" and the card has no add button

#### Scenario: Place not in the loaded layout
- **GIVEN** an offer whose `shelfElementId` is not an element of the loaded layout
- **WHEN** the decision is made
- **THEN** the result is not offered with the reason "place not in layout"

#### Scenario: Already on the list
- **GIVEN** an open item with the same `offerID`
- **WHEN** the decision is made
- **THEN** the result is already added; with the item marked done the result is offered again

#### Scenario: Limit
- **GIVEN** a list with 5 open offer items
- **WHEN** the decision is made for another offer
- **THEN** the result is limit reached

### Requirement: The offer item is an ordinary list item at the offer place
Adding an offer SHALL create one list item with no product id, the product name as name, the offer price as price, the placement layout code as layout code, quantity 1, status open and the fields `offerID`, `offerLabel` and `offerValidTo`, SHALL NOT change any existing item, and SHALL leave stop creation, ordering, completion and progress counting to the existing tour logic. The new item fields SHALL be optional in the stored list so that lists and transfer files of older app versions stay readable.

#### Scenario: Item is created
- **GIVEN** an offer "Wochenaktion" for "Butter 250 g" at offer price 1.79 with placement layout code `330/2/1/1`
- **WHEN** the shopper adds it
- **THEN** the list has a new open item named "Butter 250 g" with price 1.79, layout code `330/2/1/1`, quantity 1, no product id and the three offer fields

#### Scenario: Regular item of the same product is untouched
- **GIVEN** a list with an open item for the same product at its regular place
- **WHEN** the offer is added
- **THEN** the regular item is unchanged and the list has two items

#### Scenario: The item becomes a stop
- **GIVEN** a layout in which the layout code `330/2/1/1` resolves to a shelf
- **WHEN** the route snapshot is built
- **THEN** the offer item is part of the stop of that shelf and is ordered by the tour planner like any other item

#### Scenario: Old stored list
- **GIVEN** a stored item without the offer keys
- **WHEN** it is decoded and encoded again
- **THEN** it has no offer fields and the encoded item has no offer keys

#### Scenario: List refresh does not touch it
- **GIVEN** an open offer item and the refresh of items by product id
- **WHEN** the ids to ask for are selected
- **THEN** the offer item is not among them

### Requirement: Offers are fetched sparingly and never shown stale
The app SHALL fetch offers only for an active store with its own layout, after a store layout from the server was applied, when a tour starts and when the app becomes active, at most once per 10 minutes per store, with one request in flight, SHALL accept a result only when the store and the request generation are still current, SHALL keep offers in memory only, SHALL show them only when the response date equals the current calendar day in `Europe/Vienna` and the response is at most 6 hours old, and SHALL show no error when a fetch fails.

#### Scenario: Throttle
- **GIVEN** offers were fetched 3 minutes ago for the active store
- **WHEN** the app becomes active
- **THEN** no request is sent

#### Scenario: Store changed during the request
- **GIVEN** a request for store A is in flight
- **WHEN** the shopper switches to store B and the answer for A arrives
- **THEN** the answer is discarded and no offers of A are shown

#### Scenario: Next day
- **GIVEN** offers fetched on 6 December and the time is 7 December 00:10 in Vienna
- **WHEN** the section is built
- **THEN** no offers are shown until a new fetch succeeds

#### Scenario: Server error
- **GIVEN** the previous offers are usable and the next fetch answers 503
- **WHEN** the section is built
- **THEN** the previous offers are still shown and no error text appears

#### Scenario: Offline start
- **GIVEN** the app starts without network
- **WHEN** the list view opens
- **THEN** the section "Aktionen in diesem Markt" is not shown

### Requirement: Offers and offer items are labelled honestly
The app SHALL show each offer with its label, product name, the offer price, the regular price struck through when known, the end date ("bis 12.12.2026") and, when it can be a stop, the name of the shelf, SHALL show on an offer item the line "Aktion: <label>" and, when `offerValidTo` is before the current day in `Europe/Vienna`, the text "Aktion beendet" without changing the item's price or place, and SHALL expose each card as one accessibility element whose label contains the label, product, offer price and end date.

#### Scenario: Ended offer item
- **GIVEN** an open offer item with `offerValidTo` `2026-12-05` on 6 December 2026
- **WHEN** the list row is shown
- **THEN** it shows "Aktion beendet", the price and place are unchanged and the item can be completed or deleted as before

#### Scenario: Last valid day
- **GIVEN** an offer item with `offerValidTo` `2026-12-06` on 6 December 2026 at 23:30 in Vienna
- **WHEN** the row is shown
- **THEN** it does not show "Aktion beendet"

#### Scenario: Card label for VoiceOver
- **GIVEN** the offer "Wochenaktion" for "Butter 250 g" at 1.79 until 12 December 2026
- **WHEN** the accessibility label is built
- **THEN** it reads "Wochenaktion, Butter 250 g, Aktionspreis 1,79 Euro, gültig bis 12.12.2026"
