# macOS / Xcode baselines of eng/integration, 2026-12-07

Machine: macOS (Darwin 27.2, arm64), Xcode 26.3 (17C529), Swift 6.2.4. Simulator `Indooro-Parity`
(iPhone 17, iOS 26.3.1, UDID A70337E1-BA3D-430B-A924-3B9F5DCC12B0).
Commit tested: `43816538a3648cf015f7857dacc1b404806c6e41` (`origin/eng/integration`, docs commit; no code changes in this PR).
All commands ran from a fresh worktree. Logs are kept outside the repo (scratchpad of the session).

| # | Command (dir) | Result | Duration |
|---|---------------|--------|----------|
| 1 | `swift test` (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit`) | 1117 executed, 2 skipped, 0 failures (XCTest). Swift Testing: 0 tests | 123 s incl. build |
| 2 | `INDOORO_CORE_ONLY=1 swift test --build-path .build-core` (same dir) | 909 executed, 2 skipped, 0 failures | 61 s incl. build |
| 2b | `INDOORO_CORE_ONLY=1 swift package describe --type json \| python3 ...` | targets: IndooroDeviceOffsetsCLI, IndooroModels, IndooroModelsTests, IndooroNavigation, IndooroNavigationTestKit, IndooroNavigationTests, IndooroOfflinePackage, IndooroOfflinePackageTests, IndooroPropertyKit, IndooroPropertyKitTests, IndooroReplay, IndooroReplayCLI, IndooroReplayTests, IndooroTestSupport, IndooroUITestReadiness, IndooroUITestReadinessTests, IndooroUpsell, IndooroUpsellTests (18, no Networking, no Positioning) | seconds |
| 3 | `swift test` (`swift/indooro-EinkaeuferFinal`, root package) | 118 executed, 0 failures, 0 skipped (first attempt failed with "No space left on device"; the disk was full, re-run after freeing own build dirs passed) | 28 s |
| 4 | `swift test --filter GoldenTraceTests` (IndooroKit, no UPDATE_GOLDEN) | 14 executed, 0 failures, 0 skipped. 12 files exist in `NavigationFixtures/golden/*.golden.jsonl` (demo-walk-seed-1/2/3, off-route-reroute, outliers-jump-gate, ranging-only, rssi-only, silent-beacon, synthetic-testraum-2026-10-19-1, tour-stop-done, walk-motion-aided, walk-with-calibrate). No golden generated | 11 s (warm build) |
| 5 | `xcodebuild build ... -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -skipPackagePluginValidation` | FAILED (exit 65), `_OpenAPIGeneratorCore/PlatformChecks.swift:21`: "is only to be used by swift-openapi-generator itself". This is the known limit documented in `swift/indooro-EinkaeuferFinal/TESTING.md` (about line 318): `-sdk iphonesimulator` together with the generic destination builds the plugin tool for iOS. Not a code defect; the command in the task text is wrong | 33 s |
| 5b | same without `-sdk iphonesimulator` | BUILD SUCCEEDED | 37 s |
| 6 | `xcodebuild test -scheme MCindooroApp -destination 'platform=iOS Simulator,name=Indooro-Parity' -skipPackagePluginValidation` | NOT RUN to completion, environment. Build and test bundles compile; the simulator never becomes usable: `DTServiceHubClient failed to bless service hub for simulator Indooro-Parity` / `unable to connect to com.apple.instruments.deviceservice.lockdown`, then either a hang (3 attempts, killed after 170 s to 400 s) or `Simulator device failed to launch ...uitests.xctrunner ... Busy`. Tried: simctl shutdown, erase, boot, `id=` destination, `-only-testing:MCindooroAppTests`. The first attempt coincided with a full disk. 0 tests executed, so nothing can be said about UI tests hanging | see logs |
| 9.2a | SIMDShim evidence | see below | |

Counts compared with earlier numbers: `docs/engineering/routine/LOG.md` last reports Linux IndooroKit (core only) at 908 tests
(line 581, 907 to 908), 3 skipped. macOS core-only gives 909 executed, 2 skipped (one test more after later merges, one skip fewer
because a Linux-skipped test runs on Apple). The full macOS suite is 1117 (the 402 and 144 in HUMAN-TODO 0.2 are the old audit numbers and
are stale: Kit 402 to 1117, root 144 to 118 because `IndooroPositioningCompareTests` and other tests moved to the kit).
The 2 skipped macOS tests are `FieldExportTests.testFieldExportOfIncomingRecordings` and `testFieldReplayOfSingleRecording` (no field recordings in the checkout).

## SIMDShim (task 9.2a)

- `Sources/IndooroModels/SIMDShim.swift:22` wraps the global `simd_*` functions in `#if !canImport(simd)`.
- Object file from the Xcode iphonesimulator build (`IndooroModels.build/Objects-normal/{arm64,x86_64}/SIMDShim.o`): `nm | grep -c simd_` = 0 for both
  architectures. The only defined symbols are the 8 `static IndooroModels.PortableSIMD.{length,lengthSquared,dot,normalize}(SIMD2<Float|Double>)` methods,
  the always-compiled enum used for equivalence testing. So no `simd_*` symbol is contributed on Apple.
- `SIMDShimTests` ran on macOS in runs 1 and 2: `testEquivalenceWithSystemSIMD`, `testExactValuesDouble`, `testExactValuesFloat`, `testZeroVector`,
  `testGlobalFunctionsResolve`, suite "SIMDShimTests passed" (6 passed lines in each log). `testEquivalenceWithSystemSIMD` is inside `#if canImport(simd)` and passed.

## Disk note

The Mac disk was at 100 percent during the first attempts (942 MiB free). The own build directories were removed to continue; other users of the disk were not touched.
