## MODIFIED Requirements

### Requirement: Route guidance is a map line, not turn-by-turn MVP
The mobile navigation MVP SHALL draw a route line from the current customer position to the product target and SHALL NOT require spoken or textual turn-by-turn instructions as baseline behavior. The app MAY additionally show a textual instruction and a VoiceOver label generated from the same route geometry as defined by the capability `navigation-guidance`; this layer is additive, SHALL NOT replace the route line, and SHALL NOT influence route calculation, recalculation or stop completion.

#### Scenario: Product route is available
- **GIVEN** the user has selected a product with a resolved target location
- **WHEN** the app calculates a route
- **THEN** the customer sees a route line on the store map from Blue Dot to target

#### Scenario: Turn-by-turn is requested
- **GIVEN** a future change requests turn-by-turn arrows or instructions
- **WHEN** that change is proposed
- **THEN** it must define instruction generation, UI behavior, and recalculation rules before implementation

#### Scenario: Textual instruction accompanies the line
- **GIVEN** an active route and the guidance layer of `navigation-guidance`
- **WHEN** the map page is shown
- **THEN** the route line is drawn exactly as without the layer and the instruction text is shown in addition, never instead
