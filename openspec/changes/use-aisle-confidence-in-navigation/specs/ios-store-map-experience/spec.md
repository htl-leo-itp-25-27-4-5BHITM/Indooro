## MODIFIED Requirements

### Requirement: Untrusted positions are rendered as degraded
WHILE the tracking mode is beacon and the position quality state is degraded, the indoor map SHALL NOT draw the precise user marker or its heading arrow and SHALL extend the existing uncertainty ring into a halo at the displayed position whose radius is the spread radius clamped to 2.0–10.0 m (filled circle with 18 % accent opacity and a dashed outline), SHALL expose the halo to VoiceOver as „Standort ungefähr, Genauigkeit etwa <n> Meter“ with `n` rounded up to whole metres, and SHALL show a banner with the current navigation status message or „Position ungenau“ and the action „Position setzen“. WHILE the state is unknown, the map SHALL draw neither marker nor halo and SHALL show the banner with the unknown-position message. WHILE the state is tracking the map SHALL draw the precise marker without halo and without banner. WHEN „Position setzen“ is tapped, the app SHALL disable „Tap setzt Ziel“ so that the next map tap calibrates the position.

#### Scenario: Two beacons visible
- **GIVEN** only two beacons have fresh measurements on the trilateration strategy so that the state is degraded
- **WHEN** the map renders the position
- **THEN** no precise marker is drawn, a halo is drawn, and the banner „Position ungenau“ is shown

#### Scenario: Wide spread with high confidence
- **GIVEN** the gridBayes strategy reports spread 4.6 m and confidence 0.8
- **WHEN** the map renders the position
- **THEN** a halo of 4.6 m radius is drawn and the VoiceOver label says „Standort ungefähr, Genauigkeit etwa 5 Meter“

#### Scenario: Confidence recovers
- **GIVEN** the banner is shown
- **WHEN** the state returns to tracking
- **THEN** the precise marker is drawn fully opaque and the banner and halo disappear

#### Scenario: Debug mode
- **GIVEN** tracking mode is „Debug (ohne Beacons)“
- **WHEN** the customer calibrates the position by tap
- **THEN** the marker is drawn fully opaque without banner or halo

#### Scenario: Unknown position
- **GIVEN** the state is unknown
- **WHEN** the map renders
- **THEN** neither marker nor halo is drawn and the banner offers „Position setzen“

## ADDED Requirements

### Requirement: Degraded and unknown positions fall back to the shelf description
WHILE a tour or single target is active and the position quality state is degraded or unknown, the tour panel and the target card SHALL show the shelf description of the active stop (primary text and detail as defined by „Shelf location is described in customer words“) prominently under the heading „So findest du es:“, and the route line SHALL stay visible.

#### Scenario: Degraded during a tour
- **GIVEN** an active stop with the shelf label „Gang 4 · links · Backzutaten“ and layout code `800/1/3/2`, and the state is degraded
- **WHEN** the tour panel is shown
- **THEN** it shows „So findest du es:“, „Gang 4 · links · Backzutaten“ and „3. Boden von unten · Position 2“, and the route line is drawn

#### Scenario: Tracking
- **GIVEN** the state is tracking
- **WHEN** the tour panel is shown
- **THEN** the heading „So findest du es:“ is not shown
