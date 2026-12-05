## Why

"Where can a customer walk" is implemented separately in at least seven places, with different answers for the same layout (audit `docs/engineering/audit/03-backend-and-digitalization.md` sections 1.5 and 6, `01-ios-positioning.md` sections 3-4, AD-4). Verified in code for this change:

- iOS `IndoorGraphBuilder.fromLayout` (`Packages/IndooroKit/Sources/IndooroNavigation/IndoorGraph.swift`): blocks everything except `beacon`, `entrance`, `anchor`; unrotated cells `floor(x)..floor(x)+max(1,ceil(w))`; rotated by exact area overlap (separating axis, 1e-6); `poi` blocks.
- Java `StoreReadinessEvaluator.blockedCells`: anchors block; rotated elements use the bounding box; unrotated rule as iOS. Its Javadoc still says "the iOS graph itself ignores rotation" (stale).
- Admin editor `admin-ui/src/editor/coverage.ts`: copy of the Java rule.
- Customer web `backend/.../META-INF/resources/customer/layout.js` (`buildGrid`): only `shelf` and `wall` block, so checkouts are walkable; unrotated cells `floor(x)..ceil(x+w)`; rotated by cell centre in rectangle.
- Positioning Lab `tools/beacon-lab/src/planning/walkable.ts`: blocks `shelf, checkout, wall, cooler, freezer, counter`; cell centre inside the rectangle (boundary inclusive) for all rotations.
- Simulator `tools/sim-lab/indooro_sim/layout.py`: blocks `shelf, checkout, counter, wall, cashier` (coolers and freezers are walkable), ignores rotation.
- Beacon planner `scripts/beacon-planner/layout.py`: two parallel rules (iOS rule and readiness rule).

Further gaps: aisles are not objects (only `_aisle_labels` in the research prototype `tools/sim-lab/indooro_sim/layout.py`), `accessAngle` is stored but unused and has no defined meaning (FSD open point OP-01; the editor writes 90 into every new element), nothing checks reachability on the server, and "1 unit = 1 m, origin top left, y down" exists only as a convention in `docs/pilot-readiness/operations/LAYOUT_CONVENTIONS.md`. The aisle-correctness metric (AD-1), the grid Bayes filter (EP-06, AD-2), reachability validation (EP-12) and the simulator (EP-08) all need one definition.

## What Changes

- New capability `spatial-store-model`: a normative, deterministic derivation from the existing layout JSON of coordinate frame and scale, blocking rule per element type, element footprint (unrotated and rotated), walkable cells, 4-neighbour graph, connected components, entrance cells, shelf access cells (with the `accessAngle` convention), and aisle segments with stable ids and widths. The layout JSON stays the only stored source; nothing derived is stored.
- Conformance vectors `spatial/vectors/*.json` (layout in, derived model out), their JSON Schema and format, and an initial set of 20 or more cases (hand-derived small cases plus generated cases from real repository layouts).
- Reference implementation in `spatial/reference/spatial_model.py` (Python standard library only) with the vector runner and CI workflow `.github/workflows/spatial-model.yaml`.
- Divergence report `spatial/DIVERGENCES.md`: for every existing implementation and each rule, its current behaviour and the decision taken here, plus a script that diffs the reference against the iOS and Java rules (as mirrored in `scripts/beacon-planner/layout.py`) over all layouts in the repository.
- Modified `store-layout-management`: "Layout grid and scale are explicit" and "Layout objects include routable access semantics" point to the model.

Decisions taken here as requirement decisions (each is a deliberate change for at least one implementation; details in design.md): `anchor`, `poi`, `entrance`, `beacon` never block; every other type, including unknown ones, blocks; rotated elements are sampled at cell centres on the exact rotated rectangle; the unrotated rule stays `floor(x)`, `max(1, ceil(w))`; entrances may be several; grid size is `floor` of `gridSize`.

## Capabilities

### New Capabilities

- `spatial-store-model`: derivation rules, output model, conformance vectors, reference implementation.

### Modified Capabilities

- `store-layout-management`: "Layout grid and scale are explicit", "Layout objects include routable access semantics".

## Impact

- New files: `spatial/README.md`, `spatial/DIVERGENCES.md`, `spatial/vectors/*.json`, `spatial/vectors/vectors.schema.json`, `spatial/reference/{spatial_model.py,run_vectors.py,export_cases.py,compare_legacy.py,test_spatial_model.py}`, `.github/workflows/spatial-model.yaml`. No product code changes.
- Not in this change (adoption, separate changes that each must pass the vectors): Swift runner and `IndoorGraphBuilder` alignment (needed by EP-04 access cell and EP-06; needs EP-01 for Linux tests), Java `StoreReadinessEvaluator` (EP-12), admin-ui `coverage.ts` and editor overlay (EP-12), customer `layout.js`, `tools/beacon-lab/src/planning/walkable.ts` (EP-11), `tools/sim-lab/indooro_sim/layout.py` (EP-08), `scripts/beacon-planner/layout.py`. The backlog text of EP-02 lists these runners and the fixes of the divergences as part of EP-02; this change delivers the specification and the reference and leaves adoption to named follow-up changes (see design Open Questions 1).
- Depends on: nothing. EP-01 is needed only by the later Swift adoption.
- Required by: EP-04 (access cell), EP-06, EP-08, EP-11, EP-12.
- Cloud class 1 (pure Python on Linux).
- Team coordination: the changed blocking of `poi` and of cooler/freezer in the web and simulator alter routes for layouts that use those types; decision list in design.md needs team confirmation (TEAM) before the adoption changes merge. `accessAngle` meaning needs a human decision (FSD OP-01).
