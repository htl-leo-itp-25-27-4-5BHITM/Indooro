# Divergences of existing implementations

> **2026-12-12: partly out of date.** Backend `SpatialModel` and the editor reachability check no longer treat `anchor` and `poi` as blocking. Still diverging: iOS graph (`poi` blocks), `StoreReadinessEvaluator`, lab and planner rules. See KI-13 in `docs/agents/KNOWN-ISSUES.md`.

Status: read from the code on 2026-12-05 for the change `define-spatial-store-model`. "Decision here" is the rule of
the capability `spatial-store-model` (see `openspec/changes/define-spatial-store-model/design.md`, D2-D7) as
implemented by `spatial/reference/spatial_model.py`. Nothing in this change alters product code; each adoption
change applies the decision and adds its own runner over `spatial/vectors/*.json`. Decisions marked (Team) need
confirmation by the team before the adoption change merges.

Adoption changes: Swift graph and access cells `fix-positioning-pipeline-defects` (access cells) and
`add-grid-bayes-position-estimator` (walkable grid); backend and admin editor `add-layout-reachability-validation`;
simulator `add-simulation-lab-core`; Positioning Lab `extend-positioning-lab-for-benchmarks`. No adoption change
is assigned to the customer web and the beacon planner; they are documented here only.

Implementations: **iOS** `IndoorGraphBuilder.fromLayout` (`IndooroNavigation/IndoorGraph.swift`); **Backend**
`StoreReadinessEvaluator.blockedCells`; **Editor** `admin-ui/src/editor/coverage.ts`; **Web** customer
`layout.js` (`buildGrid`); **Lab** `tools/beacon-lab/src/planning/walkable.ts`; **Sim** `tools/sim-lab/indooro_sim/layout.py`;
**Planner** `scripts/beacon-planner/layout.py` (two parallel rules, `walkable_cells` = iOS, `readiness_walkable_cells` = Backend).

## 1. Blocking types

Decision here: `beacon`, `entrance`, `anchor`, `poi` never block; every other type, including unknown and empty strings, blocks. (Team: `poi`, cooler/freezer/checkout walkable in some clients.)

| Implementation | Current behaviour | Adoption change |
|---|---|---|
| iOS | `beacon`, `entrance`, anchors do not block; `poi` and unknown types block | `add-grid-bayes-position-estimator`: stop blocking `poi` |
| Backend | only `beacon`, `entrance` exempt; anchors and `poi` block (defect: anchors are floor markers) | `add-layout-reachability-validation`: exempt `anchor`, `poi` |
| Editor | same as Backend | `add-layout-reachability-validation` |
| Web | only `shelf` and `wall` block; checkout, counter, cooler, freezer, `poi` walkable | none assigned (documented only); routes through checkouts and coolers change if adopted |
| Lab | only `shelf, checkout, wall, cooler, freezer, counter` block; everything else walkable (unknown types too) | `extend-positioning-lab-for-benchmarks`: unknown types block |
| Sim | only `shelf, checkout, counter, wall, cashier` block; coolers and freezers walkable | `add-simulation-lab-core`: coolers and freezers block |
| Planner | both the iOS and the Backend rule | none assigned (documented only) |

## 2. Unrotated footprint

Decision here: cells `floor(x) ..< floor(x) + max(1, ceil(w))` and likewise in y, clipped to the grid; missing `width`/`height` count as 1; elements with non-finite `x`/`y` or present but non-finite or non-positive size are ignored.

| Implementation | Current behaviour | Adoption change |
|---|---|---|
| iOS | same as the decision (missing size 1); elements without `x`/`y` (EP-106) and with non-positive or non-finite sizes (EP-109) are ignored; finite sizes and positions above 2000 and a non-finite `rotation` are ignored in code-built input (decode rejects them anyway) | none (conforms) |
| Backend, Editor | same as the decision; elements with NaN `x`/`y` skipped, non-positive sizes are not ignored | `add-layout-reachability-validation` (ignore non-positive sizes) |
| Web | `floor(x) ..< ceil(x + w)`; `Number(w) \|\| 1` turns 0 into 1 | none assigned; differs for fractional `x` (e.g. `x = 2.6`, `w = 1` covers cells 2 and 3 in Web, cell 2 here) |
| Lab | cell centre inside the rectangle, boundary inclusive | `extend-positioning-lab-for-benchmarks` |
| Sim | `floor(x) ..< ceil(x + w)`, `int()` | `add-simulation-lab-core` |
| Planner | iOS and Backend rule | none assigned |

## 3. Rotated footprint

Decision here: if `fmod(rotation, 360) != 0` a cell is blocked when the rotated rectangle overlaps its interior by more than `1e-6` m on all four separating axes (Swift `RotatedRectGeometry`). Rotation is clockwise on screen about the rectangle centre (identical sign in all implementations).

| Implementation | Current behaviour | Adoption change |
|---|---|---|
| iOS | the decision (separating axes, `1e-6`) | none (conforms) |
| Backend, Editor | bounding box of the rotated rectangle (overcounts; `StoreReadinessEvaluator` Javadoc still says "the iOS graph itself ignores rotation", which is stale: iOS handles rotation) | `add-layout-reachability-validation`; fix the Javadoc there |
| Web | cell centre inside the rotated rectangle (eps `1e-9`) | none assigned |
| Lab | cell centre inside the rotated rectangle, boundary inclusive | `extend-positioning-lab-for-benchmarks` |
| Sim | rotation ignored | `add-simulation-lab-core` |
| Planner | SAT (iOS rule) and bounding box (Backend rule) | none assigned |

`compare_legacy.py` on the repository layouts: the Backend rule differs from the reference on the rotated-shelf fixtures (`store-layout-rotated-shelf-no-label.json`, 18 cells).

## 4. Grid size

Decision here: `cols = floor(gridSize.width)`, `rows = floor(gridSize.height)`; below 1 there are no cells.

| Implementation | Current behaviour | Adoption change |
|---|---|---|
| iOS, Backend, Editor, Sim, Planner | truncation (`Int(...)`, `(int)`, `int()`), equal to `floor` for positive values | none |
| Web | `floor`, negative clamped to 0 | none |
| Lab | `ceil(width)` columns, but cells whose centre is at or beyond the width are dropped (so a partial last cell is not walkable, as with `floor`) | `extend-positioning-lab-for-benchmarks` |

## 5. Entrance handling

Decision here: every `entrance` element yields an entrance cell, the walkable cell with the nearest centre to the entrance centre (ties: smaller node id), only within `entranceSnapMaxMeters` (2.0, provisional; Team), else null. Several entrances are allowed.

| Implementation | Current behaviour | Adoption change |
|---|---|---|
| iOS | first entrance centre, route start snaps to the nearest free node without a distance limit (an entrance walled into shelves routes silently) | `fix-positioning-pipeline-defects` / `add-grid-bayes-position-estimator` |
| Backend | exactly one entrance required (`ENTRANCE_COUNT`, a readiness finding, not geometry); position unused | `add-layout-reachability-validation` keeps the finding, uses the cell for reachability |
| Editor | none | `add-layout-reachability-validation` |
| Web | first entrance centre, `cellOf` BFS to the nearest walkable cell | none assigned |
| Lab, Sim, Planner | none | `extend-positioning-lab-for-benchmarks`, `add-simulation-lab-core`; planner none |

## 6. Access cells

Decision here: ring of walkable 4-neighbours of the footprint; entrance component preferred; `accessAngle` side (0 top, 1 right, 2 bottom, 3 left; open question OP-01, convention provisional) with fallback to the long sides, then the whole pool; nearest to the element centre, ties by node id.

| Implementation | Current behaviour | Adoption change |
|---|---|---|
| iOS | shelf centre snapped to the nearest free node (can be another aisle); `accessAngle` unused | `fix-positioning-pipeline-defects` |
| Web | `accessCell`: walkable 4-neighbour of the footprint nearest to the centre, ties by iteration order | none assigned (covered by vectors if adopted) |
| Backend, Editor, Lab, Sim, Planner | none | `add-layout-reachability-validation` (reachability of every shelf) |

## 7. Aisles

Decision here: aisle segments from the prototype in Sim, with the parameter `aisleReach` (3, provisional; Team), stable ids `V<x>_<y>` / `H<x>_<y>`, widths, runs.

| Implementation | Current behaviour | Adoption change |
|---|---|---|
| Sim | `_aisle_labels`: reach fixed at 3, running integer labels, walls include outside-the-grid | `add-simulation-lab-core` (replace by the vectors' model) |
| All others | none | consumers of the aisle metric (EP-09) |

## Reproducing the numbers

`python3 -I spatial/reference/compare_legacy.py` prints per layout JSON the number of cells on which the reference
differs from the iOS rule and from the Backend rule (as mirrored by the Planner). Result at the time of this change:
zero differences for all integer-aligned unrotated layouts; the Backend rule differs on layouts with `anchor` elements
(`ui-test-store/layout.json` 2 cells, `layout-2.json` 1 cell, `store-layout-with-anchors.json` 2 cells) and on the
rotated-shelf fixtures (18 cells). The iOS rule agrees everywhere in the repository because no checked-in layout uses
`poi`.
