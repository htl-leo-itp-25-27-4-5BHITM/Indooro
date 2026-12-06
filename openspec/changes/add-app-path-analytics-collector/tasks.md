## 0. Preconditions

- [ ] 0.1 Check `docs/engineering/backlog.yaml`: team decision `TD-14` is answered (this change is not `blocked-team`) and the answer allows an opt-in app collector. If the answer is no, stop and do not implement. Confirm `add-anonymous-path-analytics` (EP-46) is merged into `eng/integration`: `ls backend/indooro_server/src/main/java/at/htl/analytics` and `grep -n "path-analytics" openspec/specs/shared-api/openapi.yaml api/openapi/*.yaml`. If missing, stop and report BLOCKER. Create branch `eng/add-app-path-analytics-collector` from `eng/integration`; the PR targets `eng/integration`.
- [ ] 0.2 Lane check: no other `swift`-lane change is in progress (`docs/engineering/backlog.yaml`). Merge the current `eng/integration` before starting. Record the baseline: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5` (Linux or `(Lokal: macOS/Xcode)`).
- [ ] 0.3 Re-read the server rules as merged (`openspec/specs/path-analytics/spec.md` or the EP-46 change, `design.md` D1 and D6): body key `cells`, 3 to 2000 cells, limits. If any number differs from `design.md` of this change, correct the constants and the spec before coding and record the deviation in the PR description.
- [ ] 0.4 Re-verify the app anchors by name: `PositioningTick.projectedPoint`, `BeaconManager.publish(_:)` and its `isTrusted`, the sites that set `activeLayoutStore = nil` or assign a new store (`grep -n "activeLayoutStore =" indooroApp/Managers/BeaconManager.swift`), `NavigationSession.stopTour()`, `ContentView` `scenePhase` `onChange`, `SettingsSheet` sections, `AppEnvironment.allowsExtendedFeatures`, `IndooroFeatureProfile` in `Info.plist`, `UpsellEventEndpoint` as the endpoint pattern, `APIClient.init(environment:session:...)`. Record every deviation in the PR description.

## 1. Tests first: pure core

- [ ] 1.1 Create `Packages/IndooroKit/Tests/IndooroPathAnalyticsTests/PathGridTests.swift`: one test per scenario of "Cells come from trusted estimates and follow the shared grid" (point to cell `(3.99, 59.5)` on 40.7 x 60.2, border `x = 40.7` ignored, NaN, infinity, negative, `y = 60.2`, grid from 0.5 or 1500 is nil, grid 1000 x 1000 accepted).
- [ ] 1.2 Create `PathWalkPayloadTests.swift`: exact bytes `{"cells":[[1,2],[1,3],[2,3]]}`, key set exactly `["cells"]` (decode with `JSONSerialization`), 2 and 2001 cells give nil, 2000 accepted, identical bytes for different observation orders, a 2000-cell payload is below 32 KiB (`XCTAssertLessThan(data.count, 32 * 1024)`; compute the real size and state it in the test message).
- [ ] 1.3 Create `PathWalkCollectorTests.swift`: one test per scenario of the requirements "Collection is opt-in and off by default", "The walk lives in memory only...", "A walk is finished by idle time..." (default off, opt-out discards, store change, grid change, idle split, short walk, too few cells, duplicates and cap, backwards clock). Use plain `TimeInterval` values, no real clock.
- [ ] 1.4 Create `PathSendPolicyTests.swift`: delays in `0...120` over 10000 draws with `SeededRandom` or a local SplitMix64 (see `Sources/IndooroNavigationTestKit/SeededRandom.swift`; if it is not importable here, copy a 10-line generator into the test file instead of adding a dependency), both outer deciles hit, `maxDelaySeconds = 0` gives 0.
- [ ] 1.5 Create `PrivacySourceScanTests.swift`: locate `Sources/IndooroPathAnalytics` through `#filePath`, strip `//` comments and string literals, assert none of the forbidden tokens of the "Source scan" scenario appears and the only import is `Foundation`. Add a test that the scan itself detects a planted token in a temporary string (so the scan cannot silently pass on an empty file list: also assert at least 4 source files were scanned).
- [ ] 1.6 Run `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests 2>&1 | tail -20` and confirm the new tests fail only because the types are missing.

## 2. Package and core implementation

- [ ] 2.1 `Packages/IndooroKit/Package.swift`: add the library product `IndooroPathAnalytics` to `portableProducts`, the target `IndooroPathAnalytics` (no dependencies, no resources, default language mode like `IndooroUpsell`) and `.testTarget(name: "IndooroPathAnalyticsTests", dependencies: ["IndooroPathAnalytics"])` to `portableTargets`. No change to the `coreOnly` logic.
- [ ] 2.2 Create `Sources/IndooroPathAnalytics/PathGrid.swift` (`PathCell`, `PathGrid`) following design D2.
- [ ] 2.3 Create `Sources/IndooroPathAnalytics/PathWalkPayload.swift` (design D5: hand-written JSON, sorted, bounds).
- [ ] 2.4 Create `Sources/IndooroPathAnalytics/PathWalkCollector.swift` (`PathCollectorConfig` with every constant commented `// provisional`, `PathWalkCollector`, `PathWalkSubmission`) following design D3.
- [ ] 2.5 Create `Sources/IndooroPathAnalytics/PathSendPolicy.swift` (design D6: `maxDelaySeconds`, `delay(using:)` generic over `RandomNumberGenerator`).
- [ ] 2.6 `swift test --filter IndooroPathAnalyticsTests` passes on Linux, then twice more in separate processes: `swift test --skip-build --filter IndooroPathAnalyticsTests` (Set iteration order differs per process; the sorted payload must not).

## 3. Networking (Lokal: macOS/Xcode)

- [ ] 3.1 (Lokal: macOS/Xcode) Create `Tests/IndooroNetworkingTests/PathAnalyticsEndpointTests.swift`: request shape scenario (POST, path with percent-encoded store id, body bytes equal, no `Authorization`/`Cookie`), exactly one request on 500 and on a network error with `StubURLProtocol` (see the existing tests in that folder for the stub), `retry == .none`, timeout 5 s.
- [ ] 3.2 (Lokal: macOS/Xcode) Create `Sources/IndooroNetworking/PathAnalyticsEndpoints.swift`: `PathWalkEndpoint` (design D7) with a `RawJSONBody` wrapper that encodes the given bytes unchanged. Do not touch `UpsellEndpoints.swift`, `APIClient.swift` or the OpenAPI files.
- [ ] 3.3 (Lokal: macOS/Xcode) Add `AppEnvironment.makePathAnalyticsClient()` (`indooroApp/App/AppEnvironment+API.swift`): an `APIClient` over `URLSessionConfiguration.ephemeral` with `httpShouldSetCookies = false`, `urlCache = nil`, only `Content-Type` and `Accept` headers, `authorization: nil`. Test in `MCindooroAppTests/AppEnvironmentTests.swift` that the configuration has these properties.
- [ ] 3.4 (Lokal: macOS/Xcode) `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` (full set on macOS) passes.

## 4. App wiring (Lokal: macOS/Xcode)

- [ ] 4.1 (Lokal: macOS/Xcode) Add the key `IndooroPathAnalytics` (String `NO`) to `indooroApp/Info.plist` and `AppEnvironment.isPathAnalyticsAvailable` (flag `YES` and `allowsExtendedFeatures`); unit test in `MCindooroAppTests/AppEnvironmentTests.swift` (flag absent, `NO`, `YES` in profile `full` and in a reduced profile).
- [ ] 4.2 (Lokal: macOS/Xcode) `indooroApp/Managers/BeaconManager.swift`: optional collector and sender owned by the manager (nil when `isPathAnalyticsAvailable` is false); in `publish(_:)` call `observe` only when `isTrusted` and `tick.projectedPoint` is non-nil; call `bind` when the layout of the active store loads (grid from `layout.gridSize`) and on store change; call `finish` at the events of design D4; hand each submission to the sender (random delay from `PathSendPolicy`, one `PathWalkEndpoint` request through `fire`, cancel on opt-out). No logging of cells; one line in the DEBUG log is allowed only with the count, never with coordinates.
- [ ] 4.3 (Lokal: macOS/Xcode) `indooroApp/Views/Main/SettingsSheet.swift`: a new section with a toggle bound to `@AppStorage("IndooroPathAnalyticsOptIn")` (default `false`), shown only when `isPathAnalyticsAvailable`, with the placeholder text of design D9 in `Localizable.xcstrings` (German; the team replaces the wording) and an accessibility label that states the state in words. Turning it off calls `setOptIn(false)` and cancels a pending send.
- [ ] 4.4 (Lokal: macOS/Xcode) `xcodebuild -scheme MCindooroApp -destination 'generic/platform=iOS Simulator' build` (project `MCindooroApp.xcodeproj`; verify the scheme with `xcodebuild -list`) in Debug and Release, then `xcodebuild test` for `MCindooroAppTests`.
- [ ] 4.5 `git grep -n "PathWalkCollector\|PathWalkSubmission\|\.cells" -- swift/indooro-EinkaeuferFinal/indooroApp` shows no use in `AppLog`, `appendDebugLog`, `NavigationRecorder` or `print`. Record the output in the PR description.
- [ ] 4.6 (Gerät: iPhone + Beacons) Optional, with a test server of EP-46 only: switch the option on, walk the test room for more than 60 s, leave, and check that the server counters rose by one walk and that the app wrote no file (inspect the app container). Not claimed by the routine.

## 5. Documentation

- [ ] 5.1 Create `docs/pilot-readiness/operations/PATH_ANALYTICS_APP.md`: technical data description only (what is collected: set of 1 m cells of the estimated position, in memory, while opted in; what is sent: one JSON object `cells`, once, after a random delay up to 120 s; what is not sent or stored; residual network exposure: address and default user agent reach the server, used in memory for rate limiting only; constants are provisional). No legal text, no consent wording, no claim of legal anonymity. Link it from `docs/engineering/CHANGE-BACKLOG.md` only if the docs link check requires it (`scripts/docs/` checker of lane `docs`; run it if present).
- [ ] 5.2 `swift/indooro-EinkaeuferFinal/TESTING.md`: one short paragraph listing the new test files and stating that the constants are provisional.

## 6. Final verification

- [ ] 6.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test` passes on Linux; `INDOORO_CORE_ONLY=1 swift test` passes on macOS `(Lokal: macOS/Xcode)`.
- [ ] 6.2 `git diff --stat origin/eng/integration -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroPositioning` is empty (no estimator or pipeline change).
- [ ] 6.3 `git diff origin/eng/integration --stat -- backend api openspec/specs` is empty (no server, contract or spec-file change).
- [ ] 6.4 `npx -y @fission-ai/openspec@1.3.1 validate add-app-path-analytics-collector --strict` passes.
- [ ] 6.5 Update `docs/engineering/backlog.yaml` (`status: in-progress`, then `merged` in the merge PR) per the routine. In the PR description state: opt-in and flag default off, TD-14 answer referenced, open questions 1 to 5 of `design.md`.
