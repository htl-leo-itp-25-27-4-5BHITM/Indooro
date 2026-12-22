# ios-store-map-experience delta

## MODIFIED Requirements

### Requirement: Map tab switches between store overview and indoor map
The „Karte“ tab SHALL show either the outdoor store overview or the indoor layout view. `AppRouter.isStorePickerPresented` SHALL be the only state that decides this and SHALL survive tab changes; it is true at launch. WHEN the tab appears, the app SHALL load the store list if none is loaded. The app SHALL show the indoor view WHEN a selected store finished loading, WHEN a pending „open last store layout“ request exists and a store is active, WHEN beacon detection activated the store, and WHEN the tab appears WHILE a shopping tour runs in the active store or WHILE a store is active but no store list could be loaded. In the shipped profile `pilot`, beacon detection only suggests a store and the layout becomes active after the shopper confirms (see `mobile-store-detection`).

#### Scenario: Store detected by beacon before opening the tab
- **GIVEN** the active store was activated by beacon detection
- **WHEN** the customer opens the map tab
- **THEN** the indoor layout view is shown

#### Scenario: Shopper opened a store earlier
- **GIVEN** the shopper opened the map of a store and left the map tab
- **WHEN** the shopper opens the map tab again
- **THEN** the indoor view of the active store is shown, not the store overview

#### Scenario: No store activated
- **GIVEN** no store is active
- **WHEN** the customer opens the map tab
- **THEN** the store overview is shown

#### Scenario: Tour starts with a manually selected store
- **GIVEN** the customer selected a store manually earlier
- **WHEN** a shopping tour starts
- **THEN** the map tab opens directly in the indoor view of that store

### Requirement: Manual store selection loads the store layout
WHEN the customer taps a store pin or store card, the iOS app SHALL load `GET /mobile/stores/{storeId}/layout/current` and mark that store as loading. A tap on the store that is already loading SHALL NOT start a second request; a tap on another store SHALL replace the running selection, and a late answer for the replaced store SHALL be ignored. WHEN the load succeeds, the app SHALL make the store active, clear the search, dismiss the keyboard and animate to the indoor view, SHALL remove a single product target of the previous store, and SHALL authorize upsell plan preloading with reason `manual_store_tap` (effective in profile `full` only). WHEN it fails, the store overview SHALL stay open with the reason.

#### Scenario: Store tap succeeds
- **GIVEN** the overview shows „EUROSPAR Leonding/Hart“
- **WHEN** the customer taps its pin and the layout loads
- **THEN** the indoor view shows that store's layout and the header shows the store name

#### Scenario: Tap on another store during loading
- **GIVEN** store A is loading
- **WHEN** the customer taps store B and the answer for store A arrives last
- **THEN** store B is active with the floor plan of store B

## ADDED Requirements

### Requirement: Store change during a tour plans the open items again
WHEN another store becomes active during a shopping tour, the tour SHALL stay active: the app SHALL look up the open items on the new floor plan and plan their stops from the entrance, SHALL list items without a shelf there as not assigned, SHALL keep the status of completed items, and SHALL forget the position of the previous store.

#### Scenario: Store with fewer shelves
- **GIVEN** a tour with three open stops in store A and one of the three shelf codes exists in store B
- **WHEN** store B becomes active
- **THEN** the tour has one stop, two items are listed without a shelf, and the route starts at the entrance of store B
