## 0. Preconditions

- [x] 0.1 Create branch `eng/add-guidance-instructions-model` from `eng/integration`; the PR targets `eng/integration`. Merge the current `eng/integration` before starting. No hard dependency: check that `NavigationRoutePath.points` is public and `routeProgress` exists: `grep -n "public let points\|public private(set) var routeProgress" swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/NavigationSessionCore.swift`.
- [x] 0.2 Lane check: no other `swift`-lane change is in progress (`docs/engineering/backlog.yaml`). Check open PRs on the app files of group 5: `gh pr list --state open --json number,title,files --jq '.[] | select(.files[].path | test("NavigationSession.swift|StoreMapPage.swift")) | {number,title}'`.
- [x] 0.3 Record a baseline: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5` (Linux, or `(Lokal: macOS/Xcode)`); paste the counts into the PR description.
- [x] 0.4 Re-read design D2 to D8 against the real code: the y-down coordinate convention (`spatial/README.md`), `IndoorGraph.buildRoute` polyline shape, whether `NavigationRoutePath` is still the only route type, `ShelfLocationDescriptor` wording, and whether EP-07 or EP-39 already added a published route or trust property to `NavigationSession`. Record deviations in the PR description.

## 1. Tests first: geometry and instruction

- [x] 1.1 Create `Packages/IndooroKit/Tests/IndooroNavigationTests/GuidanceRouteTests.swift`: one test per scenario of the requirements "Instructions are generated from route geometry only" and "The current instruction follows the route progress" (right, left, slight, sharp, U-turn, small bend, zigzag, short last leg, degenerate input including NaN points and empty polyline, determinism, progress -3, 99, NaN and backwards). Use `assertClose` from `IndooroNavigationTestKit` for arcs and distances (tolerance 1e-4). Add a grid-route test: route from `IndoorGraph.shortestRoute` on `TestLayouts.demoGraph(layout: TestLayouts.demoSupermarket(beaconSpacing: 8))` between the entrance and a shelf point: the steps are non-empty, arcs are strictly increasing, the last step is `arrive` at `totalLengthMeters`, and the total equals the polyline length within 1e-3.
- [x] 1.2 Property-style loop in the same file: 200 pseudo-random polylines from `SplitMix64` (`IndooroNavigationTestKit/SeededRandom.swift`, seed fixed in the test) of 2 to 12 points in a 40 x 60 grid: arcs strictly increasing, `distanceMeters >= 0` for 21 progress values each, mirrored polylines (x replaced by -x) swap left and right and keep the distances.
- [x] 1.3 Create `GuidanceTextTests.swift`: literal tests for every row of the wording table in design D5 and the requirement "Instruction wording is German, whole metres and in one place" (all seven turn texts both forms, arrival with and without title and with a blank title, rounding 12.4 / 12.5 / 0.2 / 1.0, approximate prefix), and for the accessibility label scenarios (two turns, with area name, far next turn, arrival, U-turn follow-up "Danach wenden.").
- [x] 1.4 Create `GuidanceAnnouncementTests.swift` and landmark tests (in `GuidanceRouteTests.swift` or a separate `GuidanceLandmarkTests.swift`): all scenarios of "Announcements are limited by a pure policy" and "Legs may carry an area name from labelled shelves" (placeholder "Leer" case-insensitive, nil and blank labels, wrong types, rotated shelf, tie, too far, short leg, detail below 5 m). Add one test on the real demo layout: `GuidanceLandmark.landmarks(from: layout.elements, config: .default)` contains "Backmittel" and no "Leer".
- [x] 1.5 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter Guidance` fails to compile (types missing). Commit tests together with group 2 unless lane rules require green commits.

## 2. Model implementation

- [x] 2.1 Create `Packages/IndooroKit/Sources/IndooroNavigation/GuidanceInstructions.swift`: `GuidanceSide`, `GuidanceSharpness`, `GuidanceManeuver`, `GuidanceStep`, `GuidanceLandmark`, `GuidanceConfig` (`public static let default`, every constant commented `// provisional`), `GuidanceRoute` with `make` and `instruction`, `GuidanceInstruction`, `GuidanceAnnouncementPolicy`. Follow design D1 to D4, D6 and D7 exactly. Foundation and `simd` shim only; no `UIKit`.
- [x] 2.2 Create `Packages/IndooroKit/Sources/IndooroNavigation/GuidanceText.swift` with the strings of design D5 in one `enum GuidanceText` (`distance(_:)`, `turnText`, `arrivalText`, `detailText`, `accessibilityLabel`). No string literal of a German instruction outside this file.
- [x] 2.3 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter Guidance` passes.

## 3. Boundary checks

- [x] 3.1 `swift test` for the whole `Packages/IndooroKit` passes on Linux, then twice more in separate processes: `swift test --skip-build --filter IndooroNavigationTests` (hash seed differs per process, see `TESTING.md`).
- [x] 3.2 `git diff origin/eng/integration --stat -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/NavigationSessionCore.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PositioningPipeline.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PoseFusionService.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/IndoorGraph.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/StabilizedNavigationConfig.swift` is empty, and no existing test file is modified.

## 4. Documentation

- [x] 4.1 `swift/indooro-EinkaeuferFinal/TESTING.md`: one short paragraph in the Linux section naming the new test files and stating that angle classes, distances and wording are provisional and not tested with customers.

## 5. App integration (Lokal: macOS/Xcode)

- [ ] 5.1 (Lokal: macOS/Xcode) `indooroApp/Utilities/NavigationSession.swift`: own a `GuidanceRoute?` rebuilt where `activeRoute` is assigned (around line 350: when the points differ from the previous route or the active stop changes), the landmarks once per layout, a `GuidanceAnnouncementPolicy` reset on route change; publish `@Published private(set) var guidance: GuidanceInstruction?` computed from `routeProgress` and the existing trust flag of the session.
- [ ] 5.2 (Lokal: macOS/Xcode) `indooroApp/Views/Main/StoreMapPage.swift`: banner above the map with `text` and `detailText`, `.accessibilityElement(children: .combine)` and `.accessibilityLabel(guidance.accessibilityLabel)`, hidden without guidance; post `UIAccessibility.post(notification: .announcement, argument: guidance.accessibilityLabel)` only when `shouldAnnounce` is true. Use existing design tokens (`IndooroTokens`), no new colours.
- [ ] 5.3 (Lokal: macOS/Xcode) Unit test in `MCindooroAppTests` for the published `guidance` (route set, progress advanced, route changed resets the policy) using the existing `NavigationSession` test pattern; one UI test identifier `guidanceBanner` checked in `MCindooroAppUITests/AccessibilityUITests.swift` (banner exists during a tour with the test fixture, label non-empty).
- [ ] 5.4 (Lokal: macOS/Xcode) Build and test: `cd swift/indooro-EinkaeuferFinal && xcodebuild -scheme MCindooroApp -destination 'generic/platform=iOS Simulator' build -skipPackagePluginValidation` (scheme name from `xcodebuild -list`), then `swift test` in the root package.
- [ ] 5.5 (Gerät: iPhone + Beacons) Optional: walk a route with VoiceOver on in the test room, confirm the announcements come at the expected points and do not repeat. Not claimed by the routine.
- [ ] 5.6 (Mensch: Team) Review the German wording of design D5 (OQ-1) and decide OQ-2 to OQ-4.

## 6. Final verification

- [x] 6.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test` passes on Linux.
- [x] 6.2 `npx -y @fission-ai/openspec@1.3.1 validate add-guidance-instructions-model --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
- [x] 6.3 Update `docs/engineering/backlog.yaml` (`status: in-progress`, then `merged` or `merged-open-human-tasks` in the merge PR) per the routine. _Set in the merge bookkeeping commit (PR #433)._
