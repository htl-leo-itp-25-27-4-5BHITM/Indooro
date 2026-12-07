## Context

| Topic | Source | Fact |
|---|---|---|
| Model | `openspec/changes/add-guidance-instructions-model/design.md` D1, D5, D7, D9 | `GuidanceInstruction` has `stepIndex`, `maneuver`, `distanceMeters`, `text`, `detailText`, `accessibilityLabel`, `isApproximate`. `GuidanceAnnouncementPolicy` is a mutating value type without clock; time spacing is "left to the UI". |
| Existing banners | `indooroApp/Views/Main/StoreMapPage.swift` | `untrustedPositionBanner` (identifier `positionBanner`, `a11yWarningText`, `MapFloatingSurface()` background, `ViewThatFits`), `arrivalSuggestionBanner` (identifier `arrivalSuggestion`, posts `AccessibilityNotification.Announcement` in `onAppear`), `bottomCard` stacks suggestion above `ShoppingSessionPanel`. At accessibility sizes the page already hides the position buttons while the position banner is shown, to keep the tour panel on screen (`indoorPositionControls`). |
| Surface | same file | `MapFloatingSurface` is `private struct`; a component in another file cannot use it. |
| Tokens and colours | `indooroApp/DesignSystem/IndooroTokens.swift`, `indooroApp/Extensions/Color+AccessibilityPalette.swift`, `Utilities/AccessibilityPalette.swift` | Spacing and radius tokens; `a11yWarningText` has a tested contrast against white (`Tests/IndooroNavigationCoreTests/AccessibilityPaletteTests.swift`). |
| UI tests | `MCindooroAppUITests/{UITestSupport,AccessibilityUITests,TourFlowUITests}.swift` | `UITestSupport.launchApp(contentSize:darkAppearance:...)`, `positionBanner(in:)`, XXL content size constant `UICTContentSizeCategoryAccessibilityXXL`. |
| Test targets | `TESTING.md` | `MCindooroAppTests` (unit, synchronized folder, host app) and `MCindooroAppUITests` exist; `xcodebuild test -project MCindooroApp.xcodeproj -scheme MCindooroApp ...`. No snapshot library. |

## Goals / Non-Goals

Goals:
- Everything decidable without SwiftUI is a pure, Linux-tested type: when the banner is visible, which symbol and texts it carries, when an announcement is actually spoken.
- One banner component with explicit layout rules, reusable by later changes (EP-79, EP-80 show other banners the same way).
- Evidence for the layout rules in tests, not only in a manual checklist.

Non-Goals:
- No change of instruction text, label, bands or the policy rule (EP-40).
- No positioning, routing or arrival logic. No audio, haptics, AR.
- No pixel snapshot dependency.

## Decisions

### D1 `GuidanceBannerState` (pure, `IndooroNavigation`)
```text
public enum GuidanceBannerSymbol: String, Equatable, Sendable {
    case turnLeft = "arrow.turn.up.left", turnRight = "arrow.turn.up.right"
    case slightLeft = "arrow.up.left", slightRight = "arrow.up.right"
    case uTurn = "arrow.uturn.down", arrive = "mappin.and.ellipse"
}
public struct GuidanceBannerState: Equatable, Sendable {
    public let symbol: GuidanceBannerSymbol
    public let primaryText: String          // GuidanceInstruction.text
    public let secondaryText: String?       // GuidanceInstruction.detailText
    public let accessibilityLabel: String   // GuidanceInstruction.accessibilityLabel, unchanged
    public let isApproximate: Bool
    public let isImminent: Bool             // distanceMeters below GuidanceBannerConfig.imminentMeters
    public static let accessibilityIdentifier = "guidanceBanner"
    public static func make(instruction: GuidanceInstruction?, hasActiveRoute: Bool, config: GuidanceBannerConfig) -> GuidanceBannerState?
}
public struct GuidanceBannerConfig: Equatable, Sendable { public let imminentMeters: Float /* provisional 3.0 */; public static let `default` }
```
Implementation note (review): `GuidanceBannerConfig` also carries `degenerateArriveMeters` (provisional 0.5, the literal of the rule below, matching `GuidanceConfig.minRouteMeters`), and `GuidanceBannerState` has a public memberwise `init` for the app target and previews. Both are allowed additions, no behaviour change.

Rules: `nil` when `hasActiveRoute` is false or `instruction` is nil, and when the maneuver is `.arrive`, `stepIndex == 0` and `distanceMeters < 0.5` (a degenerate route with nothing to say; EP-40 D9). The symbol: `turn(left, normal|sharp)` turnLeft, `turn(left, slight)` slightLeft, the right-hand pair likewise, `uTurn` uTurn, `arrive` arrive. The state copies strings and never builds German text: wording stays in `GuidanceText` (EP-40 requirement "in one place"). `isImminent` only drives emphasis (font weight), never text.

Alternatives: build the state in the SwiftUI view (rejected: not testable on Linux, the rules would only be covered by slow UI tests); put `GuidanceBannerState` into `GuidanceInstruction` (rejected: changes an EP-40 type and pulls SF Symbol names into the model).

### D2 `GuidanceAnnouncementScheduler` (pure)
Wraps one `GuidanceAnnouncementPolicy` (EP-40) and adds time and collisions. API: `submit(_ instruction:, nowSeconds:, isBlocked:) -> String?`, `poll(nowSeconds:, isBlocked:) -> String?`, `reset()`, read-only `nextDueSeconds: Double?`. State: `pending: GuidanceInstruction?` (only the newest), `lastSpokenAtSeconds: Double?`, the policy, `minIntervalSeconds = 4.0` (provisional).

`submit` stores the instruction as `pending` and evaluates. `poll` only evaluates. Evaluate: if `pending` is nil return nil. If `isBlocked`, or `lastSpokenAtSeconds` is set and `now - lastSpokenAtSeconds < minIntervalSeconds`, return nil and keep `pending`. Otherwise take `pending`, clear it, ask the policy; when it says yes set `lastSpokenAtSeconds = now` and return the instruction's `accessibilityLabel`; when no, return nil. The policy is asked only when the scheduler is free to speak, so a deferred step change is not lost from the policy's memory; and a dropped intermediate instruction (replaced by a newer pending one) simply never reaches the policy. Non-finite `nowSeconds`: return nil, change nothing. `reset()` clears pending, `lastSpokenAtSeconds` and the policy (called on route change, as in EP-40 D7). `nextDueSeconds` is `lastSpokenAtSeconds + minIntervalSeconds` while `pending` exists and the interval is not over, else nil, so the app can sleep exactly that long.

Consequence: a spoken label can be up to 4 s old in its distance part. Accepted: the label is only spoken at band crossings and the text states the distance at that moment; the next instruction replaces it. Alternative: speak without distance after a deferral (rejected: a second wording table, belongs to EP-40).

`isBlocked` is true while the arrival suggestion is shown (`NavigationSession.arrivalSuggestion != nil`), because that banner announces itself on appear and must not be talked over. Alternative: a shared announcement queue for the whole app (rejected: bigger refactor, other banners not in scope).

### D3 `GuidanceBannerView` layout rules
- Input is one `GuidanceBannerState`; no `NavigationSession` dependency, so it is previewable and testable.
- Row: symbol (`Image(systemName:)`, `.accessibilityHidden(true)`), then a text column: primary text `.font(.headline)` (`.subheadline.weight(.semibold)` is used by the sibling banner; take `.headline` for the main instruction), secondary text `.font(.caption)`. No `lineLimit`, `.fixedSize(horizontal: false, vertical: true)`. At `dynamicTypeSize.isAccessibilitySize` the symbol moves above the text (`ViewThatFits` or `VStack`).
- Colour: primary text `.primary`; approximate state uses `Color.a11yWarningText` for the symbol only, the text stays `.primary` (contrast is already proven for the palette colour on the page surface; no new colour pairs, so no new contrast table). Imminent state uses `.weight(.bold)`. No colour is the only carrier of meaning: the German word "Ungefähr" is in the text.
- Reduce Motion (`@Environment(\.accessibilityReduceMotion)`): appearance transition is `.opacity` only, never a move or scale; otherwise `.move(edge: .top).combined(with: .opacity)`. Text changes are not animated at all.
- Accessibility: `.accessibilityElement(children: .ignore)`, `.accessibilityLabel(state.accessibilityLabel)`, trait `.updatesFrequently`, identifier `guidanceBanner`. The banner is not a header, takes no focus on its own (no `accessibilityFocused`), and never grabs focus when the text changes.
- Surface and padding come from the page: `StoreMapPage` applies `.background(MapFloatingSurface())` and the same horizontal padding as `untrustedPositionBanner`.

### D4 Placement in `StoreMapPage`
Order from top of the map overlay: guidance banner, then (existing) position controls and `untrustedPositionBanner`, then bottom card with arrival suggestion and `ShoppingSessionPanel`. Reason: the instruction is the most time-critical element, the position banner is a state notice. At accessibility sizes the page already removes the position buttons while `untrustedPositionBanner` is shown; the same condition is checked so that the banner plus panel still fit (verified by the XXL UI test, not by a number). If it does not fit on a small iPhone (SE class), the UI test reports it and the open question OQ-2 applies. The exact position is a provisional product choice.

### D5 Announcing in the page
`NavigationSession.guidance` (EP-40) changes: `scheduler.submit(guidance, nowSeconds: ProcessInfo.processInfo.systemUptime, isBlocked: navigationSession.arrivalSuggestion != nil)`; when a string comes back, `AccessibilityNotification.Announcement(string).post()`. A `.task(id: scheduler.nextDueSeconds)` sleeps until due and calls `poll`. The scheduler lives in a `@State` of the page (reset when `activeRoute` changes, signalled by EP-40's reset hook). Using `AccessibilityNotification.Announcement` follows the existing code; EP-40 task 5.2 says `UIAccessibility.post`; both exist, the repo already chose the first. `nextDueSeconds` is nil when the scheduler is blocked or nothing is pending, so `.task(id:)` alone never wakes after `isBlocked` turns false: the page SHALL also call `poll` when `arrivalSuggestion` changes to nil (for example `.onChange(of: navigationSession.arrivalSuggestion == nil)`). Precondition: EP-40 group 5 (`NavigationSession.guidance`, inline banner) is tagged `(Lokal: macOS/Xcode)` and still open, so there is no inline banner to replace yet; group 5.1/5.2 must land with or before task 3.3. Announcements only run while VoiceOver is running (`UIAccessibility.isVoiceOverRunning` is the gate of the system, no extra check needed; posting while off has no effect).

### D6 Testing without a snapshot library
Pixel snapshot libraries need a new dependency, a reference image per device/OS, and break on Xcode updates; the team has no such setup and no policy for reference images (new dependencies only with reason, licence, pinned version: `routine/PLANNING-QUEUE.md`). Decision: no new dependency. Three levels instead:
1. Linux unit tests for `GuidanceBannerState` and `GuidanceAnnouncementScheduler` (all rules, deterministic).
2. `GuidanceBannerLayoutTests` (app unit bundle, `(Lokal: macOS/Xcode)`): render `GuidanceBannerView` with `ImageRenderer` for a fixed set of states at `.large` and `.accessibility5`, light and dark, width 320 and 390 points; assert the image is non-empty, width equals the proposed width, height is below a stated bound (about 40 percent of 667 points, provisional), and at `.accessibility5` the height is larger than at `.large` (text wraps, nothing clipped). No reference images.
3. `GuidanceBannerUITests` (UI bundle): banner present with the `guidanceBanner` identifier and the label of the state, at default and XXL and in dark appearance (`launchApp(contentSize:darkAppearance:)`), hittable tour panel still present; `XCTAttachment` screenshots kept as evidence (the approach of `extend-ios-ui-verification`). A later change may adopt a snapshot library if the team decides so (OQ-3).

### D7 What the UI tests can and cannot show
The UI test mock environment gives an untrusted position (the position banner is shown in `PositionUITests`), so `isApproximate` states are what the UI test sees by default; the trusted and the imminent state are covered by the pure state tests and the render test. A walk with changing distances needs a device (`(Gerät: iPhone + Beacons)`).

## Risks / Trade-offs

- EP-40 group 5 and this change both edit `StoreMapPage.swift`. Mitigation: hard dependency EP-40, lane `swift`, task 0 re-reads the merged inline banner and keeps its identifiers.
- Four seconds of minimum spacing and the pending rule are provisional and untested with VoiceOver users (OQ-1).
- `ImageRenderer` bounds are coarse; they catch clipping and layout collapse, not visual quality. Visual review is a human task.
- SF Symbol names are written from memory of the SF Symbols catalogue; the first Xcode task checks each name exists (`UIImage(systemName:)` not nil) in a unit test.

## Migration

None. No stored data, no API.

## Open Questions (for the team, not decided here)

- OQ-1 Announcement spacing (4 s) and the rule to drop intermediate instructions: needs a walk with VoiceOver users.
- OQ-2 Banner position and size on small iPhones at accessibility sizes (does the tour panel still fit, or should the banner replace part of it).
- OQ-3 Adopt a pixel snapshot library (for example swift-snapshot-testing, MIT) with reference images per device and OS, or keep the three-level approach.
- OQ-4 Banner for all customers or only with VoiceOver on (also OQ-4 of EP-40; if the answer is "VoiceOver only", only the visibility input changes).
