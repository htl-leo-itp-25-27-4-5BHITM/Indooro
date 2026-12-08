## Why
The iOS store map starts at twice the size at which the store fits. A real store (32 m x 25 m) is cut off at the right edge, so the shopper does not see the whole market. Every shelf tile draws its own title, so neighbouring shelves of one zone print the same text over each other.

## What Changes
- The map starts with the whole store visible between the top bar and the tab bar.
- A double tap zooms in on a point; a second double tap and a button return to the whole store.
- One label per zone (connected shelves with the same title) replaces the per-shelf titles. Labels keep a readable size at every zoom and never overlap.

## Impact
- Affected specs: ios-store-map-experience
- Affected code: `indooroApp/Views/Main/MapView.swift`, `StoreMapPage.swift`, `Views/Components/ShelfView.swift`, new `MapZoneLabels.swift`
