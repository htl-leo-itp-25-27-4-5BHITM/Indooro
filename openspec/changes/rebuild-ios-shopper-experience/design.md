# Design

## Context

Navigation, routing, persistence and networking in `IndooroKit` are well tested and stay as they are. The weak part is the app target: state ownership and presentation. A new app would throw away the tested part, so this is a controlled rebuild of the presentation layer on the existing core.

## Decision 1: one owner per fact

| Fact | Only owner | Readers |
|---|---|---|
| Store list, active store, load state, floor plan, layout revision, navigation graph | `StoreContext` | everything else |
| Position with source and trust, tracking mode | `BeaconManager` (`position: ShopperPosition?`) | `NavigationSession`, map |
| Plan, active stop, route, progress | `NavigationSession` | tour, map |
| Lists and item status | `ShoppingListManager` | list, search, tour |
| Which list is on tour, route mode | `ShoppingSessionManager` | tour, list |
| Selected tab, presented product, store picker | `AppRouter` | root |
| Colours, type, shapes | `Theme` on top of `IndooroTokens` | views |

A view never derives one of these facts again and never copies it into `@State`.

## Decision 2: `AppModel` wires, views only call

`AppModel` (`@Observable`, `@MainActor`) creates each store once and holds the subscriptions that were `onAppear`/`onChange` blocks in `ContentView` and `StoreMapPage`. It offers intents: `selectStore`, `show(product:)`, `add(product:)`, `startTour(listID:)`, `completeCurrentStop`, `skipCurrentStop`, `toggleItem`, `stopTour`. A tab change never decides whether the tour is in sync. `AppModel` holds no state that another store owns.

## Decision 3: simulation is a position source, not a mode of the estimator

`SimulatedWalk` (DEBUG only) moves a point along the remaining route and hands it to `BeaconManager` as `.simulated`. It does not touch estimator, beacon buffers or recordings. Recording and the simulated walk exclude each other. The map shows the simulation in its own colour and shape with the text „Simulierter Standort“. Release builds contain no way to start it.

## Decision 4: map views take values

The floor drawing takes `StoreFloor`, stops, route and `ShopperPosition?`. It does not know any manager, so it can be previewed and tested.

## Rejected

- Rewrite from scratch: discards tested persistence, routing and accessibility work.
- `@Observable` for all stores: `NavigationSession` and `BeaconManager` use Combine publishers; the migration has no effect for the shopper.
- Wiring of offers, offline packages and list refresh: separate changes exist (KI-07).
