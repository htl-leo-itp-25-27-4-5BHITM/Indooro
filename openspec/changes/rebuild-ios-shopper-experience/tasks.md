# Tasks

## 1. State ownership
- [ ] 1.1 `StoreContext` owns store list, active store, layout and graph; `BeaconManager` consumes it
- [ ] 1.2 `ShopperPosition` with source is the only published position
- [ ] 1.3 `AppModel` creates and wires all stores and holds the cross-store actions
- [ ] 1.4 Unit tests for store selection, stale layout responses, offline copy and tour actions
- [ ] 1.5 `SimulatedWalk` in DEBUG builds

## 2. Visual foundation
- [x] 2.1 `Theme` with semantic roles; no colour literals in the rebuilt views
- [x] 2.2 Map drawing from values: shelves, labels, route, stops, position by source

## 3. Screens
- [ ] 3.1 Store picker as first screen and from every tab
- [ ] 3.2 „Einkauf“ and „Suchen“
- [ ] 3.3 „Karte“ with product target, tour and finished state
- [ ] 3.4 UI tests follow the new flow

## 4. Verification
- [ ] 4.1 Unit and UI tests in the simulator
- [ ] 4.2 Independent complete shopping trip against the local backend
- [ ] 4.3 Screens checked on iPhone SE, 17 Pro and 17 Pro Max
- [ ] 4.4 Test on a real iPhone with beacons in a store (Gerät)
