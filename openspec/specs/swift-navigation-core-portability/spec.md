# swift-navigation-core-portability Specification

## Purpose
Defines the portable subset of the Swift package `IndooroKit` that builds and tests on Linux (Swift 6.2, Ubuntu 24.04) without Apple-only frameworks, the `coreOnly` switch in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Package.swift`, the SIMD shim, the deterministic `nearestNode` tie-break, the cross-platform float tolerances and the CI job `.github/workflows/swift-linux.yaml` that gates the set.
## Requirements
### Requirement: Portable navigation targets build without Apple-only frameworks
The SwiftPM targets `IndooroModels`, `IndooroNavigation` and `IndooroUpsell` of `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`, together with `IndooroTestSupport` (fixtures), `IndooroNavigationTestKit` and the test targets `IndooroModelsTests`, `IndooroNavigationTests` and `IndooroUpsellTests`, SHALL compile and pass with the open-source Swift 6.2 toolchain on Ubuntu 24.04. The portable library SHALL include `NavigationRecordLine.parse(jsonl:)`, `NavigationReplay`, `PositioningPipeline`, `BeaconPositionSolver` and `IndoorGraph`. The root package `swift/indooro-EinkaeuferFinal/Package.swift` remains macOS-only. The portable targets SHALL NOT unconditionally import `CoreGraphics`, `os`, `OSLog`, `CryptoKit`, `Combine`, `SwiftUI`, `UIKit`, `CoreLocation`, `CoreMotion` or `CoreBluetooth`, and SHALL import `simd` only inside `#if canImport(simd)`. The Linux manifest (`coreOnly`) SHALL declare only portable targets — the targets above plus `IndooroPropertyKit` and its tests, `IndooroReplay`, `IndooroReplayCLI`, `IndooroDeviceOffsetsCLI`, `IndooroOfflinePackage`, `IndooroUITestReadiness` and their test targets — and no external package dependency.

> **Status 2026-12-12 — PARTLY MET:** the Linux job was green in CI, but local `swift test` in `Packages/IndooroKit` on a Mac with Xcode 27.2 and SwiftPM 6.4.2 fails with 40 failures in `IndooroNetworkingTests` and `IndooroModelsTests`, because `TestFixtures.directory` in `IndooroTestSupport` reads `Bundle.module.bundleURL/Resources`, which that toolchain lays out differently (UNVERIFIED cause; seen in the review run at commit 57ba5533). The Linux run itself was not repeated locally. Tracked: none.

#### Scenario: Linux build of the portable set
- **GIVEN** a Linux host with Swift 6.2 and a clean checkout
- **WHEN** `swift build --build-tests` runs in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`
- **THEN** the build succeeds and `swift package describe` lists no target depending on `IndooroNetworking`, `IndooroPersistence` or `IndooroPositioning`

#### Scenario: Replay parser and core on Linux
- **GIVEN** a synthetic recording and its layout in the portable test suite
- **WHEN** `swift test --filter NavigationReplayTests` runs in `Packages/IndooroKit` on Linux
- **THEN** the tests parse the JSONL and exercise the real pipeline, solver and graph with the portable test fixtures

#### Scenario: Forbidden import reintroduced
- **GIVEN** a pull request adds `import CoreGraphics` to a file of `IndooroNavigation`
- **WHEN** the Linux job runs
- **THEN** the build fails and the pull request check is red

#### Scenario: Apple target set unchanged
- **GIVEN** a macOS host without `INDOORO_CORE_ONLY`
- **WHEN** `swift test` runs in `Packages/IndooroKit`
- **THEN** all ten test targets of the package run and the executed count is not lower than 402

### Requirement: Vector helper functions come from a shim only where the simd module is missing
`IndooroModels` SHALL provide `simd_length`, `simd_length_squared`, `simd_dot` and `simd_normalize` for `SIMD2<Float>` and `SIMD2<Double>` with the labels and results of the Apple `simd` module (`length = sqrt(x*x + y*y)`, `dot = ax*bx + ay*by`, `normalize = v / length(v)`), compiled only under `#if !canImport(simd)`. Where the `simd` module exists (iOS, macOS) the system functions SHALL be used and the shim SHALL NOT be compiled. The shim arithmetic SHALL be reachable on every platform as `PortableSIMD.*` so it can be tested on macOS.

#### Scenario: Equivalence with the system module
- **GIVEN** 10 000 seeded random `SIMD2<Float>` pairs with components in -50...50
- **WHEN** `PortableSIMD.length` and `PortableSIMD.dot` are compared with `simd_length` and `simd_dot` on macOS
- **THEN** every relative difference is below 1e-6

#### Scenario: Zero vector
- **GIVEN** `SIMD2<Float>(0, 0)`
- **WHEN** `PortableSIMD.length` and `PortableSIMD.lengthSquared` are evaluated
- **THEN** both return 0, and `PortableSIMD.normalize` returns NaN components (not a crash)

#### Scenario: Apple build does not compile the shim
- **GIVEN** an Xcode or macOS build
- **WHEN** a call `simd_length(v)` is resolved in `IndooroNavigation`
- **THEN** it resolves to the `simd` module function and no symbol `simd_length` is defined by `IndooroModels`

### Requirement: Nearest graph node selection is deterministic
`IndoorGraph.nearestNode(to:floor:maxDistance:)` SHALL return, among the nodes of the requested floor whose squared distance to the query point differs from the minimum by at most 1e-6, the node with the smallest id. Its result SHALL NOT depend on dictionary iteration order or on the process.

#### Scenario: Point between two free cells
- **GIVEN** a graph with free cells (4,5) and (5,5) and a query point at (5.0, 5.5)
- **WHEN** `nearestNode` is called in ten separate test processes
- **THEN** the node of cell (4,5) is returned every time

#### Scenario: Four equidistant cells
- **GIVEN** a query point at the corner shared by four free cells
- **WHEN** `nearestNode` is called
- **THEN** the cell with the smallest row-major id is returned

#### Scenario: Strictly nearer node wins
- **GIVEN** two candidate nodes whose squared distances differ by more than 1e-6
- **WHEN** `nearestNode` is called
- **THEN** the nearer node is returned regardless of its id

### Requirement: Linux CI job gates the portable package
The repository SHALL contain `.github/workflows/swift-linux.yaml` with a job on `ubuntu-24.04` using the official Swift container `swift:6.2-noble` (or its documented fallback `swift:6.2`). For pull requests to `main`, `pilot/first-store` and `eng/integration` and pushes to `main` that touch `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/**`, `swift/indooro-EinkaeuferFinal/Package.swift` or the workflow file, the job SHALL run in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`: `swift --version`, `swift build --build-tests`, `swift test`, and `swift test --skip-build --filter IndooroNavigationTests` twice more in separate processes. The job SHALL fail when any test fails, when the `Executed N tests` summary is missing, or when N is below 200.

#### Scenario: Failing test
- **GIVEN** a change that breaks `NavigationReplayTests`
- **WHEN** the configured Linux job runs for the pull request
- **THEN** the Linux job fails and names the failing test

#### Scenario: Silent test loss
- **GIVEN** a manifest change that drops `IndooroNavigationTests` from the Linux target set
- **WHEN** the job runs
- **THEN** the executed count is below 200 and the job fails

#### Scenario: Unrelated change
- **GIVEN** a pull request that only changes `admin-ui/`
- **WHEN** CI evaluates path filters
- **THEN** the Linux Swift job does not run

### Requirement: Cross-platform float tolerances are documented and used by baseline tests
`swift/indooro-EinkaeuferFinal/TESTING.md` SHALL state the tolerance policy for numeric comparisons across platforms: exact comparison on the same platform and toolchain, and on different platforms position tolerance, probability tolerance, relative metric tolerance and exact integer counts, each with the value measured on the first full Linux run (starting values 1e-3 m, 1e-4, 1e-3 relative; provisional until measured). Baseline and golden tests SHALL compare floats through the shared `assertClose` helpers of `IndooroNavigationTestKit` and SHALL NOT use exact equality on values computed on another platform.

#### Scenario: Replay determinism stays exact
- **GIVEN** one recording
- **WHEN** it is replayed twice on the same platform
- **THEN** all metrics are exactly equal

#### Scenario: Cross-platform baseline
- **GIVEN** a baseline committed from a macOS run
- **WHEN** the Linux job compares a replay result with it
- **THEN** positions within the documented tolerance and equal integer counts pass, and a deviation above the tolerance fails with the tolerance class in the message

### Requirement: Engine sources and test helpers exist once
The repository SHALL contain one copy of the positioning engine sources (`Packages/IndooroKit/Sources/IndooroPositioning`) and one copy of the synthetic recording test helpers (`IndooroNavigationTestKit`). `swift/indooro-EinkaeuferFinal/Positioning/Engine/` SHALL NOT exist, and the root package SHALL consume `IndooroPositioning` through the package product. No two Swift files under `swift/indooro-EinkaeuferFinal/Tests/` and `Packages/IndooroKit/Tests/` SHALL be byte-identical.

#### Scenario: Duplicate scan
- **GIVEN** the merged change
- **WHEN** `find swift/indooro-EinkaeuferFinal -name '*.swift' -not -path '*/.build/*' -exec shasum {} +` output is grouped by hash
- **THEN** no group of byte-identical test helper files across the two test trees exists

#### Scenario: Root package consumes the package product
- **GIVEN** the root package `swift/indooro-EinkaeuferFinal/Package.swift`
- **WHEN** its dependencies are read
- **THEN** it depends on `IndooroPositioning` through the product of `Packages/IndooroKit` and contains no copy of the engine sources

### Requirement: Navigation core behaviour is unchanged by the port
Apart from the `nearestNode` tie-break, the port SHALL NOT change any result of the pipeline, solver, graph, session core, planner or replay on Apple platforms. All existing tests of `IndooroNavigationTests`, `IndooroModelsTests`, `IndooroUpsellTests`, `IndooroPositioningTests`, the root package and the Xcode test targets SHALL pass without edits to their expectations; only import lines and float assertions converted to `assertClose` MAY change.

#### Scenario: Replay metrics before and after
- **GIVEN** `NavigationReplayTests` scenarios `walkClean`, `wrongAisle`, `dropout`, `rssiOnly` and `determinism`
- **WHEN** they run on macOS before and after the change
- **THEN** every printed `REPLAY` metric line is identical

#### Scenario: App still builds
- **GIVEN** the merged change
- **WHEN** `xcodebuild build` of `MCindooroApp` for the simulator runs
- **THEN** it succeeds without edits to app sources other than imports

