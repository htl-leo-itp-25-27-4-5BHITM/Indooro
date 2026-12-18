## Why

The whole positioning and navigation core of the iOS app (pipeline, solver, graph, A*, session core, tour planner, replay) is pure Swift logic, but no SwiftPM target builds on Linux today. `ios.yaml` runs every Swift test on `macos-latest` only, and its own comment names the reason: "IndooroKit und IndooroNavigationCore importieren simd, CoreGraphics, CryptoKit und Combine ohne #if-Schutz". Consequences (audit `docs/engineering/audit/01-ios-positioning.md` sections 9.2 and 9.3, `04-tests-ci-openspec.md` section 3):

- Cloud coding sessions run on Linux and cannot compile or test any of the positioning code, so every follow-up change of the program (EP-04 defect fixes, EP-05 strategy interface, EP-06 grid Bayes estimator, EP-09 benchmark harness) would be written blind.
- The benchmark harness (AD-6, AD-7) must replay recordings through the real Swift estimators on Linux CI runners.
- Verified blockers (grep, current `main`): `import simd` in 11 files of `IndooroNavigation`, 5 of `IndooroPositioning`, 23 test files of `IndooroKit` and 5 of the root package; `import CoreGraphics` in 5 files of `IndooroNavigation` and 1 of `IndooroModels` (`ShoppingModels.swift`); `import os`/`OSLog` in `IndooroPersistence` (2 files), `IndooroNetworking` (`APIClient.swift`) and root `AppLog.swift`; `import CryptoKit` in `Positioning/Compare/PositioningComparison.swift`; `import Combine` in `StudySessionStore.swift`.
- `IndoorGraph.nearestNode` iterates a `Dictionary` and resolves equal distances by hash order, so route start and target cells can differ between runs (audit D13). Linux CI would make that flakiness visible.
- `Positioning/Engine` is a verbatim copy of `IndooroPositioning` (10 files plus `LayoutGraphSnapshot`) whose README asks for deletion once `postpilot/ios-architecture` is merged (it is, `81477afa`); four test helper files are duplicated byte-identically between `Tests/IndooroNavigationCoreTests/` and `Packages/IndooroKit/Tests/IndooroNavigationTests/`.

## What Changes

- Replace the four `simd` free functions in use (`simd_length`, `simd_length_squared`, `simd_dot`, `simd_normalize`) by a shim in `IndooroModels` that is compiled only where the `simd` module does not exist; `SIMD2<Float>` itself comes from the Swift standard library. Apple builds keep using the system module unchanged.
- Replace `import CoreGraphics` by `import Foundation` in `IndooroModels` and `IndooroNavigation` (swift-corelibs-foundation provides `CGPoint`, `CGRect`, `CGFloat`).
- On Linux the `IndooroKit` manifest declares only the portable target set (Models, Navigation, Upsell, their tests and test support); Networking, Persistence and Positioning stay Apple-only (`os`/`OSLog`, `URLSession`, CoreLocation, OpenAPI generator plugin). Split `IndooroTestSupport` so fixtures no longer depend on `IndooroPositioning`.
- The Linux set includes the JSONL parser `NavigationRecordLine.parse(jsonl:)`, the `NavigationReplay` runner, `PositioningPipeline`, `BeaconPositionSolver`, `IndoorGraph` and shared test fixtures. `add-positioning-strategy-interface` adds the `indooro-replay` executable to this IndooroKit manifest and adds a Linux CLI smoke test before benchmark adoption.
- New workflow `.github/workflows/swift-linux.yaml`: job on `ubuntu-24.04` in the official `swift:6.2-noble` container running `swift build --build-tests` and `swift test` for `Packages/IndooroKit`.
- Deterministic tie-break in `IndoorGraph.nearestNode` (smaller node id wins within 1e-6 squared distance). This is the only intended behaviour change; it is covered by a test.
- Delete `Positioning/Engine/` (the comparison code imports `IndooroPositioning` instead) and the duplicated test helpers (one shared `IndooroNavigationTestKit` target).
- Document the cross-platform float tolerance policy for replay baselines in `swift/indooro-EinkaeuferFinal/TESTING.md`.

## Capabilities

### New Capabilities

- `swift-navigation-core-portability`: portable target set, `simd` shim contract, Linux CI job, tolerance policy, deterministic nearest-node tie-break, single copy of engine sources and test helpers.

### Modified Capabilities

- `ios-client-architecture`: requirement "App logic is covered by an XCTest target and CI" gains the Linux job for the portable package targets.

## Impact

- Code: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Package.swift`, `Sources/IndooroModels/ShoppingModels.swift`, new `Sources/IndooroModels/SIMDShim.swift`, 11 Navigation sources, `Sources/IndooroPositioning/*` (guarded `import simd` only), `Sources/IndooroTestSupport/*`, new `Sources/IndooroNavigationTestKit/*`, test files importing `simd`, root `Package.swift`, `Positioning/Engine/*` (deleted), `Positioning/Compare/*` (imports), `Tests/IndooroNavigationCoreTests/*` (duplicates deleted), `Positioning/README.md`.
- CI: new `.github/workflows/swift-linux.yaml`; `.github/workflows/ios.yaml` adds `eng/integration` to its PR branches and checks the reduced manifest on macOS.
- Docs: `swift/indooro-EinkaeuferFinal/TESTING.md`.
- PR #226 is open and conflicting. Record its state and work from `eng/integration` using only sources available there. Shared paths with #226 (relative to `swift/indooro-EinkaeuferFinal/`): `Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift`, `Positioning/Compare/ComparisonPaths.swift` and `Positioning/Compare/PositioningComparisonOutput.swift`.
- Required by: EP-04 `fix-positioning-pipeline-defects`, EP-05 `add-positioning-strategy-interface`, EP-06, EP-09 (all need Swift on Linux).
- Cloud class 2: implementable on Linux; verify Linux locally and record the separate macOS/Xcode checks. Work PRs target `eng/integration`.
- Out of scope: any positioning behaviour change; Linux support for `IndooroNetworking`, `IndooroPersistence`, `IndooroPositioning` and the root package (blockers listed in design.md, follow-up); Android.
- Shared files that can conflict: `Packages/IndooroKit/Package.swift` and `NavigationReplay.swift` (EP-03, EP-05), `Positioning/Compare/*` (EP-05 removes it).
