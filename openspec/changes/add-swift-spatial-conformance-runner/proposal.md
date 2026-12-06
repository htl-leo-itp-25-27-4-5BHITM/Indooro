## Why

The shared spatial conformance vectors `spatial/vectors/*.json` (schema `indooro-spatial-vectors/1`, change `define-spatial-store-model`, EP-02, AD-4) are the contract between implementations. Verified 2026-12-06 on `origin/eng/integration` (`8c22d8ad`) and on the open branch of EP-04:

- Runners exist for Python (`spatial/reference/run_vectors.py`, `tools/sim-lab/tests/test_spatial_vectors.py`), TypeScript (`admin-ui/src/editor/spatialModel.test.ts`; `tools/beacon-lab` per EP-11) and Java (`backend/indooro_server/src/test/java/at/htl/admin/readiness/SpatialModelVectorTest.java`, `RouteOrderVectorTest`). On `eng/integration` no Swift file mentions a vector file: `grep -rn "spatial/vectors\|components-and-access\|grid-and-blocking" swift/ --include=*.swift` is empty.
- EP-04 (`fix-positioning-pipeline-defects`, PR #387, branch `eng/fix-positioning-pipeline-defects`, in progress) adds `ShelfAccessCells` (`Sources/IndooroNavigation/AccessCells.swift`) and one Swift runner, `Tests/IndooroNavigationTests/SpatialAccessVectorTests.swift`. It compares only `expected.targets` (index, reachable, accessCell, candidateCount) of the cases that have no `boundary`, with two known divergences. It does not compare `expected.grid`, `blockedRows` or `components`.
- The Swift code that derives those three fields exists today: `IndoorGraphBuilder.fromLayout(gridWidth:gridHeight:elements:)` and `RotatedRectGeometry.blockedCells` in `Sources/IndooroNavigation/IndoorGraph.swift` (the 4-neighbour graph, node id `y * gridWidth + x`), reached from the layout through `LayoutGraphSnapshot(revision:layout:)` (`Int(layout.gridSize.width)`). `spatial/DIVERGENCES.md` sections 1, 2, 4 name the known differences of this code (`poi` blocks, non-positive sizes not ignored). Nothing checks them against the vectors, so the next change that touches blocking (EP-06 stops `poi` blocking, DIVERGENCES.md section 1) has no Swift regression net, and the Swift side of AD-4 stays unverified for these fields in all 46 cases (`grid-and-blocking` 8, `footprints` 14, `components-and-access` 13, `aisles` 8, `real-layouts` 3).
- Swift has no aisle segmentation and no entrance-cell derivation: `grep -n "aisle" Sources/IndooroNavigation/*.swift` finds only `aisleID` and `aisleProbability` fields of `PositionEstimate`. So `expected.aisles`, `aisleAt` (`aisles.json`) and `expected.entrances` cannot be checked and are not part of this change.

Evidence source: course check 2026-12-06 section 3 (idea), re-verified here; the idea as written ("no Swift runner at all") is only half true once EP-04 lands, so the change is narrowed to what EP-04 leaves open.

## What Changes

- New test `Tests/IndooroNavigationTests/SpatialGridVectorTests.swift`: for every case of every `indooro-spatial-vectors/1` file with an inline layout and no `boundary`, build the graph the way the app does (`LayoutGraphSnapshot(revision:layout:)`) and compare `expected.grid` (`cols`, `rows`), `expected.blockedRows` (walkable = a graph node exists for the cell) and `expected.components` (4-connected components over the graph edges, ids `k0, k1, ...` by first cell in row-major order, `size`, `firstCell`).
- New shared test helper `Tests/IndooroNavigationTests/SpatialVectorFiles.swift` (locate the directory, list model files, decode cases). EP-04's `SpatialAccessVectorTests` is changed to use it (its private `vectorsDirectory()` and the file loop move; assertions unchanged) so that there is one locator and one place that fails instead of skipping.
- A table of known divergences (case id, field, reason, section of `spatial/DIVERGENCES.md`). A listed case must still differ; if it passes, the test fails and asks for the entry to be removed ("stale divergence"). This is how EP-06 shrinks the table when it stops `poi` from blocking.
- A printed coverage line per run: cases compared, cases skipped with the reason (boundary, listed divergence), and the fields that Swift cannot derive (`entrances`, `aisles`, `aisleAt`), so a reader sees which groups are not checked in Swift.
- `.github/workflows/swift-linux.yaml`: add `spatial/vectors/**` to the `paths:` of `pull_request` and `push` (today a change to a vector file does not start the Swift job). This is a lane `ci` edit of two lines, named here on purpose (see Impact).
- Short section in `swift/indooro-EinkaeuferFinal/TESTING.md` (command, environment override, how to add a divergence). `spatial/README.md` is not edited (shared file).

## Capabilities

### New Capabilities

- `swift-spatial-conformance`: what the Swift runner compares, how it finds the vectors, how divergences are recorded, that it fails loudly instead of skipping, and which vector groups Swift does not check.

### Modified Capabilities

- None. The capability `spatial-store-model` (still in `openspec/changes/define-spatial-store-model`, not archived) is not modified; this change only adds a consumer of its vectors.

## Impact

- Files (lane `swift`, single writer): new `Tests/IndooroNavigationTests/SpatialGridVectorTests.swift`, new `Tests/IndooroNavigationTests/SpatialVectorFiles.swift`, edited `Tests/IndooroNavigationTests/SpatialAccessVectorTests.swift` (EP-04 file, helper use only), edited `swift/indooro-EinkaeuferFinal/TESTING.md`. No `Package.swift` change: `IndooroNavigationTests` already depends on `IndooroNavigation` and `IndooroModels`; no resources (see design D1).
- Lane `ci`: `.github/workflows/swift-linux.yaml`, two added path lines. Needs no other workflow edit. If the `ci` lane is held by another session when this change starts, the edit waits (task 5.1 says so) and the test still lands; the path filter is then reported as open in the PR.
- No product source change, no API, contract, Flyway or dependency change. No vector file is edited and no vector is added: `spatial/vectors/**`, `spatial/reference/**` and `spatial/README.md` are shared by four languages and stay as they are. A mismatch found by the runner is a finding (listed divergence or "Found, not fixed" in the PR), never a vector edit (AD-4: a rule change changes vectors and all implementations together, by its own change).
- Dependencies by EP id: hard EP-01 (merged, Linux package and `swift-linux.yaml`), EP-02 (merged, vectors), EP-04 (must be merged first: it owns the lane before this change per `IMPLEMENTATION-ROADMAP.md` lane order EP-01 → EP-05 → EP-04 → EP-06 → EP-07, it adds `SpatialAccessVectorTests` and the `footprintCells` refactor of `IndoorGraph.swift` that this change must not conflict with). Soft EP-06 (changes the `poi` rule and the walkable grid; after it the divergence table shrinks).
- Shared files that can conflict: `IndoorGraph.swift` (EP-04, EP-06, EP-32, not edited here), `SpatialAccessVectorTests.swift` (EP-04), `TESTING.md` (EP-04 adds a section too; append, do not reorder).
- Boundary to other changes: EP-04 owns the access-cell runner; EP-06 owns walkable-grid adoption and shrinks the table; EP-69 (`add-swift-core-property-and-fuzz-tests`) checks internal consistency, not cross-language agreement; EP-12 (`add-layout-reachability-validation`) task 0.6 records iOS entrance-to-shelf results and owns `reachability.json` (Java and TypeScript); EP-38 owns `route-order.json` (Java; Swift `TourPlanner` differs by design, see `spatial/README.md`). Aisles belong to EP-06/EP-07 when they add Swift aisle labels.
- Cloud class 1: the Swift tests run on Linux (`swift:6.2-noble`, `swift test`). Optional confirmation on macOS is tagged `(Lokal: macOS/Xcode)`. About 350 to 450 changed lines.
- Not in this change: a Swift aisle or entrance derivation, `reachability.json` and `route-order.json` runners, SwiftPM resource copies of the vectors, changes to `IndoorGraph.swift` or `ShelfAccessCells`, changes to vector files or the Python reference, a count guard change in `swift-linux.yaml`.
