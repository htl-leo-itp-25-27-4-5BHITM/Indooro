## ADDED Requirements

### Requirement: Instructions are generated from route geometry only
The system SHALL provide a pure function `GuidanceRoute.make(polyline:stopTitle:landmarks:config:)` that converts a route polyline (map coordinates in metres, origin top left, y downwards) into an ordered list of steps. Each step SHALL be a turn (side and sharpness), a U-turn or the final arrival, with its arc position along the polyline. Left and right SHALL be derived from the sign of the turn angle between consecutive legs and SHALL NOT use any heading, compass or sensor value. The angle classes SHALL be: below 30 degrees no maneuver, 30 to below 60 degrees slight, 60 to below 120 degrees normal, 120 to below 165 degrees sharp, 165 degrees or more U-turn (provisional constants in `GuidanceConfig`). The list SHALL always end with exactly one arrival step at the arc length of the cleaned polyline. The function SHALL be deterministic: identical input gives identical output.

#### Scenario: Right turn after a straight leg
- **GIVEN** the polyline (0,0), (10,0), (10,5)
- **WHEN** the route is built
- **THEN** there are two steps: a normal right turn at arc 10.0 and the arrival at arc 15.0

#### Scenario: Left turn
- **GIVEN** the polyline (0,0), (10,0), (10,-5)
- **WHEN** the route is built
- **THEN** the first step is a normal left turn at arc 10.0

#### Scenario: Slight, sharp and U-turn classes
- **GIVEN** the polylines (0,0), (10,0), (15,5) and (0,0), (10,0), (5,5) and (0,0), (10,0), (0,1)
- **WHEN** each route is built
- **THEN** the first step is a slight right turn (45 degrees), a sharp right turn (135 degrees) and a U-turn (about 174 degrees) respectively

#### Scenario: Small bend is not a maneuver
- **GIVEN** the polyline (0,0), (10,0), (20,2), a bend of about 11 degrees
- **WHEN** the route is built
- **THEN** the only step is the arrival at the arc length of the polyline (about 20.20, 10 + sqrt(104))

#### Scenario: Zigzag around one cell gives no instruction
- **GIVEN** the polyline (0,0), (10,0), (10,0.4), (20,0.4)
- **WHEN** the route is built
- **THEN** the only step is the arrival at arc 20.4

#### Scenario: Short last leg replaces the previous vertex
- **GIVEN** the polyline (0,0), (10,0), (10,0.5)
- **WHEN** the route is built
- **THEN** the only step is the arrival at arc 10.5

#### Scenario: Degenerate input
- **GIVEN** an empty polyline, a single point, a polyline with only NaN coordinates, or two points closer than 0.5 m
- **WHEN** the route is built
- **THEN** the route has exactly one arrival step at arc 0 and no call traps

#### Scenario: Same input twice
- **GIVEN** any polyline, landmarks and config
- **WHEN** the route is built twice, once with the points in the same order and once as a copy
- **THEN** both routes are equal

### Requirement: The current instruction follows the route progress
`GuidanceRoute.instruction(atProgress:positionTrusted:config:)` SHALL return the instruction for the first step whose arc position is more than `passMeters` (0.5 m, provisional) ahead of the progress, or the arrival step if there is none. The progress SHALL be clamped to the range from 0 to the total length; NaN SHALL count as 0. The distance SHALL be the arc distance to that step and SHALL NOT be negative. The function SHALL be stateless.

#### Scenario: Progress at the start
- **GIVEN** the route (0,0), (10,0), (10,5)
- **WHEN** the instruction at progress 0 is requested
- **THEN** it refers to the right turn with distance 10.0

#### Scenario: Maneuver passed
- **GIVEN** the same route
- **WHEN** the instruction at progress 9.6 is requested
- **THEN** it refers to the arrival step with distance 5.4

#### Scenario: Progress outside the range
- **GIVEN** the same route
- **WHEN** the progress is -3, 99, NaN
- **THEN** the distances are 10.0, 0.0 and 10.0 and the steps are the turn, the arrival and the turn

#### Scenario: Progress moves backwards
- **GIVEN** the instruction at progress 9.6 refers to the arrival step
- **WHEN** the instruction at progress 9.0 is requested afterwards
- **THEN** it refers to the right turn again, and the function holds no state between the calls

### Requirement: Instruction wording is German, whole metres and in one place
The instruction `text` SHALL be generated only by `GuidanceText`. Distances SHALL be whole metres rounded half away from zero with a minimum of 1 and the singular "1 Meter". With a distance of at least `nowMeters` (2.0 m) the texts SHALL be "In N Meter links abbiegen", "In N Meter rechts abbiegen", "In N Meter leicht links halten", "In N Meter leicht rechts halten", "In N Meter scharf links abbiegen", "In N Meter scharf rechts abbiegen" and "In N Meter wenden". Below `nowMeters` the texts SHALL be "Jetzt links abbiegen", "Jetzt rechts abbiegen", "Jetzt leicht links halten", "Jetzt leicht rechts halten", "Jetzt scharf links abbiegen", "Jetzt scharf rechts abbiegen" and "Jetzt wenden". The arrival text SHALL be "In N Meter: <title>" and, below `nowMeters`, "Ziel erreicht: <title>"; without a title (nil or blank after trimming) "Ziel" replaces the title in the first form and ": <title>" is omitted in the second. When the position is not trusted, turn texts SHALL start with "Ungefähr " followed by the text with its first letter in lower case, and `isApproximate` SHALL be true for every instruction.

#### Scenario: Turn at a distance
- **GIVEN** the route (0,0), (10,0), (10,5) and progress 0
- **WHEN** the instruction is requested with a trusted position
- **THEN** `text` is "In 10 Meter rechts abbiegen"

#### Scenario: Turn is imminent
- **GIVEN** the same route and progress 8.5
- **WHEN** the instruction is requested
- **THEN** `text` is "Jetzt rechts abbiegen"

#### Scenario: Class wording
- **GIVEN** the slight, sharp and U-turn routes of the geometry requirement at progress 0
- **WHEN** the instructions are requested
- **THEN** the texts are "In 10 Meter leicht rechts halten", "In 10 Meter scharf rechts abbiegen" and "In 10 Meter wenden"

#### Scenario: Rounding and singular
- **GIVEN** the routes (0,0), (12.5,0), (12.5,5) and (0,0), (2.6,0), (2.6,5) at progress 0
- **WHEN** the instructions are requested
- **THEN** the texts are "In 13 Meter rechts abbiegen" and "In 3 Meter rechts abbiegen"; `GuidanceText.distance(1.0)` and `GuidanceText.distance(0.2)` return "1 Meter" and `GuidanceText.distance(12.4)` returns "12 Meter"

#### Scenario: Arrival
- **GIVEN** the route (0,0), (10,0), (10,5), title "Milch" and progress 9.6 and then 15
- **WHEN** the instructions are requested
- **THEN** the texts are "In 5 Meter: Milch" and "Ziel erreicht: Milch"; with title nil the texts are "In 5 Meter: Ziel" and "Ziel erreicht"

#### Scenario: Position not trusted
- **GIVEN** the route (0,0), (10,0), (10,5)
- **WHEN** the instructions at progress 0 and 8.5 and 9.6 are requested with `positionTrusted: false`
- **THEN** the texts are "Ungefähr in 10 Meter rechts abbiegen", "Ungefähr jetzt rechts abbiegen" and "In 5 Meter: Ziel", and `isApproximate` is true for all three

### Requirement: Legs may carry an area name from labelled shelves
`GuidanceLandmark.landmarks(from:config:)` SHALL build landmarks from layout elements whose `type` is `shelf`, `cooler` or `freezer` and whose label, trimmed, is not empty and not equal (ignoring case) to an entry of `config.ignoredLabels` (default "Leer"). The landmark point SHALL be the element centre (x plus width/2, y plus height/2; a missing size counts as 1). A leg SHALL be named after the landmark nearest to the leg midpoint if that distance is at most `landmarkMaxDistanceMeters` (2.5 m) and the leg is at least `landmarkMinLegMeters` (3.0 m) long; equal distances SHALL be decided by the smaller name, then by input order. The instruction `detailText` SHALL be "Entlang „<Name>“" when the leg ending at the current maneuver has a name and the distance is at least `detailMinMeters` (5.0 m), otherwise nil. No name SHALL be invented.

#### Scenario: Labelled shelf next to the leg
- **GIVEN** the route (0,0), (10,0), (10,5) and a shelf labelled "Backmittel" with centre (5,2)
- **WHEN** the instruction at progress 0 is requested
- **THEN** `detailText` is "Entlang „Backmittel“"; at progress 6 it is nil (distance 4 m is below 5 m)

#### Scenario: Landmark too far
- **GIVEN** the same route and a shelf with centre (5,3)
- **WHEN** the instruction at progress 0 is requested
- **THEN** `detailText` is nil

#### Scenario: Placeholder and unlabelled shelves are ignored
- **GIVEN** layout elements shelf "Leer", shelf "  leer ", shelf with label nil, shelf with label "  ", beacon "Backmittel", entrance "Backmittel"
- **WHEN** the landmarks are built
- **THEN** the list is empty

#### Scenario: Tie between two landmarks
- **GIVEN** shelves labelled "Konserven" and "Backmittel" with centres equally far from the leg midpoint
- **WHEN** the leg is named
- **THEN** the name is "Backmittel"

#### Scenario: Rotated shelf
- **GIVEN** a shelf at x 4, y 1, width 2, height 2, rotation 90, label "Öle & Essig"
- **WHEN** the landmark is built
- **THEN** its point is (5, 2)

### Requirement: The accessibility label is complete without the screen
`GuidanceInstruction.accessibilityLabel` SHALL consist of `text`, then `detailText` when present, then "Danach links abbiegen." or "Danach rechts abbiegen." when the step after the current one is a turn whose arc is at most `followUpMeters` (15.0 m) beyond the current maneuver (U-turn: "Danach wenden."; slight and sharp keep their words: "Danach leicht rechts halten.", "Danach scharf links abbiegen."), joined by ". " with exactly one final period. It SHALL NOT use abbreviations, arrows or symbols.

#### Scenario: Two turns in a row
- **GIVEN** the route (0,0), (10,0), (10,10), (0,10) and progress 0
- **WHEN** the instruction is requested
- **THEN** the label is "In 10 Meter rechts abbiegen. Danach rechts abbiegen."

#### Scenario: With area name
- **GIVEN** the same route and a landmark "Backmittel" at (5,2)
- **WHEN** the instruction is requested
- **THEN** the label is "In 10 Meter rechts abbiegen. Entlang „Backmittel“. Danach rechts abbiegen."

#### Scenario: Next turn far away
- **GIVEN** the route (0,0), (10,0), (10,20), (0,20) and progress 0
- **WHEN** the instruction is requested
- **THEN** the label is "In 10 Meter rechts abbiegen." without a follow-up

#### Scenario: Arrival has no follow-up
- **GIVEN** the arrival instruction "In 5 Meter: Milch"
- **WHEN** the label is built
- **THEN** it is "In 5 Meter: Milch."

### Requirement: Announcements are limited by a pure policy
`GuidanceAnnouncementPolicy.shouldAnnounce(_:)` SHALL return true when the step index differs from the last announced one, or when the distance has fallen to or below one of `announceAtMeters` (10.0 m and 3.0 m) that has not yet been announced for this step; on a step change it SHALL mark every band at or above the current distance as announced. It SHALL return false and keep its memory unchanged for an approximate instruction. `reset()` SHALL clear the memory. The policy SHALL use no clock.

#### Scenario: Walk towards a turn
- **GIVEN** a fresh policy and instructions for one step at distances 25, 9, 8, 2.9, 1
- **WHEN** `shouldAnnounce` is called in that order
- **THEN** the results are true, true, false, true, false

#### Scenario: First instruction already inside a band
- **GIVEN** a fresh policy and an instruction at distance 2.5
- **WHEN** it is announced and then the same step at distance 2.0
- **THEN** the results are true (marks both bands) and false

#### Scenario: Next step
- **GIVEN** the previous step was announced down to distance 1
- **WHEN** the instruction of the next step at distance 12 is passed
- **THEN** the result is true

#### Scenario: Not trusted
- **GIVEN** a fresh policy
- **WHEN** an approximate instruction is passed, then the same instruction trusted
- **THEN** the results are false and true

#### Scenario: Reset after a new route
- **GIVEN** a policy that has announced step 0
- **WHEN** `reset()` is called and the same instruction is passed again
- **THEN** the result is true

### Requirement: Guidance does not change positions, routes or thresholds
The guidance model SHALL NOT read or write the position pipeline, `NavigationSessionCore` state, rerouting, arrival detection or any threshold of existing behaviour. It SHALL NOT complete, skip or select a stop.

#### Scenario: Estimator and session code untouched
- **GIVEN** the change is implemented
- **WHEN** `git diff origin/eng/integration` is taken for `NavigationSessionCore.swift`, `PositioningPipeline.swift`, `PoseFusionService.swift`, `IndoorGraph.swift` and `StabilizedNavigationConfig.swift`
- **THEN** the diff is empty

#### Scenario: Existing tests unchanged
- **GIVEN** the change is implemented
- **WHEN** the existing `IndooroNavigationTests` run
- **THEN** they pass without any edit to an existing test file

### Requirement: The app shows the instruction and announces changes
The iOS app SHALL show the current `GuidanceInstruction` as a banner on the store map page while a route is active, with `text` and, when present, `detailText`, and SHALL set its accessibility label to `accessibilityLabel`. VoiceOver announcements SHALL be posted only when `GuidanceAnnouncementPolicy.shouldAnnounce` is true. The banner SHALL be hidden when there is no active route. The existing map summary, route line and user marker SHALL be unchanged.

#### Scenario: Active route
- **GIVEN** a tour with an active route and a trusted position
- **WHEN** the map page is shown
- **THEN** the banner shows the text of the current instruction and its accessibility label equals `accessibilityLabel`

#### Scenario: No route
- **GIVEN** no active route
- **WHEN** the map page is shown
- **THEN** no guidance banner is present

#### Scenario: New route after a reroute
- **GIVEN** an active route and an announced instruction
- **WHEN** `activeRoute` changes
- **THEN** the guidance route is rebuilt, the policy is reset and the next instruction can be announced
