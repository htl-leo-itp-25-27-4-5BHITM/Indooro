## Why

The customer sees a route line and nothing else. Verified in the code and the spec:

- `openspec/specs/mobile-positioning-navigation/spec.md`, requirement "Route guidance is a map line, not turn-by-turn MVP": the baseline is a line; its second scenario says a future change that adds instructions "must define instruction generation, UI behavior, and recalculation rules before implementation". No such change exists (`grep -rn "turn-by-turn" openspec/changes` finds only archived changes and an ad research note).
- `NavigationSessionCore` (`Packages/IndooroKit/Sources/IndooroNavigation/NavigationSessionCore.swift`) already owns everything a text instruction needs: `activeRoute: NavigationRoutePath?` (public `points`), `routeProgress` (arc length in metres), `remainingRouteLength`, `activeStop.title`. No code turns that geometry into words. `grep` for "abbiegen", "geradeaus", "nach links" in `indooroApp/` and `Packages/` finds nothing in product code.
- VoiceOver users get one static summary of the map (`AccessibilityText.mapSummary`, `indooroApp/Utilities/AccessibilityText.swift`: "Ziel: Gang 4 links, 12 Meter entfernt. Route ab Standort."). The route line itself is invisible to them (`improve-ios-accessibility` does not define route text). Blind and low-vision customers cannot follow the route at all.
- Aisle wording: the demo layout (`IndooroNavigationTestKit/Resources/layout-demosupermarkt.json`) has category labels on shelves ("Backmittel", "Molkereiprodukte", ...) and the placeholder "Leer" on 9 of 48 shelves. There is no separate aisle name field (`LayoutElement.label`, `LayoutData.swift`); `use-aisle-confidence-in-navigation` states the same and keeps aisle display names out of scope.

This change adds a **pure, deterministic model** that turns the active route polyline into German turn instructions (maneuver kind, distance, optional area name) and a VoiceOver label. It decides nothing about positions, routes, rerouting or thresholds of existing behaviour. The visible banner is a small local UI task.

## What Changes

- New pure types in `IndooroNavigation`: `GuidanceManeuver` (`start`, `straight`, `turn(side, sharpness)`, `uTurn`, `arrive`), `GuidanceStep`, `GuidanceLandmark`, `GuidanceConfig` (named provisional constants), `GuidanceRoute` (built once per route from `[SIMD2<Float>]`), `GuidanceInstruction` (text, detail, accessibility label, distance, step index), and `GuidanceAnnouncementPolicy` (when VoiceOver should speak again, no clock).
- `GuidanceRoute.make(polyline:stopTitle:landmarks:config:)` computes steps from route geometry only; left and right come from the sign of the turn angle between route legs, not from the phone heading, so the text never depends on the unreliable compass (AD-3 spirit).
- `GuidanceRoute.instruction(atProgress:positionTrusted:)` returns the next instruction for a progress value (the existing `routeProgress`). Untrusted position: wording "ungefähr", no announcement.
- `GuidanceLandmark.landmarks(from: [LayoutElement], config:)` builds area names from labelled shelves (type `shelf`, `cooler`, `freezer`), ignoring the placeholder label "Leer". Nearest landmark within a named radius names a leg.
- German strings live in one place (`GuidanceText`), tested literally. Number words use whole metres, singular "1 Meter".
- App (tagged local): `NavigationSession` publishes the current `GuidanceInstruction`; `StoreMapPage` shows a banner and posts a VoiceOver announcement through `GuidanceAnnouncementPolicy`. No change to marker, route line, routing or the map summary.
- `mobile-positioning-navigation`: the requirement "Route guidance is a map line, not turn-by-turn MVP" is modified: the map line stays the baseline, an additive textual instruction layer is allowed and defined here.

## Capabilities

### New Capabilities

- `navigation-guidance`: instruction generation from route geometry, German wording, distance rounding, area names, announcement rule, determinism, no-behaviour-change guarantee, display requirements (local).

### Modified Capabilities

- `mobile-positioning-navigation`: MODIFIED "Route guidance is a map line, not turn-by-turn MVP" (the second scenario of the current text asks a future change to define instruction generation, UI behaviour and recalculation; this change defines the first two, recalculation stays EP-39).

## Impact

- Swift (`swift/indooro-EinkaeuferFinal`): new `Packages/IndooroKit/Sources/IndooroNavigation/GuidanceInstructions.swift` (types and algorithm) and `GuidanceText.swift` (strings); tests `Packages/IndooroKit/Tests/IndooroNavigationTests/{GuidanceRouteTests,GuidanceTextTests,GuidanceAnnouncementTests}.swift`; app (local): `indooroApp/Utilities/NavigationSession.swift` (publish), `indooroApp/Views/Main/StoreMapPage.swift` (banner, announcement), `swift/indooro-EinkaeuferFinal/TESTING.md` (one paragraph).
- `GuidanceConfig` is a standalone struct (`public static let default`), not a member of `StabilizedNavigationConfig`, so this change does not touch that shared file. `AccessibilityText.swift` is not touched (it is a root-package file outside the Linux set).
- No backend, API, OpenAPI, layout, recording-format or Flyway change. No new dependency.
- Dependencies by id: none hard (everything needed is on `eng/integration`: `NavigationRoutePath`, `routeProgress`, `LayoutElement`). Soft: EP-07 `use-aisle-confidence-in-navigation` (provides the trust state; this change takes a plain `Bool` and does not wait), EP-39 `add-reroute-on-deviation` (a rerouted `activeRoute` simply gives a new `GuidanceRoute`), EP-38 `optimize-shopping-route-order` (changes stop order, not the per-leg route), EP-02 `define-spatial-store-model` (its aisle ids are not used, see design D6).
- Boundary to EP-07: EP-07 owns position quality states, halo and the off-route rule. This change only consumes one `Bool`. Boundary to EP-39: rerouting decides when `activeRoute` changes; guidance never triggers or suppresses a reroute. Boundary to `improve-ios-accessibility` / `AccessibilityText.mapSummary`: the static summary stays; guidance adds a live instruction. Boundary to `ArrivalSuggestionDetector`: guidance never completes a stop; "Ziel erreicht" is wording only.
- Shared files that can conflict: `NavigationSession.swift`, `StoreMapPage.swift` (EP-07, EP-39, `modernize-ios-client-architecture`). Lane `swift`: one writing session at a time.
- Cloud class 2: model, wording and announcement tests run on Linux; the published property and the banner need Xcode (`(Lokal: macOS/Xcode)`); a walk with VoiceOver is an optional `(Gerät: iPhone + Beacons)` task. Wording review by a German speaker is `(Mensch: Team)`.
- Out of scope: spoken audio output beyond VoiceOver announcements, haptics, AR arrows (`mobile-ar-navigation`), floor changes, lane or door instructions, product-level guidance ("links im Regal 3, zweiter Boden", owned by `ShelfLocationDescriptor`), localisation other than German, heading-relative instructions ("dreh dich um"), any decision about when to reroute, any claim that the wording was tested with customers.
