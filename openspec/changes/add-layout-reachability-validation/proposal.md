## Why

A store layout can be saved, activated and shown GREEN in readiness although shoppers cannot walk to some of its shelves. Evidence (audit `docs/engineering/audit/03-backend-and-digitalization.md` sections 1.5, 3, 6.1 hotspot 2):

- `StoreReadinessEvaluator` (`backend/indooro_server/src/main/java/at/htl/admin/readiness/`) only counts walkable cells (`blockedCells`). It never checks connectivity: a shelf walled in by other shelves, a wall that splits the store, or an entrance that opens into a shelf passes GREEN.
- The only real reachability function is `IndoorGraph.unreachableShelves` in Swift (`Packages/IndooroKit/Sources/IndooroNavigation/IndoorGraph.swift`), called only under `#if DEBUG` in `BeaconManager.rebuildNavigationPipeline` as a debug log line. In production the customer gets no route and no explanation.
- The editor warning `routing-access` (`admin-ui/src/editor/validation.ts`) is a four-point heuristic that explicitly makes no statement about routability.
- `accessAngle` is stored but unused, so a shelf whose designated access side is blocked is not detected.
- The blocking rule differs between Swift, Java (anchors block, rotated elements use the bounding box), Python and TypeScript. `define-spatial-store-model` (EP-02, AD-4) fixes the rule and publishes conformance vectors; this change builds the validation on top of it (AD-4, AD-11).

## What Changes

- Backend: new pure class `LayoutReachabilityAnalyzer` that takes the derived spatial model of `define-spatial-store-model` (blocked mask, walkable components, shelf access cells) and returns findings. Deterministic BFS/flood fill over the 1 m cell grid, bounded to 1 000 000 cells, O(cells) time and memory. A second pass on a 0.25 m sub-raster measures corridor width.
- New readiness codes: `SHELF_UNREACHABLE` (BLOCKING), `WALKABLE_DISCONNECTED` (BLOCKING when the region contains a target shelf, else WARNING), `ENTRANCE_NOT_CONNECTED` (BLOCKING), `AISLE_TOO_NARROW` (WARNING, < 1.0 m), `SHELF_ACCESS_BLOCKED` (WARNING), `CHECKOUT_NOT_CONNECTED` (WARNING, added at the program lead's request), `REACHABILITY_NOT_COMPUTED` (WARNING, same pattern as `COVERAGE_NOT_COMPUTED`).
- `ReadinessFinding` gets an optional `location` object (x, y in metres, bounds, element ids, component id); `ReadinessReport` gets a `reachability` summary. Existing fields and the 20 existing codes do not change.
- `POST /api/stores/{storeId}/layout/versions` and `POST .../versions/{layoutId}/activate` return the findings of the saved or activated version in a new optional response field `reachability`. They never block save or activation because of these findings.
- Shared vector file `spatial/vectors/reachability.json` (layout in, expected findings out) executed by Java and TypeScript tests.
- Admin UI: editor overlay (unreachable shelves, isolated regions, narrow aisles) computed client-side with the same rule; readiness page shows the new findings with coordinates; the editor reads `elementId` from the URL and selects the element (today the readiness link opens the editor without selecting, see comment in `ReadinessPage.tsx`).
- iOS: `unreachableShelves` is no longer DEBUG-only; the stop card shows "Kein Weg zu diesem Regal" instead of silence (Lokal: macOS/Xcode).

## Capabilities

### New Capabilities

- None. The rule set itself lives in `spatial-store-model` (EP-02).

### Modified Capabilities

- `store-layout-management`: reachability findings, response shape, limits, editor overlay, readiness page.
- `ios-store-map-experience`: explicit "no route" state for an unreachable shelf.

## Impact

- Backend: `admin/readiness/ReadinessDtos.java`, `StoreReadinessEvaluator.java`, new `LayoutReachabilityAnalyzer.java`, `admin/service/StoreLayoutAdminService.java`, `admin/dto/LayoutDtos.java`, new resource `readiness/reachability-rule.json`. No migration.
- Contract: `openspec/specs/shared-api/openapi.yaml` (`ReadinessFinding`, `ReadinessReport`, `StoreLayoutResponse`), generated types in `admin-ui/src/api/generated`.
- Admin UI: `src/editor/` (new `reachability.ts`, `ReachabilityPanel.tsx`, `LayoutEditor.tsx`), `src/ReadinessPage.tsx`, `src/readiness.ts`, `src/api/readiness.ts`.
- iOS: `IndoorGraph.swift`, `BeaconManager.swift`, stop card view (located by grep in task 6.1).
- Depends on: `define-spatial-store-model` (EP-02) merged, including its Java and TypeScript derivation and `spatial/vectors/*.json`. Release gate and stage computation are `add-staged-store-readiness` (EP-16, builds on this change). Fixture and iOS Linux testing are independent of `port-navigation-core-to-linux` (EP-01); the Swift tests run on macOS.
- Cloud class: 1 for backend and admin-ui, 2 for the iOS part.
- Relation to existing changes: extends the readiness requirements added by archived `add-store-pilot-readiness-check` and `add-beacon-consistency-readiness` (permanent spec `store-layout-management`); adds no gate of its own, release gating is `add-store-release-gate` plus EP-16. Shared files with other backlog changes: `StoreReadinessEvaluator.java`, `ReadinessDtos.java`, `ReadinessPage.tsx`, `openapi.yaml` (EP-14, EP-16), `LayoutEditor.tsx` (EP-13, EP-14). Rebase on whichever merges first.
- Out of scope: storing derived data, 0.5 m cells, walking-distance or dwell-time checks, beacon coverage geometry, the routing algorithm of the app.
