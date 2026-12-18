# swift-core-property-testing Specification

## Purpose
Defines the deterministic, seed-replayable property and fuzz tests of the Swift navigation core and their runner. Implemented by the dependency-free target `IndooroPropertyKit` (`SplitMix64`, `forAll`, `JSONMutator`) and the `*PropertyTests`, `LayoutDecodingFuzzTests` and `PropertyRegressionTests` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests`.
## Requirements
### Requirement: Property runner is deterministic and replayable
The package `IndooroKit` SHALL provide a dependency-free test target `IndooroPropertyKit` that is not a product of the package and does not import XCTest. It SHALL provide the generator `SplitMix64` with the same output sequence as the generator that existed in `IndooroNavigationTestKit` before this change, and a function `forAll` that derives one seed per case from a fixed base seed, the property name and the case index, runs the property for `INDOORO_PROPERTY_ITERATIONS` cases (default 200) and returns the first failure with property name, case index and seed. When `INDOORO_PROPERTY_SEED` is set, it SHALL run exactly that seed. It SHALL NOT use `Double.random`, `Int.random`, `String.hashValue`, the system clock or dictionary and set iteration order to draw or order cases.

#### Scenario: Same seed gives the same cases
- **GIVEN** a property that records the first drawn `UInt64` of every case
- **WHEN** `forAll` runs twice with the same name and base seed
- **THEN** both runs record the same sequence of values

#### Scenario: Failure names the seed
- **GIVEN** a property that fails on every case with index 7 or higher
- **WHEN** it runs with the default 200 iterations
- **THEN** the returned failure has `caseIndex` 7, the seed of case 7 and the detail text of the property, and no later case runs

#### Scenario: Replay of one seed
- **GIVEN** the seed from a failure and `INDOORO_PROPERTY_SEED` set to it
- **WHEN** the same property runs
- **THEN** exactly one case runs and it draws the same values as the failing case

#### Scenario: Existing seeded tests keep their numbers
- **GIVEN** the seeded tests that used `SplitMix64` before the move
- **WHEN** `swift test` runs on Linux after the move
- **THEN** all of them pass without edits to their expected values

### Requirement: Parsers of untrusted text never trap and round-trip valid input
The test suite of `IndooroModels` and `IndooroNavigation` SHALL contain property tests stating that (a) every spelling of a UUID accepted by `BeaconUUIDNormalizer` normalises to the same lowercase canonical string, normalisation is idempotent and arbitrary text yields `nil` or a canonical string; (b) `NavigationRecordLine.parse(jsonl:)` returns the original lines for text produced by `NavigationRecordLine.jsonl(_:)`, ignores lines with an unknown `type` and blank lines, and for mutated text returns or throws within 2 seconds without terminating the process; (c) `RecordingMetadata.isValidMarker` and `isValidSyncLabel` agree with an ASCII-only oracle for random strings including non-ASCII digits, and `appString` and `deviceModelString` respect their documented character sets and 32 character limit; (d) decoding `LayoutData` from randomly mutated fixture JSON returns or throws and returns only canonical beacon UUIDs.

#### Scenario: UUID spellings
- **GIVEN** a random UUID written in upper case, without dashes, in braces and with surrounding whitespace
- **WHEN** each spelling is normalised
- **THEN** all results equal the lowercase canonical form of the UUID

#### Scenario: Non-ASCII digits are not markers
- **GIVEN** the strings `M١٢` (Arabic-Indic digits) and `M12`
- **WHEN** `isValidMarker` is evaluated
- **THEN** the first is invalid and the second valid, as the ASCII oracle says

#### Scenario: Round trip with unknown lines
- **GIVEN** a generated recording and the same recording with extra lines `{"type":"future","v":1}`, blank lines and CRLF line ends inserted at random positions
- **WHEN** both are parsed
- **THEN** the parsed lines are equal to the original lines

#### Scenario: Truncated and corrupted recording
- **GIVEN** valid recording text cut at a random byte, with a random byte flipped, and with a 600 level nested array line
- **WHEN** `parse(jsonl:)` runs
- **THEN** it returns lines or throws an error and the test process continues

#### Scenario: Hostile identity key
- **GIVEN** a fixture layout whose beacon `identityKey` is replaced by random text with 0 to 5 colon separated parts
- **WHEN** the layout is decoded
- **THEN** decoding throws or the element has a `nil` or canonical `uuid` and `nil` or integer `major` and `minor`

### Requirement: Geometry and routing invariants hold for generated input
The test suite SHALL contain property tests stating that (a) `PortableSIMD` satisfies non-negative length, Cauchy-Schwarz, scaling, triangle inequality and unit length after `normalize` within the documented tolerance classes; (b) `IndoorGraph.project(point:onto:)` returns a point on the polyline, no farther from the query than any polyline vertex, with `alongEdgeDistance` between 0 and `edgeLength`, and is idempotent; (c) `IndoorGraph.nearestNode` equals a brute-force scan with the smaller node id winning ties; (d) the graph built by `IndoorGraphBuilder.fromLayout` and route costs on it do not depend on the order of `elements`; (e) with turn penalty 0, route cost is symmetric and `distances(fromNodeID:)` satisfies the triangle inequality; (f) `unreachableShelves` returns exactly the elements without a route from the entrance; (g) `TourPlanner.order` returns a permutation, is deterministic and is never longer than nearest neighbour.

#### Scenario: Projection never beats a vertex
- **GIVEN** a random polyline with 2 to 8 points and a random query point
- **WHEN** the point is projected onto the edge
- **THEN** `distanceToPoint` is at most the distance to every vertex plus 0.001

#### Scenario: Element order does not matter
- **GIVEN** a generated layout and the same layout with `elements` reversed and randomly permuted
- **WHEN** the graphs are built and the same start and end point are routed
- **THEN** node sets, edge sets and route cost are equal

#### Scenario: Symmetric route cost
- **GIVEN** a generated layout and two random points
- **WHEN** `shortestRoute` runs in both directions with turn penalty 0
- **THEN** both costs are `nil`, or both exist and differ by at most 0.001

#### Scenario: Tour on a layout with obstacles
- **GIVEN** a generated layout with obstacles and 0 to 25 random stops
- **WHEN** `TourPlanner.order` runs in mode `optimized`
- **THEN** the result contains every stop id once, equals a second call, and its path length is at most the nearest-neighbour length plus 0.001

### Requirement: Filter invariants hold for generated input
The test suite SHALL contain property tests stating that `KalmanFilter` returns its first input unchanged, keeps every output inside the minimum and maximum of the inputs seen so far for any noise parameters in the documented ranges, never moves away from a constant input (and ends within 0.001 of it after 400 updates when `processNoise` is at least 0.01 and `measurementNoise` at least 0.1), and behaves like a new filter after `reset()`; and that `PoseFusionService.update` returns finite points for finite input, smooths along the segment between the previous estimate and the solved point, ignores non-finite solved points, and jumps only after `jumpConfirmations` clustered gated points. Behaviour for non-finite input to `KalmanFilter` SHALL be recorded by a characterisation test that does not require production changes.

#### Scenario: Output stays within the input range
- **GIVEN** random noise parameters and a random finite input sequence
- **WHEN** each value is filtered
- **THEN** every output lies between the smallest and the largest input so far

#### Scenario: Constant input converges
- **GIVEN** a filter initialised with 10.0 and then fed the constant 4.0 for 400 updates
- **WHEN** the outputs are compared with 4.0
- **THEN** the distance never increases and the last output is within 0.001 of 4.0

#### Scenario: Jump needs confirmations
- **GIVEN** a `PoseFusionService` with an estimate and a solved point beyond the jump gate
- **WHEN** the same far point is delivered `jumpConfirmations - 1` times and then once more
- **THEN** the first `jumpConfirmations - 1` results are held and the last result is the far point

### Requirement: Found failures are recorded, not hidden
When a property fails against production code that this change does not modify, the test suite SHALL either state the narrowest true property together with a characterisation test and a `known` entry with reason in `property-regressions.json`, or fix the test. The file `property-regressions.json` SHALL be replayed by `PropertyRegressionTests` on every run, and an entry with an unknown property id SHALL fail that test.

#### Scenario: Known seed is replayed
- **GIVEN** an entry with property `G2`, a seed and status `known`
- **WHEN** `PropertyRegressionTests` runs
- **THEN** property G2 runs once with that seed and its documented outcome is asserted

#### Scenario: Unknown property id
- **GIVEN** an entry whose property id is not registered
- **WHEN** `PropertyRegressionTests` runs
- **THEN** the test fails and names the id

### Requirement: Property and fuzz tests are portable, bounded and need no new dependency
All tests of this capability SHALL build and pass with `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` on Linux (`swift:6.2-noble`) and on macOS with `INDOORO_CORE_ONLY=1`, SHALL add at least 24 executed tests, SHALL add no external package dependency, and SHALL add less than 20 seconds to the debug run time of the Linux job with default iteration counts.

#### Scenario: Core-only manifest has no external package
- **WHEN** `swift package describe --type json` runs with `coreOnly` active
- **THEN** the targets include `IndooroPropertyKit` and the package has no external dependency

#### Scenario: Count guard
- **WHEN** the Linux CI job runs the full suite
- **THEN** the executed test count is at least the count recorded before this change plus 24 and 0 tests fail

