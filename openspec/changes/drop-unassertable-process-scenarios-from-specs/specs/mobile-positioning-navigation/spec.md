## MODIFIED Requirements

### Requirement: Blue Dot requires enough fresh beacon data
The mobile app SHALL display a trusted Blue Dot only when enough fresh beacon measurements exist for a position solution, with three usable beacons as the MVP threshold for triangulation/trilateration. The app MAY show an approximate radius or proximity state when fewer than three usable beacons are visible; such a state SHALL NOT claim an exact aisle-side position. This is a constraint on any such state, not a statement that one exists.

#### Scenario: Three usable beacons are visible
- **GIVEN** at least three active layout beacons have fresh measurements
- **WHEN** the mobile app computes position
- **THEN** the Blue Dot can be updated from the solved estimate and confidence

#### Scenario: Fewer than three usable beacons are visible
- **GIVEN** only one or two usable beacons are visible
- **WHEN** the mobile app computes position for MVP navigation
- **THEN** it must not present the position as a fully trusted Blue Dot

### Requirement: Route guidance is a map line, not turn-by-turn MVP
The mobile navigation MVP SHALL draw a route line from the current customer position to the product target and SHALL NOT require spoken or textual turn-by-turn instructions as baseline behavior. A change that adds turn-by-turn arrows or instructions as baseline behaviour SHALL define instruction generation, UI behaviour and recalculation rules in its proposal before implementation; this is a proposal rule, checked in review, not an app behaviour.

#### Scenario: Product route is available
- **GIVEN** the user has selected a product with a resolved target location
- **WHEN** the app calculates a route
- **THEN** the customer sees a route line on the store map from Blue Dot to target
