## Context

Verified against `eng/integration` (code paths relative to `swift/indooro-EinkaeuferFinal`):

| Item | Where | Fact |
|---|---|---|
| Route geometry | `Packages/IndooroKit/Sources/IndooroNavigation/NavigationSessionCore.swift` | `public struct NavigationRoutePath { public let points: [SIMD2<Float>] }`, built from `IndoorRoute.polyline` (line 526, `NavigationRoutePath(points: route.polyline)`); consecutive duplicates are removed. `init(points:)` is internal. |
| Progress | same | `public private(set) var routeProgress: Float` (arc length in metres along `activeRoute`), `remainingRouteLength`, `activeStop: NavigationStop?` with `title`. |
| Polyline shape | `IndoorGraph.swift` `buildRoute` | start point, edge polylines, end point. The first and last leg can be off-grid (start and end are arbitrary points); inner legs follow the grid graph and turn by multiples of 90 degrees, but edge polylines may contain further points. The algorithm must accept any polyline. |
| Coordinates | `spatial/README.md`, AD-4 | 1 m grid, origin top left, y grows downwards. A walker moving to +x and then to +y turns right. |
| Area words | `LayoutData.swift` `LayoutElement.label`, `type` | Demo layout: shelf labels are category names; 9 of 63 shelves carry the placeholder "Leer". Rotation is about the element centre (`RotatedRectGeometry.corners`). |
| Existing wording | `indooroApp/Utilities/AccessibilityText.swift` | Static texts; distance as "12 Meter entfernt", "1 Meter entfernt", "weniger als 1 Meter". UI copy elsewhere addresses the customer with "du" ("Du kannst ...", "deine Einkaufsliste"). |
| Linux | `swift/indooro-EinkaeuferFinal/TESTING.md` section "Linux (portable core)" | `IndooroNavigation` and `IndooroNavigationTestKit` build and test on Linux (`cd Packages/IndooroKit && swift test`). Root-package files such as `AccessibilityText.swift` do not. |

## Goals / Non-Goals

Goals:
- A pure function from route polyline (and optional landmarks) to a list of steps, and from progress to one instruction. Same input, same output, no clock, no I/O.
- German texts for display and for VoiceOver, one place, literal tests.
- A rule for when to announce again that cannot flood VoiceOver.
- Zero behaviour change of positioning, routing, off-route logic and the map.

Non-Goals:
- No heading use, no turn relative to the phone orientation.
- No decision when to reroute (EP-39) or whether the position is good enough (EP-07).
- No audio, no haptics, no AR, no other language, no customer test of the wording.

## Decisions

### D1 Types (normative in the spec; sketch for the implementer)
```text
public enum GuidanceSide: String, Equatable, Sendable { case left, right }
public enum GuidanceSharpness: String, Equatable, Sendable { case slight, normal, sharp }
public enum GuidanceManeuver: Equatable, Sendable {
    case turn(GuidanceSide, GuidanceSharpness)
    case uTurn
    case arrive
}
public struct GuidanceStep: Equatable, Sendable {
    public let index: Int
    public let maneuver: GuidanceManeuver
    public let arcMeters: Float          // position of the maneuver along the polyline
    public let legLengthMeters: Float    // length of the leg that ENDS at this maneuver
    public let legAreaName: String?      // name of that leg, nil when no landmark qualifies
}
public struct GuidanceLandmark: Equatable, Sendable { public let name: String; public let point: SIMD2<Float> }
public struct GuidanceInstruction: Equatable, Sendable {
    public let stepIndex: Int
    public let maneuver: GuidanceManeuver
    public let distanceMeters: Float     // to the maneuver, never negative
    public let text: String              // "In 12 Meter links abbiegen"
    public let detailText: String?       // "Entlang „Backmittel“"
    public let accessibilityLabel: String
    public let isApproximate: Bool       // position not trusted
}
public struct GuidanceRoute: Equatable, Sendable {
    public let steps: [GuidanceStep]     // always ends with one .arrive step
    public let totalLengthMeters: Float
    public static func make(polyline: [SIMD2<Float>], stopTitle: String?, landmarks: [GuidanceLandmark], config: GuidanceConfig) -> GuidanceRoute
    public func instruction(atProgress: Float, positionTrusted: Bool, config: GuidanceConfig) -> GuidanceInstruction
}
```
All types are `Equatable, Sendable`. `GuidanceConfig` has `public static let default`. The stop title is carried in the route (`GuidanceRoute.stopTitle`) so the arrive text can name it.

### D2 Turn angle and classes
For consecutive legs `d1`, `d2` (direction vectors, y down): `angle = atan2(cross, dot)` with `cross = d1.x*d2.y - d1.y*d2.x`, `dot = d1.x*d2.x + d1.y*d2.y`, in degrees from -180 to 180. `cross > 0` is a right turn (clockwise on the screen), `cross < 0` left. Let `a = abs(angle)`:

| a (degrees) | maneuver | provisional constant |
|---|---|---|
| below 30 | none (the walker continues straight; the vertex is dropped) | `straightMaxDegrees = 30` |
| 30 to below 60 | `turn(side, slight)` | `slightMaxDegrees = 60` |
| 60 to below 120 | `turn(side, normal)` | `normalMaxDegrees = 120` |
| 120 to below 165 | `turn(side, sharp)` | `uTurnMinDegrees = 165` |
| 165 or more | `uTurn` | |

Alternatives: heading-relative turns from the compass (rejected: AD-3 says navigation must not depend on an unreliable heading; the map-based turn is exact for the route); only 90-degree turns (rejected: first and last legs are off-grid and can have any angle).

### D3 Legs and merging
1. Drop non-finite points and consecutive duplicates (distance below 1e-4 m). Fewer than two points or total length below `minRouteMeters = 0.5`: the route has exactly one `arrive` step at arc 0.
2. Compact: walk the points in order and keep a point only when its distance from the last kept point is at least `minLegMeters = 1.0` (provisional). The first point is always kept. The last point is always kept; if it is closer than `minLegMeters` to the last kept point and that point is not the first, it replaces that point. A zigzag around one grid cell therefore gives no instruction.
3. For every interior vertex of the compacted list compute the angle per D2. A vertex below `straightMaxDegrees` is dropped; the legs on both sides then count as one leg for naming and length.
4. The last step is always `arrive` at arc `totalLengthMeters` (arc length of the unmodified cleaned polyline, so distances agree with `routeProgress`; arcs of maneuvers are the arc length of the cleaned polyline up to their vertex).

Determinism: arithmetic in `Float`, thresholds compared with `<` and `>=` exactly as in D2; no random, no dictionary iteration order.

### D4 Instruction for a progress value
`progress` is clamped to `0 ... totalLengthMeters` (NaN counts as 0). The current step is the first step with `arcMeters - progress > passMeters` where `passMeters = 0.5` (provisional); if none, the `arrive` step. `distanceMeters = max(0, arcMeters - progress)`. A route progress that moves backwards (jitter) selects the earlier step again: the function is stateless, so no hidden state can make it flap; flapping of `routeProgress` itself is limited by `NavigationSessionCore.maxRouteProgress` and is not changed here.

### D5 German wording (normative text in the spec)
Distance word: whole metres, `rounded()` half away from zero, minimum 1: "1 Meter", "12 Meter". Texts, informal "du" as in the rest of the app:

| Case | `text` |
|---|---|
| turn, distance at least `nowMeters = 2.0` | "In 12 Meter links abbiegen" / "In 12 Meter rechts abbiegen" |
| slight | "In 12 Meter leicht links halten" |
| sharp | "In 12 Meter scharf links abbiegen" |
| uTurn | "In 12 Meter wenden" |
| turn, distance below `nowMeters` | "Jetzt links abbiegen" (slight: "Jetzt leicht links halten", sharp: "Jetzt scharf links abbiegen", uTurn: "Jetzt wenden") |
| arrive with title | "In 12 Meter: Milch" ; below `nowMeters`: "Ziel erreicht: Milch" |
| arrive without title | "In 12 Meter: Ziel" ; "Ziel erreicht" |
| approximate (not trusted), turn texts only | prefix "Ungefähr " and the first letter of the text in lower case: "Ungefähr in 12 Meter links abbiegen", "Ungefähr jetzt links abbiegen". Arrive texts get no prefix (`isApproximate` is still true). |

`detailText` is "Entlang „<Name>“" when the leg that ends at the current maneuver has an area name and `distanceMeters` is at least `detailMinMeters = 5.0`, else nil. `accessibilityLabel` is `text`, then ". " + `detailText` when present, then ". Danach <side> abbiegen." when the next step is a turn within `followUpMeters = 15.0` of this maneuver (text from the same table without distance: "Danach rechts abbiegen."), joined with single spaces and a final period; arrive texts get no follow-up. "Meter" is never abbreviated in the label.

### D6 Area names from labelled shelves
`GuidanceLandmark.landmarks(from:config:)` takes `LayoutElement` values with `type` in `config.landmarkTypes = ["shelf", "cooler", "freezer"]` and a label that, after trimming, is non-empty and not (case-insensitive) in `config.ignoredLabels = ["Leer"]`. The point is the centre `(x + width/2, y + height/2)` (missing size counts as 1; rotation about the centre does not move it). A leg gets the name of the landmark with the smallest distance from the leg's midpoint, at most `landmarkMaxDistanceMeters = 2.5`; equal distances: smaller name by `<` on the Swift string, then lower input order. Legs shorter than `landmarkMinLegMeters = 3.0` get no name.

Alternatives: use EP-02 aisle ids (rejected: ids like `V12_3` are not customer words and the aisle heuristic is a provisional prototype, `openspec/changes/define-spatial-store-model/design.md` D7); invent aisle names from the grid (rejected: invented data). Consequence: the "name" is a category or area label as the store owner typed it in the editor. A real aisle naming scheme is an open question.

### D7 Announcement policy
`GuidanceAnnouncementPolicy` is a value type with `mutating func shouldAnnounce(_ instruction: GuidanceInstruction) -> Bool` and `mutating func reset()`. It remembers the last announced `stepIndex` and the last announced distance band. Rule: announce when `stepIndex` differs from the remembered one, or when `distanceMeters` has fallen to or below one of `announceAtMeters = [10.0, 3.0]` that has not been announced for this step. `isApproximate` instructions are never announced (and do not update the memory). No clock: two calls in one second behave like two calls in an hour; rate limiting by time is left to the UI (`UIAccessibility.post` queues). The UI calls `reset()` whenever `NavigationSessionCore.activeRoute` changes (new route, reroute, new stop).

### D8 Where the route comes from, and when it is rebuilt
`GuidanceRoute.make` is called by the app when `activeRoute` changes, with `activeRoute.points`, `activeStop?.title` and the landmarks (computed once per layout). `instruction(atProgress:...)` is called with `routeProgress` on every published change. Cost: linear in the number of points; benchmark not needed (routes have tens of points).

### D9 App integration (local)
`NavigationSession` (`indooroApp/Utilities/NavigationSession.swift`) already publishes `routeProgress` and `remainingRouteLength` (lines 30 and 31, assigned around line 350). It additionally owns a `GuidanceRoute?` and a `GuidanceAnnouncementPolicy`, and publishes `guidance: GuidanceInstruction?`. `StoreMapPage` shows a banner above the map with `text` and `detailText` and sets `accessibilityLabel(guidance.accessibilityLabel)`. Announcements use `UIAccessibility.post(notification: .announcement, ...)` only when `shouldAnnounce` is true. The banner is hidden without an active route and while the route has only the `arrive` step at distance 0.

## Risks / Trade-offs

- Wording is untested with customers and with a German-speaking reviewer. Mitigation: all strings in `GuidanceText`, literal tests, open question OQ-1.
- Instructions read from a noisy position can be wrong. The model only moves along `routeProgress` (already projected onto the route, monotone max in the core), and untrusted positions are marked "Ungefähr". It cannot say "falsch abgebogen"; that is EP-39.
- Area names are category labels, a shelf on the other side of a 2 m aisle can win a tie. Mitigation: nearest-distance rule with documented tie-break; names are optional.
- Thresholds (30, 60, 120, 165 degrees, 2.5 m, 10 m, 3 m) are provisional and unvalidated; no measurement is claimed.

## Migration

None. Additive types and one published property; no stored data, no API.

## Open questions for the team

- OQ-1 Address form: "du" (used in the rest of the app) or "Sie". Wording review by a German speaker.
- OQ-2 Are category labels acceptable as "area names", or does the team want a real aisle name field in the layout (a layout and editor change, not part of this change)?
- OQ-3 Should VoiceOver users get repeated announcements at 10 m and 3 m, or only at the maneuver? Needs a walk with VoiceOver users.
- OQ-4 Should the banner be shown to all customers or only when VoiceOver is on (a product decision about screen space)?
