## Context

Verified on `main` (`61a3ab4d`, code references checked in this worktree). Paths relative to `swift/indooro-EinkaeuferFinal/` unless noted. Evidence: `docs/engineering/audit/01-ios-positioning.md` section 9, re-checked with grep for this change.

### Current state

| Item | Fact |
|---|---|
| Packages | `Packages/IndooroKit/Package.swift` (tools 6.0, platforms iOS 18.5 and macOS 14, targets Models, TestSupport, Navigation, Persistence, Positioning, Upsell, Networking plus six test targets; `IndooroNavigation` and its tests use `swiftLanguageMode(.v5)`). Root `Package.swift` (tools 5.10): `IndooroPilotSupport`, `IndooroNavigationCore` (path `.`, sources `indooroApp/Utilities/{AppLog,AnchorPayload,AccessibilityText,AccessibilityPalette,ArrivalSuggestionDetector}.swift`, `Positioning/Engine`, `Positioning/Compare`), CLI `compare-positioning`. |
| CI | `ios.yaml` job `swift-tests` on `macos-latest` runs `swift test` in the root package and in `Packages/IndooroKit`, then `xcodebuild`. No Linux job. Last audit run (macOS, Swift 6.2.4): IndooroKit 402 tests, 2 skipped, 0 failures (Models 43, Navigation 144, Networking 104, Persistence 33, Positioning 52, Upsell 26); root 144 tests. |
| `simd` | `import simd` in 11 `IndooroNavigation` files (`MotionTracker, LayoutGraphSnapshot, BeaconMeasurementStore, PoseFusionService, TourPlanner, WalkableProjector, NavigationSessionCore, NavigationReplay, PositioningPipeline, IndoorGraph, BeaconPositionSolver`), 5 `IndooroPositioning` files (`HeadingFusion, SnapshotTickAdapter, PositionSnapshot, BeaconCatalog, PositioningEngine`), 23 IndooroKit test files, 5 root test files, root `AnchorPayload.swift`, `ArrivalSuggestionDetector.swift`, `Compare/{PositioningComparison,PositioningComparisonOutput,PositioningComparisonResult,ComparisonPaths}.swift`, `Engine/*`. Functions used (grep): only `simd_length`, `simd_length_squared`, `simd_dot`, `simd_normalize`; no `simd_float2`, `SIMD3`, matrices. Argument types: `SIMD2<Float>` everywhere, `SIMD2<Double>` in `RotatedRectGeometry` (`simd_length`, `simd_dot` on Double vectors) and `Positioning/Compare`. `SIMD3<Float>` appears only in `indooroApp/AR/ARAlignmentService.swift` (app target, not affected). |
| `CoreGraphics` | `import CoreGraphics` in `LayoutGraphSnapshot, NavigationReplay, PositioningPipeline, IndoorGraph, BeaconPositionSolver` and `IndooroModels/ShoppingModels.swift`. Types used: `CGRect` (7x), `CGPoint` (3x), `CGFloat` (2x). |
| `os`/`OSLog` | `IndooroPersistence/PersistenceLog.swift`, `LayoutCacheStore.swift`; `IndooroNetworking/APIClient.swift`; root `indooroApp/Utilities/AppLog.swift`. All use `os.Logger` with `privacy:` interpolation. None in Models, Navigation, Upsell. |
| `CryptoKit` | only `Positioning/Compare/PositioningComparison.swift` (`SHA256.hash`). |
| `Combine` | only root `IndooroPilotSupport` source `indooroApp/Managers/StudySessionStore.swift` (`ObservableObject`, `@Published`). |
| `URLSession` | `IndooroNetworking` (`APIClient`, `APIEnvironment`), root `AppEnvironment.swift`, `PilotNetworking`. Needs `FoundationNetworking` on Linux. |
| Apple radio frameworks | `CoreLocation`, `CoreMotion`, `CoreBluetooth` only in three `IndooroPositioning` files, already inside `#if os(iOS)`. |
| `nearestNode` | `IndoorGraph.swift:107`: loops `nodesByID.values`, keeps the first node with strictly smaller distance. Equal distances are resolved by per-process hash order (audit D13). `nearestProjection` already breaks ties by smaller edge id. |
| Duplicates | `Positioning/Engine/` (11 files + `MainCompat.swift`) copies `IndooroPositioning` modulo `public`; `Tests/IndooroNavigationCoreTests/{SyntheticRecording,SyntheticWalk,SeededRandom,TestLayouts}.swift` are byte-identical to the files in `Packages/IndooroKit/Tests/IndooroNavigationTests/` (`cmp` verified). Root tests using them: `ArrivalSuggestionDetectorTests`, `ShelfMatchingTests`. |
| Test support coupling | `IndooroTestSupport` depends on `IndooroPositioning` only because of `FakePositioning.swift` and `TestClock.swift` (both `import IndooroPositioning`); `TestFixtures.swift` and the JSON resources need nothing. `IndooroModelsTests`, `IndooroNetworkingTests` use `TestFixtures`; `IndooroPositioningTests` use the fakes. |

### Constraints

- macOS behaviour must not change: same test counts, same results. The shim is therefore never compiled on Apple platforms.
- `swift test` on Linux links all test targets of the manifest into one bundle, so targets that cannot build on Linux must not be in the Linux manifest at all (a `--filter` does not avoid compiling them).
- `Dictionary` iteration order is randomised per process on Linux as on macOS.

## Goals / Non-Goals

Goals:
- `IndooroModels`, `IndooroNavigation`, `IndooroUpsell` and their tests build and pass with the open-source Swift 6.2 toolchain on Ubuntu 24.04, verified locally and by the Linux workflow when it is available.
- Zero behaviour change on Apple platforms; one deliberate, tested change: deterministic `nearestNode` tie-break.
- One copy of the engine sources and of the test helpers.
- A written float tolerance policy that EP-05 (golden traces) and EP-09 (benchmark baseline) reuse.

Non-Goals:
- Linux for `IndooroNetworking`, `IndooroPersistence`, `IndooroPositioning`, the root package, the app. Their blockers are listed under Decision 6; a follow-up change may take them.
- Any change to positioning maths, thresholds, config values or the recording format.
- Replacing `Foundation` APIs by Linux-specific ones, adding third-party dependencies, or Swift 6 language mode migration (Nav stays `.v5`).

## Decisions

### D1 (AD-7) `simd` shim in `IndooroModels`

File `Sources/IndooroModels/SIMDShim.swift`. Two layers so the maths can be tested on macOS:

```swift
// Always compiled, internal-by-default API used by tests and by the shim below.
public enum PortableSIMD {
    public static func lengthSquared(_ v: SIMD2<Float>) -> Float { v.x * v.x + v.y * v.y }
    public static func length(_ v: SIMD2<Float>) -> Float { lengthSquared(v).squareRoot() }
    public static func dot(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { a.x * b.x + a.y * b.y }
    public static func normalize(_ v: SIMD2<Float>) -> SIMD2<Float> { v / length(v) }
    // same four for SIMD2<Double>
}
#if !canImport(simd)
public func simd_length(_ v: SIMD2<Float>) -> Float { PortableSIMD.length(v) }
// simd_length_squared, simd_dot, simd_normalize likewise, plus the SIMD2<Double> overloads
#endif
```

Rules: the global functions keep the exact names and labels so no call site changes; `normalize` of a zero vector returns NaN components like `simd_normalize` (division of zero by zero); callers already guard zero length (verified at the one `simd_normalize` call in `Nav`). Every file that currently has `import simd` gets

```swift
#if canImport(simd)
import simd
#endif
```

and, where `IndooroModels` is not yet imported (7 of 18 `IndooroNavigationTests` files listed by `grep -L "import IndooroModels"`), `import IndooroModels`. Files inside `IndooroNavigation` and `IndooroPositioning` already import it or `@testable import IndooroNavigation` which re-exports nothing, so add `import IndooroModels` explicitly where the Linux compile reports a missing symbol. On Apple platforms the added import is harmless.

Alternatives rejected: (a) a generic `Vec2` type replacing `SIMD2<Float>` (touches every signature, risks numeric drift); (b) `swift-numerics` (new dependency, no 2D vector); (c) shim in `IndooroNavigation` (the Positioning targets and tests would need a second copy).

Numeric note: Apple's `simd_length` may use a differently rounded sequence. On macOS the shim is not used, so Apple results stay bit-identical. A test compares `PortableSIMD.length` with `simd_length` on 10 000 seeded random vectors (relative difference below 1e-6) so the shim is proven equivalent on the platform where both exist.

### D2 `CoreGraphics` becomes `Foundation`

swift-corelibs-foundation exports `CGFloat`, `CGPoint`, `CGSize`, `CGRect` (including `minX`, `maxX`, `contains`). The six files replace `import CoreGraphics` by `import Foundation` (most already import it). `CGPoint.init(_ vector: SIMD2<Float>)` in `IndoorGraph.swift:694` stays. If the Linux compile shows a missing CG member, add the smallest local extension in `IndooroModels/SIMDShim.swift`'s neighbour file `PortableGeometry.swift` guarded by `#if !canImport(CoreGraphics)`; do not introduce a custom rect type.

### D3 Manifest: portable target set on Linux

`Packages/IndooroKit/Package.swift` computes

```swift
import Foundation
let coreOnly: Bool = {
    #if os(Linux)
    return true
    #else
    return Context.environment["INDOORO_CORE_ONLY"] == "1"
    #endif
}()
```

When `coreOnly` is true the manifest declares: dependencies `[]`; products `IndooroModels`, `IndooroNavigation`, `IndooroUpsell` and the test-only library product `IndooroNavigationTestKit`; targets `IndooroModels`, `IndooroTestSupport` (fixtures only), `IndooroNavigationTestKit`, `IndooroNavigation`, `IndooroUpsell` and the test targets `IndooroModelsTests`, `IndooroNavigationTests`, `IndooroUpsellTests`. Otherwise the full current manifest plus the new targets. Implementation detail: build the `targets` and `products` arrays in two `let` blocks and concatenate; the Apple list stays textually identical to today except the changes below. `INDOORO_CORE_ONLY=1 swift test` on a Mac reproduces the Linux target set. Pinned `Package.resolved` keeps its entries; SwiftPM drops unused pins in a core-only run, so CI passes `--force-resolved-versions` only on Apple jobs and Linux runs without it, and the Linux job does not commit `Package.resolved` changes.

Test support split (no behaviour change for existing tests):
- `IndooroTestSupport`: keeps `TestFixtures.swift` and `Resources/`; dependency on `IndooroPositioning` removed.
- New `IndooroPositioningTestSupport` (Apple-only): `FakePositioning.swift`, `TestClock.swift`; depends on `IndooroPositioning`. `IndooroPositioningTests` and the root tests that use `FakeBeaconRadio`/`TestClock` switch their dependency and `import`.
- New `IndooroNavigationTestKit`: the four helper files (`SeededRandom`, `SyntheticWalk`, `SyntheticRecording`, `TestLayouts`) moved from `Tests/IndooroNavigationTests` with `public` where used across modules, plus the resource `layout-demosupermarkt.json` (`Bundle.module`, `.copy("Resources")`). It uses regular `import IndooroNavigation` so it builds with or without testability. The root tests consume its library product. The app does not link it. `IndooroNavigationTests` and root `IndooroNavigationCoreTests` depend on it. `store-layout-with-anchors.json` stays in `IndooroNavigationTests/Resources` (only `AnchorLayoutTests` uses it).

Keep code that needs internal Navigation APIs in the original test target and share the portable fixture generation using public types. Record any such split in this design.

The Linux set includes the JSONL parser `NavigationRecordLine.parse(jsonl:)`, the `NavigationReplay` runner, `PositioningPipeline`, `BeaconPositionSolver`, `IndoorGraph` and shared test fixtures. `add-positioning-strategy-interface` adds the `indooro-replay` executable to this IndooroKit manifest and adds a Linux CLI smoke test before benchmark adoption. The full root package and its existing `compare-positioning` executable remain macOS-only. If any replay dependency in the portable set imports `CryptoKit`, `Combine`, `os` or `OSLog`, port its required behaviour or guard the Apple-specific branch and verify the Linux implementation.

### D4 Linux CI job

New workflow `.github/workflows/swift-linux.yaml`, name "Swift core (Linux)":

```yaml
on:
  pull_request:
    branches: [ "main", "pilot/first-store", "eng/integration" ]
    paths: [ 'swift/indooro-EinkaeuferFinal/Packages/IndooroKit/**', 'swift/indooro-EinkaeuferFinal/Package.swift', '.github/workflows/swift-linux.yaml' ]
  push:
    branches: [ "main" ]
    paths: [ same ]
jobs:
  swift-core-linux:
    runs-on: ubuntu-24.04
    container: swift:6.2-noble
    timeout-minutes: 30
    steps: checkout, cache .build, swift --version, build, test
```

Exact commands (working directory `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`):

```text
swift --version
swift build --build-tests
(set -o pipefail; swift test 2>&1 | tee /tmp/swift-test.log)
grep -E "Executed [0-9]+ tests, with [0-9]+ tests? skipped and 0 failures" /tmp/swift-test.log
for run in 1 2; do swift test --skip-build --filter IndooroNavigationTests; done
```

The last step fails the job if the summary line is missing, and a small awk guard fails if fewer than 200 tests ran (provisional lower bound; macOS counts for the portable targets are Models 43 + Navigation 144 + Upsell 26 = 213). The job is not draft-gated (Linux minutes are cheap). Tag availability of `swift:6.2-noble` on Docker Hub is checked in task 0.3 where Docker is available; the fallback is `swift:6.2`. The root package is not built on Linux in this change; `ios.yaml` keeps running it on macOS. `ios.yaml` line 51-53 comment is rewritten ("IndooroKit portable targets also run on Linux, see swift-linux.yaml; the root package still needs Apple frameworks").

### D5 Float tolerance policy (documented in `TESTING.md`)

1. Same platform and toolchain: replay and golden comparisons are exact (Float bit patterns or `==`). Determinism tests (replay twice) stay exact on every platform.
2. Across platforms: committed baselines are generated on macOS. Positions compare with absolute tolerance 1e-3 m, confidence/probabilities 1e-4, derived metrics (means, percentiles) 1e-3 relative, integer counts (reroutes, jumps, toggles) exactly. These starting values are provisional: task 6.2 runs the full suite on Linux, records the largest observed deviation per class in `TESTING.md` and sets each tolerance to ten times that value but not below 1e-6.
3. Tests that assert thresholds (`XCTAssertLessThan(p95, 3)`) are unchanged.
4. A test helper `assertClose(_:_:accuracy:)` family in `IndooroNavigationTestKit` is the only way new baseline tests compare floats; EP-05 and EP-09 use it.

### D6 Blockers deliberately left, with reason

| Blocker | Where | Why not here |
|---|---|---|
| `os.Logger` with `privacy:` interpolation | `IndooroPersistence`, `IndooroNetworking/APIClient.swift`, root `AppLog.swift` | needs a logger abstraction, not a guard; targets are outside the Linux set |
| `URLSession` without `FoundationNetworking` | `IndooroNetworking`, root `AppEnvironment`, `PilotNetworking` | outside the Linux set |
| OpenAPI generator plugin | `IndooroNetworking` | works on Linux in principle, unverified, large dependency graph |
| `CryptoKit.SHA256` | `Positioning/Compare/PositioningComparison.swift` | the current root comparison stays macOS-only. EP-05 uses portable SHA-256 in `indooro-replay` |
| `Combine` | `StudySessionStore.swift` | app code in a root target, no Linux consumer |
| CoreLocation/CoreMotion/CoreBluetooth | three `IndooroPositioning` files | already behind `#if os(iOS)`; stay there |

`IndooroPositioning` is only guarded for `simd` (`#if canImport(simd)`), so it is ready for a later Linux port but is not built on Linux. This narrows the backlog wording "platform-neutral part of IndooroPositioning": that part depends on `IndooroNetworking` and `IndooroPersistence` through `StoreDetectionService` and `LayoutRepository`, so it cannot be separated without moving those files (open question 1).

### D7 Deterministic `nearestNode`

In the loop, a node replaces the current best when `distanceSq < bestDistanceSq - 1e-6` or, when `abs(distanceSq - bestDistanceSq) <= 1e-6` and `node.id < best.id`. The tolerance absorbs 1-ulp differences between the shim and `simd` on Linux. Node ids are `y * gridWidth + x`, so the result for a point equidistant to two free cells is the cell with the smaller row-major index. `nodes`/`edges` accessors that return unordered arrays are not changed; a task checks callers (`grep "\.nodes"`) and sorts by id where order could influence a result.

### D8 Delete the engine copy

Remove `Positioning/Engine/` and its entry in the root `Package.swift` `sources`; add the product dependency `IndooroPositioning` (and `IndooroNavigation`, `IndooroModels` already present) to `IndooroNavigationCore`. In `Positioning/Compare/*` add `import IndooroPositioning` where `PositioningEngine`, `BeaconRadio`, `BeaconCatalog`, `LayoutGraphSnapshot` and friends are used. The package types are `public`, so no other edit is expected; where an `internal` member is used, widen it minimally in the package. `MainCompat.swift` is dropped (its two additions already exist in `Nav`). `Positioning/README.md` is rewritten (Engine section removed, provenance section deleted). Duplicate test helpers in `Tests/IndooroNavigationCoreTests` are deleted in favour of `IndooroNavigationTestKit` (D3).

## Risks / Trade-offs

- Unknown Linux compile errors: nothing was compiled on Linux yet. Mitigation: task 1 runs the experiment first and records the real error list; tasks 3-5 are written for the known blockers and may be extended in the same change.
- Foundation differences: `String(format:)`, `JSONEncoder` key sorting and Double/Float number printing can differ in the last digit (replay tests that compare serialised text, e.g. `FieldExportTests`, `RecordingMetadataTests`). Mitigation: first Linux run lists them; compare decoded values instead of strings where needed; never change production encoding.
- Hash-order dependent code besides `nearestNode`: only `nearestProjection` (already tie-broken), `BeaconMeasurementStore` loops (`filters.values`, `expireStaleMeasurements`), and `Set<GridPoint>` building. Task 4.4 reviews each for order dependence; the Linux run (random hash seed per process) plus `swift test` repeated 3 times in CI surfaces flakiness.
- Wall-clock performance tests (`TourPlanningPerformanceTests`, budget 16 ms x 3 x 10 in Debug) may flake on a shared runner. Mitigation: measure on Linux in task 6.2; if the median exceeds 50 percent of the limit, widen only the `ciTolerance` constant with a comment.
- `INDOORO_CORE_ONLY` code path in the manifest is a second configuration to keep green: the macOS PR job builds it too (task 7.2).
- Keep the shared test product buildable in Release with ordinary imports. Leave helpers requiring internal APIs in the original test target (D3).

## Migration Plan

1. Record PR #226 state and branch `eng/port-navigation-core-to-linux` from `eng/integration`. Target `eng/integration` with the PR and implement against that base even while #226 is open. Shared paths with #226 (relative to `swift/indooro-EinkaeuferFinal/`): `Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift`, `Positioning/Compare/ComparisonPaths.swift` and `Positioning/Compare/PositioningComparisonOutput.swift`. Record the overlaps in the PR description.
2. Add the Linux workflow and run its commands locally for the work PR. The workflow takes effect when a human brings the integration branch to `main`.
3. Rollback: revert the PR. Apple builds are unaffected by the manifest conditional and the shim, so a partial rollback (delete the workflow) is safe at any time.

## Test Strategy

- Linux cloud session (class 2, work happens here): `swift build --build-tests` and `swift test` in `Packages/IndooroKit` (core-only manifest is automatic); `INDOORO_CORE_ONLY` unnecessary. New tests: `SIMDShimTests` (equivalence on macOS, exact values on Linux), `NearestNodeTieBreakTests` (points equidistant to two, three and four free cells must return the smallest node id; the CI job runs `swift test` three times in separate processes, so the per-process hash seed differs), manifest smoke (CI job itself).
- macOS (`(Lokal: macOS/Xcode)`): full `swift test` in `Packages/IndooroKit` (expected 402 plus new tests, 2 skipped) and in the root package (expected 144 minus deleted duplicate helper files, which contain no tests), `INDOORO_CORE_ONLY=1 swift test`, `xcodebuild build` of the app to prove the Xcode project still links the packages. The work PR records these local results.
- Devices: none needed.

## Definition of Done

- The local Linux workflow commands pass and report at least 213 executed tests and 0 failures.
- The local checks in task 9.2 pass. The IndooroKit test count on macOS is the old 402 plus only the new tests; no existing test changed except import lines and `assertClose` conversions listed in the PR description.
- `grep -rn "^import simd" Packages/IndooroKit/Sources Packages/IndooroKit/Tests` returns only lines preceded by `#if canImport(simd)`; `grep -rn "import CoreGraphics" Packages/IndooroKit/Sources/IndooroModels Packages/IndooroKit/Sources/IndooroNavigation` returns nothing.
- `Positioning/Engine/` and the four duplicate helper files are gone; `cmp`-style duplicate check finds no byte-identical Swift file pair in `Packages/` vs `Tests/`.
- `TESTING.md` contains the commands, the Linux target list and the tolerance policy with measured numbers.
- `npx -y @fission-ai/openspec@1.3.1 validate port-navigation-core-to-linux --strict` passes.

## Open Questions

1. Should a follow-up change move `StoreDetectionService` and `LayoutRepository` out of `IndooroPositioning` so that `PositioningEngine` and `SnapshotTickAdapter` can build on Linux? Not needed by EP-05/06 (the strategy protocol lives in `IndooroNavigation`) but needed if the shadow engine is kept.
2. Branch protection: is `Swift core (Linux)` made a required check? (Mensch: repository owner.)
3. Is `swift:6.2-noble` the desired pin or should CI follow the Xcode toolchain on the macOS runner (6.2.x today)? Provisional: 6.2.

## Implementation notes (recorded during the port)

- Linux baseline (task 1): the only compile error of the unchanged base in the portable set is `no such module 'CoreGraphics'` (`ShoppingModels.swift`, then the five Navigation files); `simd` follows once CoreGraphics is gone. After the shim and the import changes no further Linux compile error appeared in Models, Navigation, Upsell or their tests, so no task 3.x was extended. A plain `swift build` of the unchanged manifest on Linux additionally fails at dependency resolution (OpenAPI packages), which the core-only manifest removes.
- `IndooroNavigationTestKit` split (D3 "internal APIs stay in the test target"): `SyntheticWalk.beaconMeasurements(...)` returns `BeaconAnchorMeasurement`, whose initializer is internal, so it lives as an extension in `IndooroNavigationTests/SyntheticWalk+BeaconMeasurements.swift`. The rest of the four helper files moved to the kit with `public` members and a public `SyntheticWalk.init`.
- `assertReplayMetricsClose` takes a public value type `ReplayMetricValues` (the kit cannot see the internal `ReplayMetrics`); `replayMetricDeviations` is the non-asserting form used by the unit tests because `XCTExpectFailure` does not exist in swift-corelibs-xctest.
- `PositioningEngine.ingest(_ sample: BeaconSample)` and `runTick()` became `public` because the comparison code in the root package no longer sees a copy of the engine in its own module (D8, "widen it minimally"). Unverified on macOS (Lokal).
- Hash-order review (task 4.4): see the PR description.
