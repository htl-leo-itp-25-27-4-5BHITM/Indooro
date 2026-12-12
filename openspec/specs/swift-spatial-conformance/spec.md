# swift-spatial-conformance Specification

## Purpose
Defines how the Swift test suite checks the iOS walkable-graph build against the shared vectors in `spatial/vectors/`, including the list of known divergences. Implemented by `SpatialGridVectorTests`, `SpatialAccessVectorTests` and `SpatialVectorFiles` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests`.
## Requirements
### Requirement: The Swift graph build is checked against the shared spatial vectors
The Swift test suite SHALL run every case of every file of `spatial/vectors/` with schema `indooro-spatial-vectors/1` that has an inline `layout` and no layout `boundary` through the same path the app uses (`LayoutGraphSnapshot(revision:layout:)`, which builds the graph with `IndoorGraphBuilder.fromLayout`), and SHALL compare `expected.grid` (`cols`, `rows`), `expected.blockedRows` (a cell is `.` exactly when the graph has a node for it) and `expected.components` (4-connected components over the graph edges, ids `k0, k1, ...` by first cell in row-major order, `size`, `firstCell`). The test SHALL report every differing case of a run, not only the first. The test SHALL NOT modify any vector file.

#### Scenario: Wall splits the floor
- **GIVEN** the case `wall-splits-floor-two-components` (5 x 3 grid, wall at x = 2, 1 wide, 3 high)
- **WHEN** the Swift runner derives the graph
- **THEN** `blockedRows` equals `["..#..", "..#..", "..#.."]` and the components are `k0` (size 6, first cell [0,0]) and `k1` (size 6, first cell [3,0])

#### Scenario: Fractional grid size
- **GIVEN** the case `fractional-grid-5-7x4-2` with `gridSize` 5.7 x 4.2
- **WHEN** the runner builds the snapshot
- **THEN** the grid is 5 columns by 4 rows, equal to `expected.grid`

#### Scenario: Grid below one cell
- **GIVEN** the case `degenerate-grid` with `gridSize` 0.9 x 3 (expected `cols` 0, `rows` 0, `blockedRows` `[]`, no components)
- **WHEN** the runner builds the snapshot and compares
- **THEN** the derived grid is 0 x 0, `blockedRows` is `[]` and the components are empty, equal to `expected`

#### Scenario: Rotated footprint
- **GIVEN** the cases of `footprints.json` with rotations of 90, 45 and 180 degrees
- **WHEN** the runner compares `blockedRows`
- **THEN** every such case matches, or is listed as a known divergence with its reason

#### Scenario: One run reports all differences
- **GIVEN** two cases whose derived rows differ from the vector
- **WHEN** the test runs
- **THEN** both cases are reported as failures, each naming the file, the case id and the field

### Requirement: The vectors are found or the test fails
The runner SHALL locate `spatial/vectors` first through the environment variable `INDOORO_SPATIAL_VECTORS_DIR` and otherwise by walking up from the test file (`#filePath`) to the repository root. If no directory is found, or fewer than 40 model cases are found in total, or fewer than 25 cases are compared, the test SHALL fail with a message naming the searched path. It SHALL NOT skip. The vectors SHALL NOT be copied into the Swift package as resources.

#### Scenario: Directory missing
- **GIVEN** `INDOORO_SPATIAL_VECTORS_DIR` points to an empty directory
- **WHEN** the test runs
- **THEN** it fails and the message names the directory

#### Scenario: Default location on Linux
- **GIVEN** a checkout of the repository and `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`
- **WHEN** the tests run without the environment variable
- **THEN** the vectors are found and at least 25 cases are compared

#### Scenario: Access-cell runner uses the same locator
- **GIVEN** the helper shared with `SpatialAccessVectorTests`
- **WHEN** the vectors directory is missing
- **THEN** `SpatialAccessVectorTests` fails as well and does not report a skip

### Requirement: Known divergences are explicit and cannot go stale
Every case that the Swift runner does not expect to match SHALL be listed in one table with the case id, the field, the reason and the section of `spatial/DIVERGENCES.md` (or the pull request that records an undocumented mismatch). The runner SHALL still evaluate a listed case and SHALL fail if it matches. Cases with a layout `boundary` SHALL be skipped with the printed reason "no outline rule in the iOS graph". Every skip SHALL be printed with its reason. A case that is neither listed nor skipped and differs SHALL fail.

#### Scenario: Listed divergence still differs
- **GIVEN** `blocking-types-6x3` is listed because `poi` blocks in the iOS graph
- **WHEN** the test runs on code where `poi` still blocks
- **THEN** the case differs as expected and the test passes

#### Scenario: Divergence fixed
- **GIVEN** `blocking-types-6x3` is listed and the iOS graph no longer blocks `poi`
- **WHEN** the test runs
- **THEN** it fails with the message that the entry is stale and must be removed

#### Scenario: Unlisted mismatch
- **GIVEN** a case not in the table whose `blockedRows` differ
- **WHEN** the test runs
- **THEN** it fails; the fix is a documented divergence entry with a reason or a change of the rule, never an edit of the vector in this change

### Requirement: The coverage of the Swift runner is stated
Each run SHALL print one line with the number of compared cases, the skipped cases with reasons and the vector fields that Swift does not derive (`entrances`, `aisles`, `aisleAt`). The documentation in `swift/indooro-EinkaeuferFinal/TESTING.md` SHALL state that passing the Swift runners does not cover those fields.

> **Status 2026-12-12 — PARTLY MET:** the printed line and `TESTING.md` still list `aisles` and `aisleAt` as not derivable in Swift, but `SpatialAisles` exists and `SpatialAisleVectorTests` compares both fields; only `expected.entrances` has no Swift comparison. Tracked: none.

#### Scenario: Coverage line
- **WHEN** the test finishes
- **THEN** the output contains `SPATIAL grid vectors compared=` followed by the count, the skipped list and `notDerivableInSwift=[entrances, aisles, aisleAt]`

### Requirement: Vector changes start the Swift Linux job
The workflow `.github/workflows/swift-linux.yaml` SHALL list `spatial/vectors/**` in the `paths` of both its `pull_request` and its `push` trigger, so that a change to a vector file runs the Swift runners on Linux.

#### Scenario: Vector-only pull request
- **GIVEN** a pull request that changes only `spatial/vectors/footprints.json`
- **WHEN** the workflows are evaluated
- **THEN** the job `swift-core-linux` is started

