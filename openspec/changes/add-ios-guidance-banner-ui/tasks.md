## 0. Preconditions

- [x] 0.1 Hard dependency: `add-guidance-instructions-model` (EP-40) is merged into `eng/integration`. Check: `git log --oneline origin/eng/integration -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/GuidanceInstructions.swift` is not empty and `grep -n "status" docs/engineering/backlog.yaml | grep add-guidance-instructions-model` shows `merged` or `merged-open-human-tasks`. Otherwise stop (the types do not exist).
- [x] 0.2 Create branch `eng/add-ios-guidance-banner-ui` from `eng/integration`; the PR targets `eng/integration`. Lane check: no other `swift`-lane change is in progress (`docs/engineering/backlog.yaml`). Open PRs on the app files: list open PRs with `gh api 'repos/htl-leo-itp-25-27-4-5bhitm/indooro/pulls?state=open&per_page=100' --jq '.[] | {number,title}'` (the `gh pr` porcelain is refused in the routine) and check each one that touches `NavigationSession.swift` or `StoreMapPage.swift`.
- [x] 0.3 Re-read the merged EP-40 code against design D1 to D5 of this change: exact public names and initialisers of `GuidanceInstruction`, `GuidanceManeuver`, `GuidanceAnnouncementPolicy` (does it have a public `init()`?), the published `NavigationSession.guidance`, and what task 5.2 of EP-40 put into `StoreMapPage.swift` (identifier, placement, `UIAccessibility.post`). Record deviations in the PR description.
- [x] 0.4 Baseline: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5`; paste counts into the PR description.

## 1. Tests first (Linux)

- [x] 1.1 Create `Packages/IndooroKit/Tests/IndooroNavigationTests/GuidanceBannerStateTests.swift`: one test per scenario of "The banner state is a pure mapping of the instruction" (build `GuidanceInstruction` values directly; the symbol table for all five maneuver forms; boundary 3.0 and 2.9; nil cases; determinism by calling twice).
- [x] 1.2 Create `GuidanceAnnouncementSchedulerTests.swift`: one test per scenario of "Spoken announcements are spaced and never collide with another announcement", plus a loop with 200 pseudo-random submit/poll sequences from `SplitMix64` (`IndooroNavigationTestKit/SeededRandom.swift`, fixed seed, increasing time): never two results less than `minIntervalSeconds` apart, never a result while `isBlocked`, every result equals the label of the latest submitted instruction at that time.
- [x] 1.3 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter 'GuidanceBannerState|GuidanceAnnouncementScheduler'` fails to compile (types missing).

## 2. Pure implementation (Linux)

- [x] 2.1 Create `Sources/IndooroNavigation/GuidanceBannerState.swift` (`GuidanceBannerSymbol`, `GuidanceBannerConfig` with `public static let default`, `GuidanceBannerState`) per design D1. Foundation only; every constant commented `// provisional`; no German string literals.
- [x] 2.2 Create `Sources/IndooroNavigation/GuidanceAnnouncementScheduler.swift` per design D2. It composes `GuidanceAnnouncementPolicy` and does not edit it.
- [x] 2.3 `swift test --filter 'GuidanceBannerState|GuidanceAnnouncementScheduler'` passes; then `swift test` for the whole package passes, and twice more in separate processes: `swift test --skip-build --filter IndooroNavigationTests`.
- [x] 2.4 `git diff origin/eng/integration --stat -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/GuidanceInstructions.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/GuidanceText.swift` is empty (EP-40 files untouched).

## 3. App: component and wiring (Lokal: macOS/Xcode)

- [ ] 3.1 (Lokal: macOS/Xcode) Write the failing app unit tests first: `MCindooroAppTests/GuidanceBannerLayoutTests.swift` per design D6 level 2 (states: turn with detail, approximate turn, imminent arrive; sizes `.large` and `.accessibility5`; light and dark; widths 320 and 390; assertions of the spec scenarios "Large text wraps" and "Both appearances render"). Add a test that every `GuidanceBannerSymbol.rawValue` is a valid SF Symbol (`UIImage(systemName:) != nil`).
- [ ] 3.2 (Lokal: macOS/Xcode) Create `indooroApp/Views/Components/GuidanceBannerView.swift` per design D3 (tokens from `IndooroTokens`, `Color.a11yWarningText`, no new colour, no background). Add `#Preview` blocks for the states of 3.1 at default and accessibility size. The app target uses synchronized folders (`grep -c PBXFileSystemSynchronizedRootGroup MCindooroApp.xcodeproj/project.pbxproj`); if the new file is not picked up, register it per `TESTING.md`.
- [ ] 3.3 (Lokal: macOS/Xcode) `indooroApp/Views/Main/StoreMapPage.swift`: replace the inline banner of EP-40 task 5.2 by `GuidanceBannerView(state:)` inside `.background(MapFloatingSurface())`, place it per design D4, keep identifier `guidanceBanner`; hold a `GuidanceAnnouncementScheduler` in `@State`, submit on `navigationSession.guidance` changes with `isBlocked: navigationSession.arrivalSuggestion != nil`, post with `AccessibilityNotification.Announcement(text).post()` (replace any `UIAccessibility.post` from EP-40), `.task(id:)` for `nextDueSeconds`, `reset()` on route change. Do not edit `NavigationSession.swift` unless EP-40 left the reset hook out; then add only that hook and say so in the PR.
- [ ] 3.4 (Lokal: macOS/Xcode) Create `MCindooroAppUITests/GuidanceBannerUITests.swift` per design D6 level 3 and the page scenarios of the spec (default, XXL via `UITestSupport.launchApp(contentSize:)`, dark via `darkAppearance: true`, no banner without a route); attach `XCUIScreen.main.screenshot()` as `XCTAttachment` with `lifetime = .keepAlways`. If the mock tour never yields guidance in the UI test environment, record that in the PR and test only the no-route and identifier-absent cases; do not fake guidance in production code.
- [ ] 3.5 (Lokal: macOS/Xcode) `cd swift/indooro-EinkaeuferFinal && xcodebuild test -project MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO` (scheme and device from `xcodebuild -list` and `TESTING.md`), then `swift test` in the root package. Existing tests must pass unedited.

## 4. Documentation

- [x] 4.1 `swift/indooro-EinkaeuferFinal/TESTING.md`: one short paragraph naming the new Linux tests and the three-level view testing (no reference images, no snapshot library), and stating that spacing, bounds and placement are provisional.

## 5. Human and device tasks

- [ ] 5.1 (Gerät: iPhone + Beacons) Optional: walk a route with VoiceOver on in the test room; check announcements do not overlap the arrival suggestion, are spaced, and the banner does not steal focus. Not claimed by the routine.
- [ ] 5.2 (Mensch: Team) Visual review of the banner at default and accessibility sizes on a small iPhone; decide OQ-1 to OQ-4 of `design.md`.

## 6. Final verification

- [x] 6.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test` passes on Linux.
- [x] 6.2 `git diff origin/eng/integration --stat -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/NavigationSessionCore.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PositioningPipeline.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/IndoorGraph.swift swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/StabilizedNavigationConfig.swift swift/indooro-EinkaeuferFinal/indooroApp/Utilities/AccessibilityText.swift` is empty.
- [x] 6.3 `npx -y @fission-ai/openspec@1.3.1 validate add-ios-guidance-banner-ui --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
- [x] 6.4 Update `docs/engineering/backlog.yaml` (`status: in-progress`, then `merged` or `merged-open-human-tasks` in the merge PR) per the routine. — erledigt durch Merge (Abschluss 2026-12-07)
