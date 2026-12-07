## Context

Verified state (Packages/IndooroKit, tools-version 6.0, `coreOnly` true on Linux):

- Test targets in the portable set: `IndooroModelsTests` (depends on `IndooroModels`, `IndooroTestSupport`), `IndooroNavigationTests` (depends on `IndooroNavigation`, `IndooroModels`, `IndooroNavigationTestKit`), `IndooroUpsellTests`. `IndooroNavigationTestKit` depends on `IndooroNavigation`, so a Models test cannot import it without pulling in Navigation.
- `SplitMix64` (public, `nextUnit`, `nextGaussian`) is in `Sources/IndooroNavigationTestKit/SeededRandom.swift`. `SIMDShimTests` copies SplitMix64 inline for its Apple-only equivalence test.
- Internal types (`IndoorGraphNode`, `IndoorGraphEdge`, `IndoorEdgeProjection`, `IndoorRoute`, `KalmanFilter`, `PoseFusionService`, `WalkableProjector`) are reached with `@testable import IndooroNavigation`, which the existing test targets already use (`TourPlannerTests`). `IndoorGraph.init(nodes:edges:)` is internal, `IndoorGraphBuilder.fromLayout(gridWidth:gridHeight:elements:)` is public.
- `swift test` on Linux prints `Executed N tests, with 0 failures`; the CI step greps this and requires N >= 200. A crash (trap) ends the process without that line, so a trapping fuzz case fails the job.

## Goals / Non-Goals

Goals: a shared, dependency-free runner with replayable seeds; properties for parsers, geometry and filters that are true statements about today's code; every run deterministic (same seed, same cases, same result on macOS and Linux); a total added run time under 20 seconds in debug on a CI runner.

Non-goals: coverage-guided fuzzing, new production behaviour, fixing found defects, testing solver, store, pipeline or session (EP-37, EP-04, EP-05), Apple-only targets, performance budgets.

## Decisions

### D1 Own runner of about 120 lines, no library

Alternatives: SwiftCheck (last release 2021, pulls in a Swift 5 era codebase, not maintained for Swift 6), swift-testing parameterised tests (the package uses XCTest everywhere and swift-testing needs a newer manifest setup), `swift-property-based` (young, API still moving). A new external dependency also forces `coreOnly` manifests to carry a package and changes `Package.resolved` for all lanes. Chosen: own runner. Licence and pin questions do not arise.

API (Foundation only, no XCTest import, so the kit is safe to link anywhere):

```swift
public struct PropertyFailure: Error, CustomStringConvertible { public let property: String; public let caseIndex: Int; public let seed: UInt64; public let detail: String }
public func forAll(_ name: String, iterations: Int? = nil, baseSeed: UInt64 = 0x1D00_0001,
                   _ body: (inout SplitMix64, _ caseIndex: Int) throws -> String?) rethrows -> PropertyFailure?
```

`body` returns `nil` on success or a failure description. Case `i` uses seed `mix(baseSeed, fnv1a(name), i)` (own FNV-1a and SplitMix step; `String.hashValue` is process-random in Swift and must not be used). The first failing case stops the loop and is returned. `INDOORO_PROPERTY_SEED=<s>` runs only that seed, `INDOORO_PROPERTY_ITERATIONS=<n>` overrides the count (default 200; tests with graph construction pass a smaller `iterations`, see D5). A four-line helper `assertProperty(_:)` that calls `XCTFail("<property> case <i> seed <s>: <detail>", file:, line:)` lives once in `IndooroNavigationTestKit` and once in `Tests/IndooroModelsTests/AssertProperty.swift` (the Models tests do not import the TestKit).

Shrinking: none beyond "generators draw a size first, then content, and the iteration index scales the maximum size from small to large" (case 0 is the smallest input). A failure at a small index is therefore small. Full shrinking is a non-goal.

### D2 `SplitMix64` moves to `IndooroPropertyKit`

`IndooroNavigationTestKit` adds `@_exported import IndooroPropertyKit` in `SeededRandom.swift`, which keeps every existing `import IndooroNavigationTestKit` working (about ten files). `SIMDShimTests` drops its inline copy. Alternative: make `IndooroModelsTests` depend on `IndooroNavigationTestKit` (rejected: Models tests would build Navigation, breaking the layering that EP-01 established). If `@_exported` is rejected by the Swift 6.2 Linux compiler in language mode 5, the fallback is a one-line `typealias SplitMix64 = IndooroPropertyKit.SplitMix64` plus `import IndooroPropertyKit` in the files that need `nextUnit` (task 1.4 decides by compiling).

The sequence of `SplitMix64` must not change: the same file content moves, the existing seeded tests keep their numbers (checked by the unchanged replay lines `grep REPLAY`).

### D3 Properties, with the verified code facts they rest on

Parsers

| Id | Subject | Property |
|---|---|---|
| P1 | `BeaconUUIDNormalizer.normalizedUUIDString` | For a random UUID, each spelling (upper, lower, mixed case, dashes removed, `{}` around, leading and trailing whitespace and newlines) gives the same string, equal to `uuid.uuidString.lowercased()`. Applying the function to its own output returns it unchanged. For random Unicode strings (including 32-hex-digit strings with one non-hex scalar, wrong lengths 31 and 33, full-width digits, empty) the result is `nil` or a string of exactly 36 characters matching `8-4-4-4-12` lowercase hex. `uuid(from: nil)` is `nil`. |
| P2 | `NavigationRecordLine.jsonl` and `parse(jsonl:)` | A generated list of lines (all line kinds of the enum: scan, truth, event, layout, session, sync, step, heading, measurement; times from finite doubles, `x`, `y` as multiples of 0.25 so Float round trip is exact) satisfies `parse(jsonl(lines)) == lines`. Inserting lines with an unknown `type` (and blank lines, CRLF line ends) at random positions leaves the result unchanged. `jsonl` of a line with a non-finite `t` throws or round-trips, never traps. |
| P3 | `parse(jsonl:)` fuzz | For text made by `JSONMutator` from valid output (byte flip, truncation at any byte including inside a UTF-8 sequence, duplicated or swapped lines, token swap of `"type"` values, `\u0000` injection, 600-level array nesting, 1 MB single line): the call returns or throws; it never traps and finishes within a per-case time limit (2 s). |
| P4 | `RecordingMetadata` | `isValidMarker(s)` equals the ASCII oracle `^M[0-9]{1,3}$` and `isValidSyncLabel(s)` equals `^sync-[0-9]{1,4}$` for random strings drawn from an alphabet of `M`, `s`, `y`, `n`, `c`, `-`, ASCII digits, Arabic-Indic digits, full-width digits and whitespace. `markerLabel(n)` is non-nil iff `0...999` and then valid; `syncLabel` likewise with `0...9999`. `appString` has at most 32 characters, only characters of the documented set `[0-9A-Za-z .()_-]`; `deviceModelString` has at most 32 characters, only `[0-9,_A-Za-z]` and a prefix from the fixed list, or exactly `arm64`. |
| P5 | `LayoutData` decoding | From the fixture layouts (`IndooroTestSupport` resources `Layouts/*`, `store-layout-current.json`): mutating one value of a random element (number to string, string to number, null, missing key, huge integers, `identityKey` with 0 to 5 colon parts and random segments) makes `JSONDecoder().decode(LayoutData.self)` throw or return; for a returned element, `uuid` is `nil` or canonical (P1 shape) and `major`/`minor` are `nil` or parsed integers. Never a trap. |

Geometry

| Id | Subject | Property |
|---|---|---|
| G1 | `PortableSIMD` (Float and Double) | `length(v) >= 0`; `length(v)^2` equals `lengthSquared(v)` within relative 1e-5 (Float); `dot` symmetric; `abs(dot(a, b)) <= length(a) * length(b) * (1 + eps)`; `length(k * v) == abs(k) * length(v)` within tolerance; triangle inequality; `length(normalize(v))` equals 1 within 1e-5 for `length(v) > 1e-3`; zero vector gives NaN components in `normalize` (documented in the shim). Tolerances come from `AssertClose.swift` classes, not new numbers. |
| G2 | `IndoorGraph.project(point:onto:)` | For random polylines (2 to 8 points, segments of length above 0.01 because the code skips segments with squared length at most 0.0001) and random points: `projectedPoint` lies on the polyline (distance to the nearest segment below 1e-3); `distanceToPoint` is at most the distance to every polyline vertex plus 1e-3; `0 <= alongEdgeDistance <= edgeLength + 1e-3`; projecting `projectedPoint` again returns the same point within 1e-3 and distance below 1e-3; a point taken from the polyline projects with distance below 1e-3. |
| G3 | `IndoorGraph.nearestNode` | Equals a brute-force scan over `graph.nodes` with the documented rule (smallest squared distance, ties within 1e-6 to the smaller id); `maxDistance` returns `nil` exactly when no node on the floor lies within it. |
| G4 | `IndoorGraphBuilder.fromLayout` | For random layouts (grid 6 to 40, 0 to 60 elements of shelf, wall and entrance type from `RandomLayouts`) the node set, edge set (as sets of id, endpoints, cost) and `shortestRoute` cost between random points are identical for the elements in given order, reversed order and a random permutation. Every edge endpoint is a node id of the graph, edge cost is above 0 and at least the polyline length minus 1e-3. |
| G5 | `shortestRoute`, `distances(fromNodeID:)` | With `turnPenalty: 0`: cost(a, b) equals cost(b, a) within 1e-3; `distances` satisfies the triangle inequality `d(a, c) <= d(a, b) + d(b, c) + 1e-3` for random node triples; the route's `nodeIDs` are pairwise adjacent through `edgeIDs`, the first and last node are the nearest nodes of start and end, `totalCost` is at least the Euclidean distance between those two nodes. With the default penalty cost is at least the zero-penalty cost. |
| G6 | `unreachableShelves(in:from:)` | An element is returned exactly when `shortestRoute(from: entrance, to: center, turnPenalty: 0)` is `nil` (restating the implementation as a check against a separate flood fill over `distances(from:)`: finite distance means reachable); a separate connected-component check over `graph.edges` must give the same set, on layouts that half of the time get a full-width wall line that splits the floor (the earlier "wall ring" variant was ambiguous and is replaced by this split, with a guard test that both outcomes occur; ring behaviour stays characterised in `UnreachableShelfTests`). |
| G7 | `TourPlanner` | `order` returns a permutation of the input ids; calling twice gives the same list; `.listOrder` equals `listOrder`; with obstacles the optimised path length is at most the nearest-neighbour length plus 0.001; unreachable stops are last, in list order. (`TourPlannerTests` already covers open grids over 40 seeds; this widens to generated obstacle layouts and stop counts 0 to 25.) |

Filters

| Id | Subject | Property |
|---|---|---|
| F1 | `KalmanFilter` | For random positive `processNoise` in (0, 1], `measurementNoise` in (0, 10] and a finite input sequence: first output equals first input; every output lies within `[min, max]` of the inputs so far (the update is a convex combination because the gain is in (0, 1) while the uncertainty stays positive); for a constant input the distance to it never increases for every `processNoise` in (0, 1] (the update scales the error by `1 - K` with K in (0, 1)), and it ends below 1e-3 after 400 updates only for `processNoise` >= 0.01 and `measurementNoise` >= 0.1 (checked: for R = 1e-4 and Q = 10 the error after 400 updates from a start 6.0 away is about 0.11, because the gain settles near `sqrt(R / Q)`, so the convergence clause is deliberately narrower than the monotone clause); `reset()` followed by a sequence equals a fresh filter on the same sequence; `isInitialized` is false after `reset`. Characterisation (not a requirement on production behaviour): a NaN input yields NaN once and the next input re-initialises the filter; an infinite input is recorded the same way. |
| F2 | `PoseFusionService` | For finite random solved points, confidences in a range that includes values outside 0...1 and NaN, and increasing timestamps: the returned point is finite; the smoothed point lies on the segment between the previous estimate and the solved point (alpha in [0, 1] with the default config); a non-finite solved point returns the held estimate unchanged (`wasHeld` true) or `nil` before the first point; for `jumpConfirmations` consecutive points that are farther than the gate and within `jumpClusterRadius` of each other the estimate jumps on the last of them and not earlier; `reset(to:)` clears pending jumps. |

Required count: at least 24 new `test...` methods (about 15 property tests, 7 fuzz tests, 2 runner tests), so the CI executed-count guard of 200 holds with margin.

### D4 Random layouts

`RandomLayouts.make(rng:size:)` in `IndooroNavigationTestKit` builds a JSON dictionary (same shape as the fixtures: `gridSize`, `elements` with `type`, `x`, `y`, `width`, `height`, optional `rotation`, ids unique `Int64`), always with exactly one `entrance` element at the bottom edge, and decodes it with `JSONDecoder` into `[LayoutElement]`. `size` limits grid side (6 to 40) and element count; density is a parameter so that both connected and enclosed shelves occur. It uses only `Foundation` and `IndooroModels`.

### D5 Time and determinism

Defaults: 200 iterations for pure math (G1, G3, F1, F2, P1, P4), 60 for graph properties (G2 to G7, each iteration builds a graph on at most 40 x 40 cells), 100 for parser properties, 40 for the large-input fuzz (the 1 MB line case runs 3 times, not per iteration). Tasks 7.x measure the added debug run time on Linux and cut counts, not properties, if it exceeds 20 seconds. Same seed gives the same cases on every platform: generators use `SplitMix64` integers and `nextUnit` only, never `Double.random` or `Set` iteration order; sets are compared as sorted arrays.

### D6 Failures found

A property that fails against current production code is not weakened silently. Order of handling: (1) the generator or the stated property is wrong, fix the test; (2) the code has a genuine defect or an undocumented limit: write the narrowest true statement as the property, add a characterisation test with a comment that names the behaviour, add the failing seed to `property-regressions.json` with `"status": "known"` and a reason, and list it as "Found, not fixed" in the PR. The routine never edits production code under this change.

### D7 Regression seeds

`Tests/IndooroNavigationTests/Resources/property-regressions.json`: `[{ "property": "G2", "seed": 123, "status": "fixed" | "known", "reason": "..." }]`. `PropertyRegressionTests` loads it (`Bundle.module`, already used for `store-layout-with-anchors.json`) and runs each listed property with the stored seed through the property registry (a dictionary from property id to closure, filled by the test files). Properties implemented in `IndooroModelsTests` (`P1`, `G1`, `P5`) are replayed by `ModelsPropertyRegressionTests` from the same file, and an entry may carry `"expect": "pass" | "fail"` (default `pass`: a `known` entry characterises today's behaviour). A listed seed with an unknown property id fails the test. The file starts as an empty array.

## Error cases

- Runner misuse: iterations below 1 or an unparsable env value falls back to the default and prints one line; a negative or zero `INDOORO_PROPERTY_ITERATIONS` is ignored.
- Mutated input that exceeds the time limit counts as a failure (a parser loop would otherwise hang CI up to its 30 minute timeout).
- Platform differences: `Float` rounding differs only through the shim on Linux versus `simd` on Apple; properties use the tolerance classes of `TESTING.md`.

## Risks

- A property may fail on current code (D6). Mitigation: first task group runs the draft properties and records outcomes before the final assertions are written.
- Run time. Mitigation: D5 limits, measured in task 7.
- Lane conflicts on `Package.swift` with EP-05, EP-35, EP-36, EP-37. Mitigation: edit is additive (one target, three test dependencies) and done as one early commit; rebase on `eng/integration` before push.
- `@_exported` (D2) with Swift 6.2 language mode 5 on Linux: compile check is task 1.4.

## Migration

None. No production code, no data, no contract.

## Open questions for the team

1. Raise the executed-test count guard in `.github/workflows/swift-linux.yaml` (now 200; the comment in that step counts Models 43 + Navigation 144 + Upsell 26 = 213 before this change, task 0.3 records the real baseline) after this change merges? It touches lane `ci`.
2. Should a longer run (for example `INDOORO_PROPERTY_ITERATIONS=5000`) become a scheduled job later? Needs a decision on CI minutes; not part of this change.
3. Is a property library (swift-testing based) acceptable later when the manifest moves to swift-testing? Not decided here.
