## ADDED Requirements

### Requirement: The banner state is a pure mapping of the instruction
`GuidanceBannerState.make(instruction:hasActiveRoute:config:)` SHALL return nil when `hasActiveRoute` is false, when `instruction` is nil, and when the instruction is the `arrive` maneuver of step index 0 with `distanceMeters` below 0.5. Otherwise it SHALL return a state whose `primaryText`, `secondaryText` and `accessibilityLabel` equal the instruction's `text`, `detailText` and `accessibilityLabel` without change, whose `isApproximate` equals the instruction's flag, whose `isImminent` is true exactly when `distanceMeters` is below `GuidanceBannerConfig.imminentMeters` (provisional 3.0), and whose symbol follows the maneuver: `turn(left, normal|sharp)` turnLeft, `turn(left, slight)` slightLeft, `turn(right, normal|sharp)` turnRight, `turn(right, slight)` slightRight, `uTurn` uTurn, `arrive` arrive. The function SHALL be deterministic, SHALL build no German text, and SHALL use no clock.

#### Scenario: Turn with area name
- **GIVEN** an instruction `turn(right, normal)` at 12.0 m with text "In 12 Meter rechts abbiegen" and detail "Entlang „Backmittel“"
- **WHEN** the state is made with an active route
- **THEN** symbol is turnRight, primaryText and secondaryText are those strings, `isImminent` is false and the label equals the instruction label

#### Scenario: No route
- **GIVEN** any instruction
- **WHEN** the state is made with `hasActiveRoute` false
- **THEN** the result is nil

#### Scenario: Missing instruction
- **GIVEN** an active route and a nil instruction
- **WHEN** the state is made
- **THEN** the result is nil

#### Scenario: Degenerate route
- **GIVEN** an `arrive` instruction with step index 0 at distance 0.2
- **WHEN** the state is made
- **THEN** the result is nil

#### Scenario: Final arrival stays visible
- **GIVEN** an `arrive` instruction with step index 2 at distance 0 and text "Ziel erreicht: Milch"
- **WHEN** the state is made
- **THEN** the symbol is arrive, `isImminent` is true and the primary text is "Ziel erreicht: Milch"

#### Scenario: Slight and sharp symbols
- **GIVEN** instructions `turn(left, slight)`, `turn(left, sharp)`, `turn(right, slight)`, `turn(right, sharp)` and `uTurn`
- **WHEN** states are made
- **THEN** the symbols are slightLeft, turnLeft, slightRight, turnRight and uTurn

#### Scenario: Approximate instruction
- **GIVEN** an instruction with `isApproximate` true
- **WHEN** the state is made
- **THEN** `isApproximate` is true and the texts are unchanged (the word "Ungefähr" comes from the instruction)

#### Scenario: Imminent boundary
- **GIVEN** instructions at 3.0 m and 2.9 m
- **WHEN** states are made
- **THEN** `isImminent` is false and true

### Requirement: Spoken announcements are spaced and never collide with another announcement
`GuidanceAnnouncementScheduler` SHALL return an announcement text only when a pending instruction exists, the caller does not signal `isBlocked`, at least `minIntervalSeconds` (provisional 4.0) have passed since the last spoken announcement (or none was spoken), and `GuidanceAnnouncementPolicy.shouldAnnounce` returns true for the pending instruction; the returned text SHALL equal that instruction's `accessibilityLabel`. `submit` SHALL replace any pending instruction by the new one; the policy SHALL be asked only at the moment the scheduler is free to speak. A non-finite time SHALL return nil and change nothing. `reset()` SHALL clear the pending instruction, the last spoken time and the policy memory. `nextDueSeconds` SHALL be the time at which a pending instruction may be spoken, or nil when nothing is pending or it may be spoken now.

#### Scenario: First instruction is spoken at once
- **GIVEN** a fresh scheduler
- **WHEN** an instruction at 9 m is submitted at t = 100 with `isBlocked` false
- **THEN** the result is its accessibility label

#### Scenario: Too soon after the last announcement
- **GIVEN** an announcement was spoken at t = 100
- **WHEN** an instruction of the next step is submitted at t = 101.5
- **THEN** the result is nil and `nextDueSeconds` is 104.0
- **AND WHEN** `poll` is called at t = 104.0
- **THEN** the result is the label of that instruction

#### Scenario: Only the newest pending instruction is spoken
- **GIVEN** an announcement was spoken at t = 100
- **WHEN** instructions for step 1 (t = 101) and step 2 (t = 102) are submitted and `poll` is called at t = 104
- **THEN** the result is the label of step 2 and the policy was never asked about step 1

#### Scenario: Blocked by the arrival suggestion
- **GIVEN** a fresh scheduler
- **WHEN** an instruction is submitted with `isBlocked` true, then `poll` is called with `isBlocked` false
- **THEN** the first result is nil and the second is the instruction's label

#### Scenario: Policy says no
- **GIVEN** the scheduler spoke step 0 at 9 m at t = 100
- **WHEN** the same step at 8 m is submitted at t = 110
- **THEN** the result is nil (policy: band already announced) and `nextDueSeconds` is nil

#### Scenario: Approximate instruction
- **GIVEN** a fresh scheduler
- **WHEN** an approximate instruction is submitted
- **THEN** the result is nil, and a trusted instruction of the same step submitted 5 s later is spoken

#### Scenario: Reset after a route change
- **GIVEN** a scheduler with a spoken announcement and a pending instruction
- **WHEN** `reset()` is called and the same step is submitted at the same time
- **THEN** the result is the label (nothing remembered)

#### Scenario: Non-finite time
- **GIVEN** a scheduler with a pending instruction
- **WHEN** `poll` is called with NaN or infinity
- **THEN** the result is nil and the pending instruction is kept

### Requirement: The banner view renders the state and adapts to the user's settings
`GuidanceBannerView` SHALL render a `GuidanceBannerState` and nothing else (no dependency on `NavigationSession`). It SHALL show the primary text and, when present, the secondary text without a line limit, SHALL place the symbol above the text when the Dynamic Type size is an accessibility size, SHALL hide the symbol from assistive technology, SHALL expose one accessibility element with the state's `accessibilityLabel`, the trait `updatesFrequently` and the identifier `guidanceBanner`, and SHALL NOT take or request VoiceOver focus. With Reduce Motion on it SHALL use at most an opacity transition and no movement. It SHALL introduce no colour outside the existing palette and SHALL NOT use colour as the only carrier of the approximate state. The view SHALL draw no background; the page supplies the surface.

#### Scenario: Large text wraps
- **GIVEN** a state with a 30-character primary text and a detail text
- **WHEN** the view is rendered at width 320 with the content size `accessibility5`
- **THEN** the rendered height is greater than at content size `large`, the rendered width equals 320 and the height is below the bound of the layout test

#### Scenario: Both appearances render
- **GIVEN** the same state
- **WHEN** rendered in light and dark
- **THEN** both images are non-empty and have the same size

#### Scenario: One accessibility element
- **GIVEN** a state with label "In 12 Meter rechts abbiegen. Entlang „Backmittel“."
- **WHEN** the app UI test reads the element `guidanceBanner`
- **THEN** its label equals that string and there is exactly one element with that identifier

#### Scenario: Reduce Motion
- **GIVEN** Reduce Motion is on
- **WHEN** the banner appears
- **THEN** no movement transition is used (checked by code review of the view and by the absence of a `.move` transition in the reduced-motion branch)

### Requirement: The page shows the banner without changing the map or existing banners
The store map page SHALL show the guidance banner above the position controls while `GuidanceBannerState.make` returns a state, SHALL pass `isBlocked` as true while the arrival suggestion is shown, SHALL post an announcement with `AccessibilityNotification.Announcement` only when the scheduler returns text, and SHALL reset the scheduler when the active route changes. The map accessibility element and its summary (`AccessibilityText.mapSummary`), the identifiers `positionBanner`, `arrivalSuggestion`, `arrivalSuggestionYes`, `arrivalSuggestionNo`, `storeMap`, the route line, user marker and the tour panel SHALL be unchanged. The page SHALL NOT modify `NavigationSessionCore` or any threshold.

#### Scenario: Banner in a tour at the largest text size
- **GIVEN** a tour in the UI test environment launched with content size `UICTContentSizeCategoryAccessibilityXXL`
- **WHEN** the map page is shown
- **THEN** the element `guidanceBanner` exists, the tour panel is still present and `positionBanner` still exists when the position is untrusted

#### Scenario: Dark appearance
- **GIVEN** the UI test environment in dark appearance
- **WHEN** the map page is shown with an active route
- **THEN** the element `guidanceBanner` exists and a screenshot is attached to the test result

#### Scenario: No route
- **GIVEN** the map page without an active route
- **WHEN** it is shown
- **THEN** no element with identifier `guidanceBanner` exists

#### Scenario: Arrival suggestion is not talked over
- **GIVEN** an arrival suggestion is shown and a guidance instruction becomes announce-worthy
- **WHEN** the page evaluates the scheduler
- **THEN** no guidance announcement is posted until the suggestion is gone

#### Scenario: Existing behaviour unchanged
- **GIVEN** the change is implemented
- **WHEN** `git diff origin/eng/integration --stat` is taken for `NavigationSessionCore.swift`, `PositioningPipeline.swift`, `IndoorGraph.swift`, `StabilizedNavigationConfig.swift` and `AccessibilityText.swift`
- **THEN** the diff is empty and no existing test file is edited
