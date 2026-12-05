## Why

`add-guidance-instructions-model` (EP-40) builds the pure instruction model and, in its group 5, a minimal app wiring: publish `guidance` in `NavigationSession`, an inline banner in `StoreMapPage`, one `UIAccessibility.post` call, one unit test and one UI test identifier. It deliberately stops there. Verified in `openspec/changes/add-guidance-instructions-model/{tasks.md,design.md}`:

- Design D7 says "rate limiting by time is left to the UI". No EP-40 task builds that rate limit. Two announcements can collide: the arrival suggestion banner already posts `AccessibilityNotification.Announcement(question).post()` in `StoreMapPage.arrivalSuggestionBanner` (`indooroApp/Views/Main/StoreMapPage.swift`, around line 937), and a turn instruction at the same moment would interrupt or be interrupted.
- Task 5.2 puts the banner inline in `StoreMapPage.swift` (1462 lines already) and names `UIAccessibility.post`; the repo uses the iOS 17 `AccessibilityNotification.Announcement` API (same file). No layout rule for Dynamic Type, dark mode or reduced motion is in EP-40, although the sibling banners were fixed for exactly these (`openspec/changes/extend-ios-ui-verification/tasks.md` 2.1: "four fixes (permission banner, ...)", XXL and dark captures).
- Hiding rules are only a sentence in D9 ("hidden without an active route and while the route has only the `arrive` step at distance 0"). Which symbol, which emphasis for an approximate instruction, and what the banner does next to the position banner (`untrustedPositionBanner`, identifier `positionBanner`) is undefined.
- EP-40 task 5.3 has one unit test and one UI identifier check. There is no layout test at accessibility sizes, no appearance test, no state-by-state UI evidence. The repo has no snapshot library (`grep -i snapshot` over `swift/indooro-EinkaeuferFinal` finds only unrelated code), so "snapshot tests" need a decision.

This change takes the display layer of guidance: a pure banner view state and an announcement scheduler (both testable on Linux), a separate `GuidanceBannerView`, and the layout, accessibility and UI tests that EP-40 leaves out.

## What Changes

- New pure types in `IndooroNavigation` (new files): `GuidanceBannerState` (visibility rule, SF Symbol name per maneuver, primary and secondary text, accessibility label, approximate flag, stable identifier) and `GuidanceAnnouncementScheduler` (wraps `GuidanceAnnouncementPolicy` with a minimum interval, deferral while another announcement is active, injected time in seconds).
- New SwiftUI component `indooroApp/Views/Components/GuidanceBannerView.swift` that renders a `GuidanceBannerState`: Dynamic Type including accessibility sizes (text wraps, no line limit, `ViewThatFits`), light and dark, `a11yWarningText` for approximate instructions, no animation when Reduce Motion is on, symbol hidden from VoiceOver, one combined accessibility element with the label of the state.
- `StoreMapPage` places the banner (replacing the inline banner of EP-40 task 5.2), feeds the scheduler, and posts with `AccessibilityNotification.Announcement`. The surface (`MapFloatingSurface`, private in `StoreMapPage.swift`) stays in the page; the component draws no background.
- Tests: Linux unit tests for state and scheduler; an app unit test that renders the banner with `ImageRenderer` at default and accessibility sizes in both appearances and checks size bounds (a layout smoke test, not a pixel comparison); UI tests for the states with `XCTAttachment` screenshots as evidence.
- New capability `navigation-guidance-display`. `navigation-guidance` (EP-40) and `mobile-positioning-navigation` are not modified here (see Impact, why).

## Capabilities

### New Capabilities

- `navigation-guidance-display`: banner view state and visibility, announcement scheduling, banner layout and accessibility rules, UI verification evidence.

### Modified Capabilities

None. EP-40's requirement "The app shows the instruction and announces changes" lives in the not yet archived delta of `add-guidance-instructions-model` (`openspec/specs/navigation-guidance` does not exist yet, so a MODIFIED delta would not validate). This change refines it with additive requirements; the human who archives both changes in order (`routine/HUMAN-TODO.md`) can merge the two display requirements. Nothing here contradicts it: the banner still shows `text` and `detailText`, its label equals `accessibilityLabel`, it is hidden without a route.

## Impact

- Swift (`swift/indooro-EinkaeuferFinal`): new `Packages/IndooroKit/Sources/IndooroNavigation/GuidanceBannerState.swift` and `GuidanceAnnouncementScheduler.swift`; tests `Packages/IndooroKit/Tests/IndooroNavigationTests/{GuidanceBannerStateTests,GuidanceAnnouncementSchedulerTests}.swift`; app (local): new `indooroApp/Views/Components/GuidanceBannerView.swift`, edits in `indooroApp/Views/Main/StoreMapPage.swift`, new `MCindooroAppTests/GuidanceBannerLayoutTests.swift`, new `MCindooroAppUITests/GuidanceBannerUITests.swift`, one paragraph in `TESTING.md`.
- `NavigationSession.swift` is not edited: EP-40 publishes `guidance` and owns the `GuidanceRoute`. This change only reads it.
- No backend, API, OpenAPI, layout, recording-format or Flyway change. No new dependency (no snapshot library, see design D6).
- Dependencies by id: hard EP-40 (types `GuidanceInstruction`, `GuidanceAnnouncementPolicy`, published `guidance`; it is only `planned`, so this change is `ready-after-deps`). Soft: EP-07 (trust flag, position banner wording), EP-39 (rerouting resets via EP-40), `improve-ios-accessibility` (existing palette and UI tests).
- Boundary to EP-40: EP-40 defines instruction text, label, distance rounding, the announcement bands, and the minimal wiring. This change owns presentation, time spacing and collision handling, layout rules and view tests. If EP-40 group 5 is implemented first (expected), this change refactors that inline banner into the component and keeps its behaviour and identifiers.
- Boundary to `improve-ios-accessibility`: `AccessibilityText.mapSummary` and the map accessibility element stay unchanged. Boundary to `ArrivalSuggestionDetector`: only the "is the arrival suggestion shown" flag is read.
- Shared files that can conflict: `StoreMapPage.swift`, `NavigationSession.swift` (EP-07, EP-39, EP-40, EP-79, EP-80). Lane `swift`: one writing session at a time.
- Cloud class 2: state, scheduler and their tests run on Linux (`cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test`); everything with SwiftUI, `ImageRenderer` and XCUITest is `(Lokal: macOS/Xcode)`; a VoiceOver walk is `(Gerät: iPhone + Beacons)`.
- Not in this change: instruction text or wording (EP-40), thresholds of existing behaviour, rerouting, spoken audio, haptics, AR, other languages, pixel-comparison snapshot testing with a third-party library, any claim that the banner was tested with customers or VoiceOver users.
