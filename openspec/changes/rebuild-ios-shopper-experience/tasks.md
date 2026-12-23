# Tasks

## 1. State ownership
- [x] 1.1 `StoreContext` owns store list, active store, layout and graph; `BeaconManager` consumes it
- [x] 1.2 `ShopperPosition` with source is the only published position
- [x] 1.3 `AppModel` creates and wires all stores and holds the cross-store actions
- [x] 1.4 Unit tests for store selection, stale layout responses, offline copy and tour actions
- [x] 1.5 `SimulatedWalk` in DEBUG builds

## 2. Visual foundation
- [x] 2.1 `Theme` with semantic roles; no colour literals in the rebuilt views
- [x] 2.2 Map drawing from values: shelves, labels, route, stops, position by source

## 3. Screens
- [x] 3.1 Store picker as first screen and from every tab
- [x] 3.2 „Einkauf“ and „Suchen“
- [x] 3.3 „Karte“ with product target, tour and finished state
- [x] 3.4 UI tests follow the new flow

## 4. Verification
- [x] 4.1 Unit and UI tests in the simulator (2026-12-23: 159 unit tests and 24 UI tests green; 15 of 20 accessibility audits red, 15 of 19 before the change)
- [x] 4.2 Independent complete shopping trip against the local backend (third round passed, see `swift/indooro-EinkaeuferFinal/docs/shopper-rebuild-2026-12/BERICHT.md`)
- [x] 4.3 Screens checked on iPhone SE, 17 Pro and 17 Pro Max
- [ ] 4.4 Test on a real iPhone with beacons in a store (Gerät)
