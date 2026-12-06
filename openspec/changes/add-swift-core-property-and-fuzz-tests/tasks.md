## 0. Preconditions

- [x] 0.1 Confirm EP-01 is on the base branch: `ls .github/workflows/swift-linux.yaml swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigationTestKit/SeededRandom.swift`. Check which of EP-04, EP-05, EP-35, EP-36, EP-37 are in progress or merged (`docs/engineering/backlog.yaml`); lane `swift` allows one writing session at a time. Create branch `eng/add-swift-core-property-and-fuzz-tests` from `eng/integration`.
- [x] 0.2 Linux Swift available: `swift --version` (6.2) or `docker run --rm swift:6.2-noble swift --version`. If neither works, stop and report the blocker; do not claim Linux results.
- [x] 0.3 Record the baseline: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && (set -o pipefail; swift test 2>&1 | tee /tmp/baseline.log)`; note the `Executed N tests` line and `swift test --filter NavigationReplayTests 2>&1 | grep '^REPLAY ' > /tmp/replay-before.txt`.
- [x] 0.4 Re-verify the code facts of design D3 before writing assertions: `grep -n "func nearestNode\|func project(point\|func distances\|func shortestRoute\|func unreachableShelves" Sources/IndooroNavigation/IndoorGraph.swift`, `grep -n "func filter\|func reset\|isInitialized" Sources/IndooroNavigation/KalmanFilter.swift`, `grep -n "func update\|func reset" Sources/IndooroNavigation/PoseFusionService.swift`, `grep -n "static func parse\|static func jsonl\|isValidMarker\|isValidSyncLabel" Sources/IndooroNavigation/NavigationReplay.swift`. If EP-04 replaced or removed `KalmanFilter`, drop task 4.1 and the F1 rows and note it in the PR.

## 1. Property kit (tests of the kit first)

- [x] 1.1 Add to `Package.swift` the target `IndooroPropertyKit` (no dependencies, no resources, `swiftSettings: [.swiftLanguageMode(.v5)]`) to `portableTargets` (not a product) and a test target `IndooroPropertyKitTests` depending on it and `XCTest` only. Add `IndooroPropertyKit` to the dependencies of `IndooroModelsTests`, `IndooroNavigationTests` and `IndooroNavigationTestKit`. Check: `swift package describe --type json | python3 -c "import json,sys; print(sorted(t['name'] for t in json.load(sys.stdin)['targets']))"` lists the new targets and still no external dependency.
- [x] 1.2 Write `Tests/IndooroPropertyKitTests/PropertyRunnerTests.swift` first: same seed same draws; failure carries case index and seed; `INDOORO_PROPERTY_SEED` runs one case (set the env value through an injectable `PropertyEnvironment` struct, not by mutating the process environment); iterations override and invalid values fall back; `SplitMix64` first 8 outputs for seed 0 and seed 42 equal the values printed by the old implementation (capture them from `git show HEAD:...SeededRandom.swift` compiled in a scratch script before moving). Expected: fails to compile until 1.3.
- [x] 1.3 Create `Sources/IndooroPropertyKit/{SplitMix64,Property,JSONMutator,Generators}.swift` per design D1 and D2. `Generators.swift`: `randomUnicodeString`, `uuidSpellings(of:)`, `randomPolyline`, `randomFiniteDouble`. `JSONMutator`: `flipByte`, `truncate`, `duplicateLine`, `swapLines`, `injectControl`, `nestingBomb(depth:)`, `repeatLine(toBytes:)`. Run `swift test --filter IndooroPropertyKitTests`.
- [x] 1.4 Move `SplitMix64` out of `Sources/IndooroNavigationTestKit/SeededRandom.swift` (keep the file with `@_exported import IndooroPropertyKit`). If the compiler rejects it, use the fallback of D2. Run the full `swift test` and `swift test --filter NavigationReplayTests 2>&1 | grep '^REPLAY ' | diff - /tmp/replay-before.txt` (must be empty).
- [x] 1.5 Add `assertProperty` to `IndooroNavigationTestKit` and `Tests/IndooroModelsTests/AssertProperty.swift`; replace the inline generator in `Tests/IndooroModelsTests/SIMDShimTests.swift` (Apple-only block) by `SplitMix64` from the kit.
- [x] 1.6 Add `Sources/IndooroNavigationTestKit/RandomLayouts.swift` (design D4) with a test `Tests/IndooroNavigationTests/RandomLayoutsTests.swift`: same seed gives equal JSON bytes, exactly one entrance, ids unique, decodes to `[LayoutElement]`, `IndoorGraphBuilder.fromLayout` runs for 100 seeds.

## 2. Parsers (tests are the deliverable; no production change)

- [x] 2.1 `Tests/IndooroModelsTests/UUIDNormalizerPropertyTests.swift`: P1 (spellings, idempotence, arbitrary Unicode, wrong lengths, `uuid(from: nil)`).
- [x] 2.2 `Tests/IndooroNavigationTests/RecordingParserPropertyTests.swift`: P2 round trip and unknown/blank/CRLF insertion, P3 fuzz with the 2 s limit (measure with `ContinuousClock` or `Date`, assert after the call returns), nesting bomb, one 1 MB line (3 runs). Generator for all line kinds from `NavigationRecordLine` cases (`grep -n "case " Sources/IndooroNavigation/NavigationReplay.swift` lines 313 to 345).
- [x] 2.3 `Tests/IndooroNavigationTests/RecordingMetadataPropertyTests.swift`: P4 oracle comparison (implement the oracle as plain `Character` checks `"0"..."9"` on `unicodeScalars`, not by calling the production helper), label ranges, `appString`, `deviceModelString`, `osString` format.
- [x] 2.4 `Tests/IndooroModelsTests/LayoutDecodingFuzzTests.swift`: P5 using `TestFixtures.data("Layouts/<name>")` (list `Sources/IndooroTestSupport/Resources/Layouts`) and `store-layout-current.json`; mutate with `JSONSerialization` into a dictionary, change one value, write back, decode.
- [x] 2.5 Run `swift test --filter 'UUIDNormalizerPropertyTests|RecordingParserPropertyTests|RecordingMetadataPropertyTests|LayoutDecodingFuzzTests'` on Linux. Every failure goes through the handling order of design D6 (record, do not fix production code).

## 3. Geometry

- [x] 3.1 `Tests/IndooroModelsTests/PortableSIMDPropertyTests.swift`: G1 for Float and Double using the tolerance helpers of `IndooroNavigationTestKit/AssertClose.swift` only if the Models target may depend on it; otherwise local relative-tolerance helper with the same numbers documented in `TESTING.md`.
- [x] 3.2 `Tests/IndooroNavigationTests/SegmentProjectionPropertyTests.swift`: G2 (`@testable import IndooroNavigation`; build `IndoorGraphEdge` and `IndoorGraph(nodes:edges:)` with two nodes per polyline) and G3 (`nearestNode` against brute force over `graph.nodes`).
- [x] 3.3 `Tests/IndooroNavigationTests/GraphRoutingPropertyTests.swift`: G4 (order independence, compare sorted tuples), G5 (symmetry with `turnPenalty: 0`, triangle inequality over `distances(fromNodeID:)`, route adjacency, penalty monotonicity), G6 (`unreachableShelves` against a flood fill written in the test over `distances(from:)`).
- [x] 3.4 `Tests/IndooroNavigationTests/TourOrderPropertyTests.swift`: G7 on `RandomLayouts` graphs; keep `TourPlannerTests` unchanged.
- [x] 3.5 Run `swift test --filter 'PortableSIMDPropertyTests|SegmentProjectionPropertyTests|GraphRoutingPropertyTests|TourOrderPropertyTests'`; handle failures as in 2.5.

## 4. Filters

- [x] 4.1 `Tests/IndooroNavigationTests/KalmanFilterPropertyTests.swift`: F1 including the characterisation test for NaN and infinite input (assert today's observed behaviour, comment: "documents current behaviour, not a requirement").
- [x] 4.2 `Tests/IndooroNavigationTests/PoseFusionPropertyTests.swift`: F2 using `PoseFusionConfig()` defaults and a randomised config in the ranges of `StabilizedNavigationConfig.swift` lines 43 to 53.
- [x] 4.3 Run `swift test --filter 'KalmanFilterPropertyTests|PoseFusionPropertyTests'`.

## 5. Regression seeds

- [x] 5.1 Create `Tests/IndooroNavigationTests/Resources/property-regressions.json` (`[]` at first) and `Tests/IndooroNavigationTests/PropertyRegressionTests.swift` with the registry of design D7; each property file from groups 2 to 4 registers its closure under its id (P1 to P5, G1 to G7, F1, F2). Tests: unknown id fails, empty file passes, a temporary in-test entry replays exactly one case.
- [x] 5.2 For every failure recorded under 2.5, 3.5, 4.3 add an entry with `status` and `reason`; list the same items in the PR under "Found, not fixed".

## 6. Documentation

- [x] 6.1 `swift/indooro-EinkaeuferFinal/TESTING.md`: section "Property and fuzz tests" with commands (`swift test --filter PropertyTests`, `INDOORO_PROPERTY_ITERATIONS=2000 swift test --filter KalmanFilterPropertyTests`, `INDOORO_PROPERTY_SEED=<seed> swift test --filter <Test>`), the property table (ids P1 to F2), how to add a property, and the boundary to EP-37 (solver and store properties live there).
- [x] 6.2 Keep the change out of `.github/workflows/**`. Record in the PR that the count guard of `swift-linux.yaml` is unchanged and the new executed count.

## 7. Final verification

- [x] 7.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && (set -o pipefail; swift test 2>&1 | tee /tmp/after.log)`; `grep -E "Executed [0-9]+ tests" /tmp/after.log | tail -1` shows the baseline count plus at least 24 and 0 failures.
- [x] 7.2 Run time: `time swift test --skip-build --filter 'PropertyTests|FuzzTests'` below 20 seconds in debug on Linux; otherwise lower the iteration counts of design D5 (not the number of properties) and record the numbers.
- [x] 7.3 Determinism: run `for i in 1 2 3; do swift test --skip-build --filter 'PropertyTests|FuzzTests'; done` and confirm identical results; run the replay diff of task 1.4 once more.
- [x] 7.4 `INDOORO_PROPERTY_ITERATIONS=2000 swift test --skip-build --filter 'PropertyTests|FuzzTests'` once; new failures go through D6.
- [x] 7.5 `git diff --stat origin/eng/integration -- . ':!swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests' ':!swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Package.swift' ':!swift/indooro-EinkaeuferFinal/TESTING.md'` shows only `Sources/IndooroPropertyKit`, `Sources/IndooroNavigationTestKit` and `openspec` files; no file under `Sources/IndooroModels`, `Sources/IndooroNavigation` or `Sources/IndooroUpsell` changed.
- [ ] 7.6 `(Lokal: macOS/Xcode)` `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && INDOORO_CORE_ONLY=1 swift test` and full `swift test` pass; the Apple-only equivalence test in `SIMDShimTests` still passes; root package `cd swift/indooro-EinkaeuferFinal && swift test` unchanged.
- [x] 7.7 `npx -y @fission-ai/openspec@1.3.1 validate add-swift-core-property-and-fuzz-tests --strict`.
