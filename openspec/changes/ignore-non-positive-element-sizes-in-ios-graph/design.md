## Context

- The rule is normative in `define-spatial-store-model` (requirement "Blocking depends on the element type"): non-finite `x`/`y`, or a present `width`/`height` that is not finite or not greater than 0, makes the element ignored; an absent size counts as 1. The reference is `_Element` in `spatial/reference/spatial_model.py` (`valid` false, `blocks` false, no target, no entrance).
- Swift derives blocked cells in exactly one place for graph and access cells: `IndoorGraphBuilder.footprintCells` (`IndoorGraph.swift`). `fromLayout` unions its result; `ShelfAccessCells` calls it per element and also decides which elements are targets (`isTarget`) and entrances.
- Current Swift behaviour for a present non-positive size: unrotated (rotation absent, or `isAxisAligned`, i.e. a multiple of 360) `max(1, ceil(w))` gives one cell; rotated returns an empty set (`guard rectWidth > 0, rectHeight > 0`). Non-finite sizes cannot come from JSON (default `JSONDecoder` rejects `NaN`/`Infinity` tokens; EP-104 bounds finite values) but can be built in code.
- EP-106 drops elements without `x`/`y` at decode time. EP-104 bounds present numbers at decode time. Neither touches the graph. EP-106 design D5 reserved the non-positive-size part for this change.

## Goals / Non-Goals

Goals: the Swift graph and access cells follow the model for unusable geometry; the vector `invalid-size-ignored-and-missing-size` passes both Swift runners without a divergence entry; one definition of "usable geometry".

Non-Goals: decode-time rejection or normalisation of sizes (the layout stays as stored); map drawing; other platforms; `poi`; boundary; any change to a vector.

## Decisions

**D1. One helper, applied in `footprintCells`.** `static func hasUsableGeometry(_ element: LayoutElement) -> Bool` in `IndoorGraphBuilder`: `x.isFinite && y.isFinite` and, for each of `width`, `height`, `nil` or (`isFinite` and `> 0`). `footprintCells` starts with the beacon/entrance/anchor exemption (unchanged), then `guard hasUsableGeometry(element) else { return [] }`, then the rotated and unrotated branches as today.
- Alternative: filter elements in `fromLayout` and in `ShelfAccessCells` separately. Rejected: two places can drift; the existing design already shares `footprintCells` on purpose (its doc comment).
- Alternative: normalise at decode time (drop elements with non-positive size in `LayoutData`). Rejected: changes `LayoutData.elements` for every consumer (map, guidance, beacon catalog; a zero-size `beacon` element is still a valid beacon: the model ignores it for blocking, but beacon types never block anyway), and overlaps EP-106/EP-104 in `IndooroModels`.
- Alternative: treat `0` as "missing, counts as 1" like the Web client (`Number(w) || 1`). Rejected: the model decision (`DIVERGENCES.md` section 2) is "ignored".

**D2. Access cells.** `ShelfAccessCells.blocks(_:)` becomes `type != beacon && != entrance && !isAnchor && hasUsableGeometry`. Then an invalid element has no `footprints[index]` entry and is skipped by the `guard let footprint = footprints[index], isTarget` line: no target, as in the reference (`if not e.blocks or not _is_target(e): continue`). The entrance loop `for element in elements where element.type == "entrance"` gets `&& hasUsableGeometry`, as the reference computes an entrance only for valid elements. Without this, an `entrance` of width 0 would still snap and could make a component "reachable".
- The `elementIndex` of the remaining targets keeps the index in the input array (unchanged), so the vector's target `index: 1` matches.

**D3. Other consumers of sizes (decisions).**

| Consumer | Uses size for | Decision |
|---|---|---|
| `IndoorGraph.unreachableShelves` (DEBUG, `BeaconManager`) | shelf centre `x + (width ?? 1) / 2` | skip elements without usable geometry (they block nothing, so "unreachable" is meaningless); 1 line |
| `IndoorGraph.entrancePoint` (route origin, `NavigationSessionCore.swift`) | centre of the first `entrance` | not changed; an entrance with width 0 gives a centre at its `x`, still a sensible point; file is also edited by EP-07 (PR #429); open question 1 |
| `GuidanceLandmark.landmarks` | centre of a labelled shelf/cooler/freezer | not changed; a label on a zero-size element still names a place; open question 1 |
| `BeaconPositionSolver`, `PositioningEngine`, `ReplayComparisonOutput` | `bounds.width/height` of the layout grid, not element sizes | not related |
| App map `ShelfView.swift`, `MapView.swift` | drawing size `(width ?? 1) * ppm` | not changed (needs Xcode, a zero-size shelf draws nothing or a line; the user sees the layout the editor drew); open question 2 |
| `RotatedRectGeometry.blockedCells` | rotated blocking | already ignores non-positive sizes; keep the guard; no change |

**D4. Order with EP-106 and EP-104.** This change needs the tolerant array of EP-106 only to remove the vector from the table (the case has an element without `x`); all code and unit tests of groups 1 and 2 are independent of it. The tasks therefore stop at precondition 0.2 when EP-106 is not on the base instead of working around it (no second decode path in tests). With EP-104 merged first, nothing changes here. If EP-104 is merged later, widths such as 1e30 start to throw at decode time; width 0 and -3 stay decodable, so this change keeps its meaning.

**D5. Access runner decode path.** `SpatialAccessVectorTests` decodes `[LayoutElement]` directly, so an element without `x` throws; it skipped the vector as a known divergence. Change it to `SpatialVectorFiles.layoutData(for: vector).elements`, the helper that already decodes "like the app does" and adds ids from the array index. The target `index` of the vector is the array index; an element without `x` (the last one in this vector) is dropped, so indices of the kept elements are unchanged here. For a vector with an x-less element before a target, the indices would shift; the runner does not have such a case, and a comment says so (it fails loudly through the count/index asserts if one is added).

**D6. Test of the invariants.** New `ElementGeometryTests` (names below, tasks group 1). Property-style loop (fixed table, no random generator needed): for sizes in `[nil, 0, -1, -0.5, 0.01, 1, 2.5]` x rotation in `[nil, 0, 360, 45]`, `footprintCells` is empty exactly when the size is present and non-positive, or the type is exempt; positive sizes keep today's cell counts (golden numbers computed from the current code before the change in task 1.1, see Data below).

## Data and algorithm

```swift
static func hasUsableGeometry(_ element: LayoutElement) -> Bool {
    guard element.x.isFinite, element.y.isFinite else { return false }
    for size in [element.width, element.height] {
        if let size, !(size.isFinite && size > 0) { return false }
    }
    return true
}
```

`footprintCells(of:)`: exempt types -> `[]`; `!hasUsableGeometry` -> `[]`; rotated -> `RotatedRectGeometry.blockedCells`; else the `floor`/`max(1, ceil)` loops. Complexity unchanged.

Vector walk-through (6 x 1): shelf (1,0) width 0 -> ignored; shelf (3,0) no size -> cell 3; shelf (5,0) height -1 -> ignored; shelf without `x` -> dropped by EP-106. `blockedRows` `...#..`, components `k0` size 3 first cell [0,0], `k1` size 2 first cell [4,0]; targets: only index 1 (the shelf at x=3), reachable false (no entrance), access cell (2,0) candidateCount 2. Measured in scratch with the proposed code: both runners `compared=43`.

## Error cases

| Element | Result |
|---|---|
| `width` 0, -3, `height` -1 (present) | ignored: no cell, no target, no entrance snap |
| `width` absent | counts as 1 (unchanged) |
| `width` 0.01 | still one cell (`max(1, ceil)`), unchanged |
| `x` or `y` NaN/infinite (built in code) | ignored (cannot come from JSON) |
| type `beacon`/`entrance`/anchor with width 0 | no blocking (unchanged); an `entrance` with width 0 is not used for snapping |
| rotated with width 0 | ignored (unchanged result, now by the shared helper) |

## Risks

- A layout in the field that relied on a width-0 shelf blocking one cell now has a hole in that place. The model says the element does not exist and the editor/backend show it the same way; no checked-in layout uses non-positive sizes (grep of `*.json` found only the vector). Accepted.
- Merge conflict with EP-06 in `footprintCells`/`blocks` when `poi` stops blocking: a few lines, either order.
- The app map still draws a zero-size shelf as the view decides (not verified, no Xcode): inconsistency between drawing and blocking is possible and is open question 2.

## Migration

None: no stored data, API or flag. Behaviour change is immediate on app update. No feature flag (the previous behaviour contradicted the model; a flag would keep a known defect selectable).

## Open questions for the team

1. Should `entrancePoint` and guidance landmarks also ignore elements without usable geometry (the model says "ignored", the code uses them as points)? Default here: no.
2. Should the app map hide shelves with non-positive size (drawing consistent with blocking)? Needs a look at the editor behaviour and Xcode; default: no change.
3. Should the backend validator reject non-positive sizes on save (so the app never sees them)? Owned by `add-layout-reachability-validation` / its follow-ups, not here.
