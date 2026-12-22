# ios-store-map-experience delta

## MODIFIED Requirements

### Requirement: Map tab switches between store overview and indoor map
The store overview SHALL be a store picker that covers the whole app; the „Karte“ tab SHALL show only the indoor map. `AppRouter.isStorePickerPresented` SHALL be the only state that decides whether the picker shows, and only `AppModel` SHALL change it. At launch the picker SHALL be the first screen WHEN no store is stored; WHEN a stored store is restored, the app SHALL show a loading state instead of the picker and SHALL present the picker only if the restore fails without an offline copy. The picker SHALL also show WHEN the shopper changes the store from a screen header, and WHEN the map tab appears or a tour starts without an active store. While a store is active, the picker SHALL offer to close without a choice. It SHALL list the stores without a map, offer a search from six stores on, and show loading, load failure with a retry, and the empty list. The app SHALL close the picker WHEN a chosen store finished loading, WHEN a pending „open last store layout“ request exists and a store is active, and WHEN beacon detection activated a store. In the shipped profile `pilot`, beacon detection only suggests a store and the layout becomes active after the shopper confirms (see `mobile-store-detection`).

#### Scenario: First launch
- **GIVEN** no store is stored
- **WHEN** the app starts
- **THEN** the store picker is the first screen and cannot be closed

#### Scenario: Stored store is restored
- **GIVEN** the shopper chose a store earlier
- **WHEN** the app starts
- **THEN** a loading state is shown until the floor plan is active, and the picker does not appear

#### Scenario: Offline with a cached store
- **GIVEN** a cached copy of the stored store and no connection
- **WHEN** the app starts
- **THEN** the app continues with the copy and the screen header shows its notice

#### Scenario: Change is cancelled
- **GIVEN** a store is active
- **WHEN** the shopper opens the picker and closes it
- **THEN** the active store stays as it was

### Requirement: Manual store selection loads the store layout
WHEN the customer taps a store in the picker, the iOS app SHALL load `GET /mobile/stores/{storeId}/layout/current` and mark that store as loading. A tap on the store that is already loading SHALL NOT start a second request; a tap on another store SHALL replace the running selection, and a late answer for the replaced store SHALL be ignored. WHEN the load succeeds, the app SHALL make the store active, clear the search, dismiss the keyboard and close the picker, SHALL remove a single product target of the previous store, and SHALL authorize upsell plan preloading with reason `manual_store_tap` (effective in profile `full` only). WHEN it fails, the picker SHALL stay open with the reason at that store and offer a retry.

#### Scenario: Store tap succeeds
- **GIVEN** the picker shows „EUROSPAR Leonding/Hart“
- **WHEN** the customer taps it and the layout loads
- **THEN** the picker closes and the map shows that store's layout with its name in the header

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
