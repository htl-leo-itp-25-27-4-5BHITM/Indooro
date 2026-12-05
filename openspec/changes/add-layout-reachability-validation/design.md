## Context

The iOS app already computes entrance-to-shelf reachability and logs unreachable shelves in DEBUG via `IndoorGraph.entrancePoint` and `graph.unreachableShelves` in `swift/indooro-EinkaeuferFinal/indooroApp/Managers/BeaconManager.swift`. The new rule must agree with the iOS entrance-to-shelf result on the shared spatial vectors.

Verified state (worktree `docs/engineering-program`):

- `StoreReadinessEvaluator.evaluate` produces 20 codes (audit section 3). Walkable cells come from the private `blockedCells(elements, width, height)`: all types except `beacon` and `entrance` block `floor(x)` to `floor(x)+ceil(width)`; rotated elements use the bounding box; anchors block (they should not, Swift does not block them). `isShelf` = not `beacon`, not `entrance`, category with a non-empty base. `ReadinessFinding` is a record with seven positional fields and is constructed in tests with all seven; the same file already uses secondary constructors to extend records compatibly (`ReadinessCounts`).
- `StoreReadinessService.evaluate` loads the ACTIVE layout and the store's own products (`StoreProductSource`, page size 500, at most 20 pages). Target shelf = a shelf matched by at least one product (`hit[]` in the evaluator).
- `StoreLayoutAdminService.saveLayoutVersion` and `activateLayoutVersion` return `LayoutDtos.StoreLayoutResponse(layoutId, storeId, versionNo, status, createdAt, activatedAt, layout)`. Activation validators (`validateMobileElementIds`, `validatePublishedShelfRouting`, `validateAnchors`, `validateAssignedBeacons`) throw 400; drafts only run `validate()`.
- Swift `IndoorGraph.unreachableShelves(in:from:)` routes from the entrance to the centre of every non-beacon, non-entrance, non-anchor element (also walls and counters) and is used only in `BeaconManager.rebuildNavigationPipeline` under `#if DEBUG`.
- Editor: `validation.ts` heuristic `routing-access`; `coverage.ts` + `coverage.worker.ts` + `useCoverageOverlay.ts` + `CoveragePanel.tsx` are the pattern for a computed overlay. `ReadinessPage.tsx` builds `/admin/next/editor/?storeId=…&elementId=…` but the editor ignores `elementId`.
- `define-spatial-store-model` (EP-02) is the owner of the blocking rule, rasterisation, components, access cells and aisle segments. It is not merged yet; this design states the interface it needs and task 0.3 reconciles the names.

## Goals / Non-Goals

**Goals:**
- Tell the operator, before a customer finds out, which shelves nobody can walk to, why, and where.
- One specified algorithm, identical in Java (authoritative, readiness) and TypeScript (editor overlay), proven by shared vectors.
- Bounded, deterministic cost; honest "not computed" state.
- Additive API; save and activation stay possible (AD-11 puts the gate into stages and release, EP-16).

**Non-Goals:**
- Defining the blocking rule or the access-cell rule (EP-02).
- Release gating or stages (EP-16).
- Beacon coverage geometry, path length limits, accessibility (wheelchair) analysis.
- Changing how the app routes.

## Decisions

### 1. Interface required from the spatial model (EP-02)

`SpatialModel derive(layout, cellSizeM = 1.0)` returns: `width`, `height` (cells), `blocked[]` (row-major, index `y*width+x`), and per element with a category base ("shelf" in the sense of `StoreReadinessEvaluator.isShelf`): `anyAccessCells` (walkable cells 4-adjacent to its blocked footprint, ascending index) and `accessCell` (the single cell routing targets, per EP-02: `accessAngle` side when present, else nearest walkable cell to the long side; may be null). Entrance elements expose their footprint cells. If EP-02 names differ, task 0.3 adapts this change, not EP-02.

### 2. Components and reference set (BFS, deterministic)

- Walkable cell = not blocked. Scan cells in row-major order; each unlabelled walkable cell starts a BFS (4-connected, queue FIFO, neighbour order right, down, left, up). Component ids `C1..Cn` in order of first cell in the scan. Time and memory O(W·H), each cell visited once.
- Reference set R: the components that contain at least one walkable cell inside an entrance footprint expanded by one cell. No entrance: R = the largest component (ties: lowest id). More than one entrance: union (the existing blocking `ENTRANCE_COUNT` already reports the count).
- Limit: W·H ≤ 1 000 000 (same constant as `MAX_COVERAGE_CELLS`, the validator allows 1000 × 1000). Above it, or when the grid is missing or smaller than 1 m: no reachability findings except `REACHABILITY_NOT_COMPUTED`, and the report says `reachability.computed=false`. This mirrors `COVERAGE_NOT_COMPUTED`; never silently "no findings".

### 3. Findings and exact rules

| Code | Severity | Rule |
|---|---|---|
| `SHELF_UNREACHABLE` | BLOCKING | shelf whose `anyAccessCells` contain no cell of R (or is empty). One finding per shelf, `elementId` = shelf id, `layoutCode` = category. |
| `SHELF_ACCESS_BLOCKED` | WARNING | `anyAccessCells ∩ R ≠ ∅`, the shelf has an `accessAngle`, and the ring cells on the designated side contain no cell of R (side blocked, grid edge or isolated). The EP-02 access cell falls back to another side, so it is never null or outside R when the shelf is reachable; the rule therefore looks at the designated side itself. Reviewed on `store-layout-current.json`: all 38 shelves carry the editor default 90, 8 get the warning (3 on the grid edge, 5 touching a neighbouring fixture), see PR #289; likely noise from the default, open team question. |
| `WALKABLE_DISCONNECTED` | BLOCKING when the component contains the `accessCell` of at least one target shelf, otherwise WARNING | component not in R with at least `minIsolatedRegionCells` (provisional 9) cells. Smaller pockets are ignored. In save and activation responses (no product list) the severity is WARNING. Location = component centroid and bounds. |
| `ENTRANCE_NOT_CONNECTED` | BLOCKING | evaluated per entrance (not on the union R, so a second connected entrance cannot hide a dead one): one or more entrances exist and the entrance component contains no `anyAccessCells` of any shelf while another component does, or the entrance footprint expanded by one cell has no walkable cell. Not evaluated when no entrance exists (`ENTRANCE_COUNT` covers it). |
| `CHECKOUT_NOT_CONNECTED` | WARNING | element of type `checkout` whose `anyAccessCells` contain no cell of R. |
| `AISLE_TOO_NARROW` | WARNING | see decision 4. |
| `REACHABILITY_NOT_COMPUTED` | WARNING | decision 2 limit. |

Target shelf = shelf matched by at least one own product via `ShelfMatching.matches` (already computed as `hit[]`). The evaluator passes `Set<String> targetShelfIds` to the analyzer; the save and activation path passes an empty set.

Duplicate suppression: a shelf in an isolated component gets `SHELF_UNREACHABLE`; the component additionally gets one `WALKABLE_DISCONNECTED` (it names the region, not the shelves). Findings are ordered as today (BLOCKING first, stable), within a code by element id (numeric ascending, then text), then by component id.

### 4. Aisle width (sub-raster, deterministic)

- Rasterise blocked elements again at 0.25 m using the same blocking and rotation rule as EP-02 with cell size 0.25 (EP-02 vectors carry the cell size). Skip this pass when `W·H·16 > 4 000 000` and report `reachability.aisleWidthComputed=false`.
- For each free sub-cell compute `runX` and `runY`: length in sub-cells of the contiguous free run in its row and column (grid border counts as blocked). Clearance = `min(runX, runY)·0.25`; corridor length = `max(runX, runY)·0.25`.
- A sub-cell is narrow when clearance < `minAisleWidthM` (provisional 1.0) and corridor length ≥ 2.0 m. Group narrow sub-cells by 4-connectivity; report a group with at least 16 sub-cells (1 m²) as one `AISLE_TOO_NARROW` finding: location = group centroid and bounds, `elementIds` = ids of the blocking elements whose bounds touch the group (at most 10, ascending). Only groups with a member whose parent 1 m cell, or a 4-neighbour of it, is in R are reported (the 1 m raster rounds footprints up, so the parent cell of a gap between two blocks is itself blocked; the neighbour rule reaches the open end of the corridor).
- Time and memory O(sub-cells). All thresholds live in `readiness/reachability-rule.json` and are provisional; the 1.0 m value is the program's planning minimum, not a legal or accessibility figure (UNVERIFIED against a real store; no wheelchair or cart width has been measured).

### 5. Response shape

`ReadinessFinding` gets nullable `location` (secondary 7-argument constructor stays):

```json
{ "severity": "BLOCKING", "code": "SHELF_UNREACHABLE", "message": "Regal 520/1 ist vom Eingang nicht erreichbar.",
  "elementId": "1770804649417", "productId": null, "layoutCode": "520/1", "beaconCode": null,
  "location": { "x": 12.5, "y": 8.5, "bounds": { "minX": 10, "minY": 8, "maxX": 15, "maxY": 9 },
                "elementIds": ["1770804649417"], "componentId": null } }
```

`x`, `y` metres (1 unit = 1 m, y down, rounded to 0.1). `ReadinessReport.reachability`: `{ computed, aisleWidthComputed, cellSizeMeters, componentCount, referenceComponentIds[], isolatedRegions[{id, cells, bounds, containsShelves}] }`. `StoreLayoutResponse.reachability`: `{ computed, findings[] }`, present only in save and activation responses (null elsewhere).

### 6. Where the code runs

- Java: `LayoutReachabilityAnalyzer` (pure, no CDI) called by `StoreReadinessEvaluator.evaluate` after beacon checks (inside the `coverageComputed` style guard) and by `StoreLayoutAdminService` after persisting. Analysis cost is bounded by decision 2 and 4; no I/O.
- TypeScript: `admin-ui/src/editor/reachability.ts` implements decisions 2 to 4 on top of the EP-02 TypeScript derivation, run in a worker like `coverage.worker.ts`; `ReachabilityPanel.tsx` lists findings, overlay colours unreachable shelves red, isolated regions hatched, narrow groups amber, with text and shape (not colour only) for accessibility.
- Editor selects `?elementId=` on load and scrolls/pans to it.
- iOS: `IndoorGraph.unreachableShelves` becomes production code used when a layout is applied; unreachable shelf ids are kept in the navigation session; a product target on such a shelf shows "Kein Weg zu diesem Regal" and clears the route instead of drawing nothing. Detailed UI placement is decided in task 6.1 after locating the stop card.

### 7. Vectors

`spatial/vectors/reachability.json`: `{ "rule": {…same values as reachability-rule.json…}, "cases": [{ "id", "layout", "targetShelfIds", "expected": [{code, severity, elementId?, componentCells?, bounds?}], "expectedReachability": {…} }] }`. Case catalogue: open room no findings; shelf enclosed by four shelves; wall splitting the store; entrance blocked by shelf; 0.6 m gap between two shelves; `accessAngle` into a wall; rotated shelf where the exact polygon leaves a gap the bounding box would close (documents the former Java divergence); 3-cell pocket ignored; anchor does not block; checkout unreachable; no entrance; grid 1001 × 1000 not computed. Java and TypeScript compare findings as sets of (code, severity, elementId, rounded location) so ordering differences cannot hide a mismatch, and additionally assert the documented order.

## Risks / Trade-offs

- False positives on real layouts: an outer wall ring with outside grid margin produces a large isolated region without shelves (WARNING). Mitigation: severity WARNING when no shelf is inside; the operator guide explains cropping the grid to the building. Task 4.3 runs all repository layouts and records the results.
- The GREEN full-run (`StoreOnboardingFullRunIT`, synthetic market `kit/spar-markt`) may turn YELLOW or RED. Mitigation: task 4.3 decides per finding whether the layout or the rule is wrong; the fixture is corrected, the rule is not weakened to pass.
- Thresholds (9 cells, 1.0 m, 2.0 m, 16 sub-cells) are provisional until a real store is digitised.
- Two implementations (Java, TS) can drift; the vectors are the guard.
- EP-02 slips: this change cannot start (BLOCKER for implementation, not for review).

## Migration Plan

No data migration. Behaviour change: stores that were GREEN may become YELLOW or RED on the next readiness call; no stored data changes, no activation is blocked. Roll out backend first (additive fields), then admin-ui, then iOS. Rollback: revert the commit; clients ignore the optional fields.

## Test Strategy

- Linux cloud: Java unit tests for the analyzer and evaluator (`mvn -B test -Dtest='LayoutReachability*,StoreReadinessEvaluator*'`), vector test in Java and `npm test` (node test runner, flat files under `admin-ui/src/editor/`), Playwright `editor-reachability.spec.ts` and `readiness.spec.ts`, `npm run contract:check`, `openspec validate --strict`.
- Property-style test: random layouts from a seeded generator compare BFS result to a brute-force flood fill and to the Swift expectation encoded in vectors.
- macOS/Xcode (Lokal): `UnreachableShelfTests` extension and the stop-card behaviour; SwiftUI check in the simulator.
- Devices: none needed.

## Definition of Done

- All findings in the table are produced exactly as specified for every vector case in Java and TypeScript.
- Save and activation responses carry `reachability`; neither is blocked by it (test).
- Readiness report for `kit/spar-markt` and the demo layout is reviewed and documented; any fixture fixes are committed.
- Overlay, readiness page and `?elementId=` selection covered by Playwright.
- OpenAPI and generated types updated; `npm run contract:check` green; `openspec validate add-layout-reachability-validation --strict` green.
- iOS part merged or explicitly split to a follow-up PR with the reason recorded.

## Open Questions

- BLOCKER (implementation): EP-02 interface names and the access-cell rule (decision 1). Resolved by task 0.3 once EP-02 is merged.
- (Mensch: Team-Entscheid) Is `CHECKOUT_NOT_CONNECTED` a WARNING (proposed) or BLOCKING? Checkouts are not navigation targets today.
- (Mensch: Team-Entscheid) Minimum aisle width 1.0 m: confirm against a real aisle and cart width during the first store survey; no number is validated yet.
- Should a region without shelves outside the building (grid margin) be suppressed by an explicit layout marker later? Not decided; WARNING only for now.
