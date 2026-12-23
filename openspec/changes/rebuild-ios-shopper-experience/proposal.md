# Rebuild the iOS shopper experience

## Why

The app works, but the shopper has to assemble the flow: the store choice is hidden behind the „Karte“ tab, the start page repeats the tab bar, and list and planning live in two tabs. State has no clear owner: the active store is derived in five places, tab views synchronise the tour through `onChange`, the store list, the layout and the radio live together in `BeaconManager`, the position source (beacon, tap, QR code) is not represented, and the brand colour is written 21 times as a literal.

## What Changes

- One flow: choose a store, search products and fill the list, start the shopping tour, reach every stop, see the tour finished.
- Three tabs „Einkauf“, „Suchen“, „Karte“ (plus „Rezepte“ in profile `full`) replace „Start“, „Planung“, „Einkaufen“, „Karte“. The store choice is the first screen and stays reachable from every tab. **BREAKING** for UI tests that name the old tabs.
- `StoreContext` owns store list, active store and floor plan. `BeaconManager` keeps radio and positioning. `AppModel` creates all stores once, wires them once and holds the actions that touch more than one store.
- `ShopperPosition` carries its source. Beacon, own input, QR code and simulation are drawn and worded differently. A simulated walk along the route exists in DEBUG builds only.
- The map draws shelves as solid coloured blocks with their label, the route, numbered stops and the position marker; beacons and grid are shown for diagnosis only.
- One theme maps semantic roles to the generated design tokens.

## Impact

- Affected specs: `ios-client-architecture`, `ios-product-planning`, `ios-store-map-experience`, `mobile-shopping-lists`, `mobile-positioning-navigation`, `mobile-store-detection`, `ios-backend-integration`, `swift-client`, `ios-recipe-experience`. The `## Purpose` texts of `ios-client-architecture`, `ios-product-planning` and `ios-store-map-experience` still name the old tabs and the MapKit overview; update them when archiving (deltas cannot change a purpose).
- Affected code: `swift/indooro-EinkaeuferFinal/indooroApp`, `MCindooroAppTests`, `MCindooroAppUITests`. `IndooroKit` changes only where a list item keeps its store code, the list refresh by product ids compares it, and a position set by hand ends with a finished stop. Backend, admin and API contract stay unchanged.
- No claim about positioning accuracy: estimators and parameters are not touched.
