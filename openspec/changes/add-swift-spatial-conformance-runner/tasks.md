## 0. Preconditions

- [ ] 0.1 Confirm EP-04 is merged: `git log --oneline origin/eng/integration | grep -i "positioning-pipeline"` and `ls swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests/SpatialAccessVectorTests.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/AccessCells.swift`. If not merged, stop and set the change `blocked` in the PR (swift lane order EP-04 before this change); do not edit EP-04's files on a parallel branch.
- [ ] 0.2 Confirm the vectors: `ls spatial/vectors/` lists `grid-and-blocking.json footprints.json components-and-access.json aisles.json real-layouts.json`; `python3 -I spatial/reference/run_vectors.py --check` passes. Record the case count: `python3 -I -c "import json,glob;print(sum(len(json.load(open(f))['cases']) for f in glob.glob('spatial/vectors/*.json') if json.load(open(f)).get('schema')=='indooro-spatial-vectors/1'))"`.
- [ ] 0.3 Linux Swift available: `swift --version` (6.2) or `docker run --rm swift:6.2-noble swift --version`. If neither works, stop and report the blocker; do not claim Linux results.
- [ ] 0.4 Baseline: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && (set -o pipefail; swift test 2>&1 | tee /tmp/baseline.log)`; note the `Executed N tests` line.
- [ ] 0.5 Re-verify the code facts of the design: `grep -n "static func fromLayout\|static func footprintCells\|static func blockedCells" Sources/IndooroNavigation/IndoorGraph.swift`; `grep -n "init(revision: Int, layout: LayoutData)" Sources/IndooroNavigation/LayoutGraphSnapshot.swift`; `grep -n "vectorsDirectory\|XCTSkip" Tests/IndooroNavigationTests/SpatialAccessVectorTests.swift`. Record deviations in the PR description.

## 1. Helper and its tests first

- [ ] 1.1 Write `Tests/IndooroNavigationTests/SpatialVectorFilesTests.swift` first: directory from the environment variable wins over `#filePath`; an empty directory gives the typed error with the path in its description; a file with schema `indooro-reachability-vectors/1` or `indooro-route-order-vectors/1` and `vectors.schema.json` are not model files; element ids are added as array index; non-finite grid sizes are reported as "not comparable". Use a temporary directory per test (`FileManager.default.temporaryDirectory`), no change of process environment (pass the override as an argument of the helper, default from `ProcessInfo`).
- [ ] 1.2 Create `Tests/IndooroNavigationTests/SpatialVectorFiles.swift`: `SpatialVectorFiles.directory(override:filePath:)`, `modelCases(in:)` returning `[SpatialVectorCase]` (`file`, `id`, `layoutJSON`, `expected`, `hasBoundary`, `params`), `layoutData(for:)` (decode with placeholder shop name and index ids). `swift test --filter SpatialVectorFilesTests`.
- [ ] 1.3 Edit `Tests/IndooroNavigationTests/SpatialAccessVectorTests.swift` (EP-04 file): replace its `vectorsDirectory()` and file loop by the helper, replace `throw XCTSkip` by `XCTFail` through the helper's error, keep every assertion and the `knownDivergences` table unchanged. `swift test --filter SpatialAccessVectorTests` must give the same `compared` count as before the edit (record both numbers).

## 2. Grid, blocked cells and components

- [ ] 2.1 Write `Tests/IndooroNavigationTests/SpatialGridVectorTests.swift` with the comparison of design D3 and D4 and the table of design D6 initially containing `blocking-types-6x3` and `invalid-size-ignored-and-missing-size`. Expected to fail or to list differences until the first run is evaluated.
- [ ] 2.2 Run `swift test --filter SpatialGridVectorTests 2>&1 | tee /tmp/spatial-grid.log` on Linux. For every reported difference: documented in `spatial/DIVERGENCES.md` sections 1 to 4 -> add a table entry with the section; not documented -> add an entry with reason "undocumented, see PR" and put the case id, field, expected and actual into the PR section "Found, not fixed". Do not edit vectors, the reference or product code.
- [ ] 2.3 Stale guard: temporarily remove one listed case's divergence in a scratch copy of the layout (or unit-test the comparison function with a matching case) and show that the stale-entry failure message appears (test `testStaleDivergenceEntryFails` with an injected table).
- [ ] 2.4 Threshold check: read the `compared` count from the log; set the minimum in the test to that count minus a small allowance (guess in design D2, replaced by the measurement) and write the measured numbers into the test comment.
- [ ] 2.5 Print the coverage line of design D7.

## 3. Failure instead of skip

- [ ] 3.1 Test `testMissingVectorsDirectoryFails` using an injected override pointing to an empty temporary directory; it asserts the failure through the helper function (not by letting the whole test fail).
- [ ] 3.2 Verify by hand that `INDOORO_SPATIAL_VECTORS_DIR=/nonexistent swift test --filter 'SpatialGridVectorTests|SpatialAccessVectorTests'` fails and does not report skipped tests; paste the summary line into the PR.

## 4. Documentation

- [ ] 4.1 Append a section "Spatial conformance vectors (Swift)" to `swift/indooro-EinkaeuferFinal/TESTING.md`: commands, `INDOORO_SPATIAL_VECTORS_DIR`, how to add or remove a divergence entry, what is not covered (`entrances`, `aisles`, `aisleAt`, `reachability.json`, `route-order.json`), "vectors are never edited from the Swift side".

## 5. CI path filter (lane `ci`)

- [ ] 5.1 Check that no other session holds the `ci` lane (`docs/engineering/routine/LOG.md`, open PRs touching `.github/workflows/`). Edit `.github/workflows/swift-linux.yaml`: add `- 'spatial/vectors/**'` to `on.pull_request.paths` and `on.push.paths`, nothing else. If the lane is busy, leave the workflow unchanged, list the requirement "Vector changes start the Swift Linux job" as open in the PR and in `backlog.yaml` notes.
- [ ] 5.2 `python3 -I -c "import yaml,sys;d=yaml.safe_load(open('.github/workflows/swift-linux.yaml'));print(d[True]['pull_request']['paths'])"` (PyYAML if present, else `grep -n "spatial/vectors" .github/workflows/swift-linux.yaml` shows two lines).

## 6. Final verification

- [ ] 6.1 Full Linux run: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && (set -o pipefail; swift test 2>&1 | tee /tmp/swift-full.log | tail -5)`: 0 failures, executed count above the baseline of 0.4 by the new tests, no new skips (`grep -c "skipped" /tmp/swift-full.log` equals the count of the baseline log `/tmp/baseline.log`).
- [ ] 6.2 `git diff --stat origin/eng/integration -- spatial/ swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources` is empty (no vector, reference or product change).
- [ ] 6.3 `python3 -I spatial/reference/run_vectors.py --check` still passes.
- [ ] 6.4 `npx -y @fission-ai/openspec@1.3.1 validate add-swift-spatial-conformance-runner --strict`.
- [ ] 6.5 (Lokal: macOS/Xcode) Optional: `INDOORO_CORE_ONLY=1 swift test --filter 'Spatial'` and the full package suite on macOS give the same compared counts.
