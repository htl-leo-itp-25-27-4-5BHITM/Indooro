## Context

- Vectors: eight JSON files in `spatial/vectors/`. Five use schema `indooro-spatial-vectors/1` (`grid-and-blocking` 8 cases, `footprints` 14, `components-and-access` 13, `aisles` 8, `real-layouts` 3); `reachability.json` and `route-order.json` have their own schemas and are skipped by `run_vectors.py`; `vectors.schema.json` is the JSON Schema. `expected` holds `grid`, `blockedRows`, `components`, `entrances`, `targets`, `aisles`, optional `aisleAt` (`spatial/README.md`). Two `footprints` cases have a layout `boundary` (outline polygon), which the iOS graph does not know.
- Swift today: `IndoorGraphBuilder.fromLayout` blocks cells (anchors, `beacon`, `entrance` free; rotated rectangles by separating axes with epsilon 1e-6; unrotated `floor(x) ..< floor(x)+max(1,ceil(w))`), and builds right and down edges between free cells with node id `y * gridWidth + x`: the model's 4-neighbour graph and node numbering. The app converts the grid with `Int(layout.gridSize.width)` (`LayoutGraphSnapshot.init(revision:layout:)`), equal to `floor` for positive values (DIVERGENCES.md section 4).
- EP-04 (open) adds `ShelfAccessCells` and `SpatialAccessVectorTests`, which locates the vectors with `#filePath` and `XCTSkip`s when they are missing.
- Linux CI: `.github/workflows/swift-linux.yaml` runs `swift test` in `swift:6.2-noble` with working directory `Packages/IndooroKit`; its summary check accepts "N tests skipped and 0 failures", so a skipped test passes CI silently.

## Goals / Non-Goals

Goals: make the Swift graph build answer to the shared vectors for grid size, blocked cells and components; fail when the vectors cannot be found; make divergences explicit and self-cleaning; run on Linux and on every vector change.

Non-Goals: change product code or vectors; derive entrances, aisles or access cells in Swift (EP-04, EP-06, EP-07); run `reachability.json` or `route-order.json`; decide the open rule questions of `spatial/DIVERGENCES.md` (marked "Team" there).

## Decisions

**D1. Vector files by path from `#filePath`, not SwiftPM resources.** The helper walks up from `#filePath` (at most 12 levels, the repository root holds `spatial/vectors`) and honours the environment variable `INDOORO_SPATIAL_VECTORS_DIR` first. Alternatives: (a) SwiftPM `resources: [.copy(...)]`: a resource path must lie inside the package directory, so the vectors would have to be copied or symlinked into `Packages/IndooroKit`, giving a second copy of a file that is shared by four languages (violates AD-4's single source) and a stale-copy failure mode; (b) a git submodule or build script that copies: more moving parts than the fault it removes. The cost of `#filePath`: the test needs the repository checkout at the compile-time path, which holds in `swift test` on Linux CI (`actions/checkout`, same container) and on a Mac; a built test bundle moved to another machine would not find the files, and then the test fails (D2).

**D2. Missing vectors fail, they do not skip.** EP-04's `XCTSkip("spatial/vectors not found")` passes CI silently (see Context). The helper throws a typed error; each test turns it into `XCTFail` with the searched path. After the helper refactor `SpatialAccessVectorTests` fails the same way. Both tests also assert minimum counts: at least 40 model cases found in total (46 in the repository today, counted 2026-12-06 from the five `indooro-spatial-vectors/1` files: 8 + 14 + 13 + 8 + 3; the floor is a guess with margin, replace it after the first run by the printed count minus a small allowance) and at least 25 compared per test (25 is the floor EP-04's `SpatialAccessVectorTests` already asserts; the expected value here is 46 minus 2 `boundary` cases minus the listed divergences, about 42).

**D3. Build the graph through the app path.** Decode the case layout into `LayoutData` (shop name placeholder, element ids = array index, as EP-04's test does), then `LayoutGraphSnapshot(revision: 0, layout:)`. This covers the `Int(gridSize)` conversion that the vectors test in `fractional-grid-5-7x4-2` and `degenerate-grid`. Vector element JSON has no `id` and `LayoutElement` requires one; the helper adds it before decoding.

**D4. Derived values.**
- `grid`: `(snapshot.gridWidth, snapshot.gridHeight)` against `expected.grid.cols/rows`, after one normalisation: if either side is 0 the derived grid is reported as 0 x 0, because the model has no cells then (`spatial/DIVERGENCES.md` section 4: "below 1 there are no cells"; the case `degenerate-grid`, gridSize 0.9 x 3, expects `cols` 0 and `rows` 0 while `Int(3)` gives `gridHeight` 3 in the app, which has no nodes either way). Without the normalisation that case would report a false grid mismatch. Negative or non-finite grid sizes do not occur in the vectors (verified 2026-12-06: only `fractional-grid-5-7x4-2` and `degenerate-grid` have a non-integer or sub-1 size); the helper checks finite and non-negative values before calling `Int(...)` (Swift traps on NaN, and `0..<-1` traps in `fromLayout`) and skips the case with a reason if not.
- `blockedRows`: with the normalised `cols`/`rows` of the derived grid (so `[]` for an empty grid), for `y in 0..<rows`, `x in 0..<cols`: `.` if the graph has a node with id `y * cols + x`, else `#`. A grid with `cols == 0` gives empty strings.
- `components`: union-find over `graph.edges` (`from`, `to`), then components ordered by their smallest node id (equals row-major first cell because the id is `y * cols + x`), `id = "k\(n)"`, `size`, `firstCell = [id % cols, id / cols]`. Compare as arrays of `(id, size, firstCell)`.
- Case results are collected per case so that one run reports all differing cases, not only the first.

**D5. Skips are explicit and few.** Allowed skips: (1) layout `boundary` present: the outline rule is not in the iOS graph (DIVERGENCES.md); (2) listed divergence (D6); (3) case without inline `layout`/`expected` (none today). Every skip is printed with its reason; an unlisted mismatch is a failure, never auto-skipped.

**D6. Known divergences with a stale guard.** A dictionary `[caseID: (field, reason)]` in the test, starting from `spatial/DIVERGENCES.md` and the first Linux run: `blocking-types-6x3` (poi blocks in iOS, section 1) and `invalid-size-ignored-and-missing-size` (non-positive sizes not ignored, section 2), both already known to EP-04's runner. For a listed case the test computes the comparison and requires it to differ; if it matches, it fails with "remove the divergence entry". When the first run shows a further mismatch, the implementer adds it only if DIVERGENCES.md documents it, otherwise records it as "Found, not fixed" in the PR and lists it with reason "undocumented, see PR" (open question Q2). Rationale: a list that only grows hides the moment EP-06 fixes the rule.

**D7. Coverage line, not coverage claim.** The test prints `SPATIAL grid vectors compared=N skipped=[...] notDerivableInSwift=[entrances, aisles, aisleAt]`. It does not assert anything about the not-derivable fields; the spec states they are out of scope so that "Swift passes the vectors" is never read as covering them.

**D8. CI path filter.** Add `'spatial/vectors/**'` to the `pull_request.paths` and `push.paths` of `swift-linux.yaml`. Not `spatial/**` (the Python reference changes do not affect Swift). Alternative: no filter change and rely on any Swift file change; rejected because a vector edit in a PR that touches no Swift file would then never run the Swift runner, which is exactly the drift this change closes. `.github/workflows/spatial-model.yaml` already triggers on `spatial/**` but runs only Python and Java checks. `.github/workflows/ios.yaml` (macOS job, full suite) has no `spatial/vectors/**` filter either and is left alone: the runners run there on any Swift change, a vector-only change is covered by the Linux job, and the macOS job is the costly one (open question Q4).

## Algorithms

Comparison per case: decode, build snapshot, derive `(cols, rows)`, `blockedRows`, `components`, collect a list of difference strings `"<file> <id>: <field>: expected X, got Y"`; empty list means the case passed. Test: for each case, if listed, require non-empty; else require empty and report each difference with `XCTFail`.

## Error cases

Vectors directory missing: `XCTFail` naming the tried path and the env override. Unparseable file: `XCTFail` with file name. Schema string of a file not `indooro-spatial-vectors/1`: file ignored by the model-file filter (reachability, route-order), counted in the printed line. Layout that `LayoutData` cannot decode: `XCTFail` with case id (a vector must decode in the app).

## Risks / Trade-offs

- A real unlisted mismatch may appear on first run (rotated cases with the epsilon `1e-6`, `thin-rotated-wall-between-cells`, `real-*` layouts). Mitigation: D6, and the rule that the implementer reports it; the vector is never edited to make Swift pass.
- `LayoutElement` decoding aliases (`beaconId`, identity keys) might reject odd vector elements; then the helper decodes elements from a normalised dictionary. Verify on the first run.
- EP-04 may change `IndoorGraph.swift` again before this change starts (footprint refactor is already in its branch). The runner only uses `fromLayout` through the snapshot and the internal `nodes`/`edges` via `@testable import`.
- `#filePath` dependence (D1).

## Migration

None. Tests only.

## Open questions for the team

- Q1. Should `swift-linux.yaml` fail the job when the printed `compared` count falls below a floor (a count guard like the existing 200)? That is a lane `ci` decision; this change only asserts inside the test.
- Q2. Undocumented mismatches found on the first run: fix the rule in Swift (EP-04/EP-06 scope), change the vectors (a rule change for all four languages), or record as divergence? The team decides per case; this change records them.
- Q3. The `poi` and invalid-size rules are marked "(Team)" in `spatial/DIVERGENCES.md`. The runner follows the vectors as they are.
- Q4. Should `ios.yaml` also get `spatial/vectors/**`? Not needed for correctness (Linux runs the same tests); only a team decision about macOS runner minutes.
