# mobile-shopping-lists delta

## MODIFIED Requirements

### Requirement: Shopping item statuses are explicit
The mobile app SHALL track shopping item state as open, done, missing, or skipped so a shopping session can distinguish routable and completed items. In the tour sheet „Nicht gefunden“ SHALL set an item to missing and „Stopp überspringen“ SHALL set the items of the stop to skipped; tapping an item SHALL switch it between open and done, and any finished item back to open.

#### Scenario: Item is marked done
- **GIVEN** an open shopping item is visible in a shopping session
- **WHEN** the customer marks it done
- **THEN** the item is counted as completed and removed from remaining route stops

#### Scenario: Item cannot be found
- **GIVEN** the customer cannot find an item at the target shelf
- **WHEN** they mark it „Nicht gefunden“ or skip the stop
- **THEN** the item is treated as completed for session progress without claiming the product was purchased

### Requirement: Open items can be edited and reordered
The iOS app SHALL allow changing an item's status, setting its quantity to at least 1, setting or clearing its trimmed note, removing items, clearing all completed items of a list, and reordering open items; reordering SHALL rewrite `sortOrder` of open items in the new order. New items SHALL receive `sortOrder` one greater than the current maximum.

> **Status 2026-12-22 — NOT WIRED:** `ShoppingListManager.moveOpenItems` and `updateItemNote` exist, but no view calls them: the „Einkauf“ tab offers status, quantity, delete and „Erledigtes entfernen“ only (also true before this change). Tracked: KI-29.

#### Scenario: Customer moves an item to the top
- **GIVEN** open items A, B, C
- **WHEN** C is moved to the first position
- **THEN** the list order becomes C, A, B and route mode „Listenreihenfolge“ visits C's shelf first

#### Scenario: Completed items are cleared
- **GIVEN** a list with two done and one open item
- **WHEN** the customer chooses „Erledigtes entfernen“
- **THEN** only the open item remains

### Requirement: Shopping tour lifecycle is explicit
The iOS app SHALL start a tour only for a list with at least one open item („Einkauf starten“), SHALL offer „Einkauf fortsetzen“ WHILE the list is the active tour list, and SHALL end the tour through „Beenden“ on the map (with a confirmation), „Einkauf beenden“ in the list menu, or „Einkauf abschließen“ in the finished state. It SHALL stop the tour before deleting its list, and WHEN the tour stops SHALL clear the plan, the active stop, the snapshot, and the route target, persist the state, and clear any visible upsell prompt. WHILE a tour is active, the app SHALL rebuild the plan only on tour start, list change, route mode toggle, „Neu planen“, „Rückgängig“, and floor plan change, SHALL build the snapshot from the stored plan, and SHALL set the route target to the active stop or clear it WHEN no stop remains. Position changes SHALL NOT trigger a synchronization.

#### Scenario: Tour list becomes empty
- **GIVEN** a tour is active
- **WHEN** the last open item is marked done
- **THEN** the route target is cleared and the tour sheet shows „Geschafft“

#### Scenario: Tour list is deleted
- **GIVEN** the active tour list is deleted from the menu
- **WHEN** the deletion completes
- **THEN** the tour was stopped first and no route target remains

#### Scenario: Customer walks during a tour
- **GIVEN** a tour is active
- **WHEN** the projected position changes 100 times without any planning event
- **THEN** the plan is never rebuilt and the snapshot's stop order is unchanged

### Requirement: Stop completion marks all items of the current stop
WHEN the customer marks the active stop done („Alles gefunden“) or skipped („Stopp überspringen“), the iOS app SHALL set every item of the active stop to `done` or `skipped` respectively, SHALL make the next stop of the stored plan the active stop without re-optimizing the remaining order, and SHALL set the route target to it.

#### Scenario: Skip a stop
- **GIVEN** the active stop has items X and Y and the stored plan continues with stop C
- **WHEN** the customer chooses „Stopp überspringen“
- **THEN** X and Y have status `skipped`, count as completed for progress, and C becomes the active stop even if another stop is now closer

### Requirement: Shopping progress counts quantities
The snapshot of a tour SHALL leave out items that were already finished when the tour started, unless they are opened again, SHALL count total, remaining, unresolved, and completed products by summing item quantities, SHALL count total stops as the number of distinct resolved shelves over the remaining items, and SHALL compute progress as completed quantity divided by total quantity (1.0 WHEN no products and no stops remain).

#### Scenario: Progress with quantities
- **GIVEN** a tour in which one item of quantity 3 was marked done and one item of quantity 1 is open
- **WHEN** the snapshot is built
- **THEN** progress is 0.75

### Requirement: Arrival is suggested, never assumed
WHILE positioning is not „Ohne Ortung“ (that is „Mit Ortung“, or „Simulation“ in DEBUG builds) and the position is trusted, the app SHALL suggest completing the active stop with „Bist du bei <Bereich>?“ when the position stays within the configured radius of the stop for the configured dwell time. The app SHALL complete the stop only after the customer confirms, SHALL suppress the suggestion for 30 seconds after „Noch nicht“, and SHALL never suggest while the position is not trusted.

#### Scenario: Standing at the shelf
- **GIVEN** a trusted position within 3 m of the active stop for 6 seconds
- **WHEN** the dwell time of 5 seconds has passed
- **THEN** the suggestion appears and the stop stays open until the customer taps „Ja, erledigt“

### Requirement: Active stop is stable between explicit events
The iOS app SHALL store the active stop of a tour by stop identifier. The active stop SHALL change only WHEN it is completed or skipped, WHEN its items are removed from the list, WHEN the customer toggles route mode, requests „Neu planen“ or takes back the last stop with „Rückgängig“, WHEN the layout changes so that the stop no longer resolves, or WHEN the tour stops.

#### Scenario: Two stops are almost equally far
- **GIVEN** active stop A and stop B differ by 0.3 m in route distance from the customer
- **WHEN** position noise makes B slightly closer for several updates
- **THEN** A stays the active stop and the route to A is kept

#### Scenario: Explicit re-planning
- **GIVEN** a tour with active stop A
- **WHEN** the customer taps „Neu planen“ while standing next to stop B
- **THEN** the remaining stops are re-planned from the projected position and B may become the active stop

## ADDED Requirements

### Requirement: The last left stop can be taken back
WHEN a stop of a tour was completed, skipped or left because its last open item was marked, the tour sheet SHALL offer „Rückgängig“ for 5 seconds (with VoiceOver running until the next stop is left). „Rückgängig“ SHALL set the items of that stop to open again and SHALL make it the active stop while the other stops keep their order, also after the last stop of the tour. The offer SHALL NOT survive an app restart.

#### Scenario: Stop completed by mistake
- **GIVEN** the customer tapped „Alles gefunden“
- **WHEN** they tap „Rückgängig“ within 5 seconds
- **THEN** the items of that stop are open and it is the active stop again
