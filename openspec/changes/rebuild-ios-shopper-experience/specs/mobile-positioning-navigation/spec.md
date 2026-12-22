# mobile-positioning-navigation delta

## ADDED Requirements

### Requirement: Every shown position carries its source
The iOS app SHALL publish exactly one shopper position with a source (`beacon`, `manual` for a tap, `anchor` for a scanned QR code, `simulated`) and a trust flag. A position the shopper set SHALL stay in place until a trusted beacon position replaces it or another store becomes active.

#### Scenario: Weak beacon signal after a tap
- **GIVEN** the shopper tapped „Ich bin hier“
- **WHEN** the estimator delivers a point below the trust threshold
- **THEN** the position keeps the tapped point and the source `manual`

### Requirement: Simulated walk is separate from positioning
DEBUG builds of the iOS app SHALL offer the mode „Simulation“, which moves the position with 1.2 m/s along the active route and waits at the active stop until it is completed or skipped. In this mode radio and compass SHALL be off, the source SHALL be `simulated` and the map SHALL say „Simulierter Standort“. The mode SHALL NOT start while a recording or a study task runs, a recording SHALL NOT start while the mode is on, and a study task SHALL end the mode before it starts. Leaving the mode SHALL remove the simulated position at once. Release builds SHALL NOT contain the simulated walk.

#### Scenario: Simulated tour
- **GIVEN** a DEBUG build, a running tour and the mode „Simulation“
- **WHEN** the simulated position reaches the active stop
- **THEN** it stays there, the arrival suggestion appears, and it walks on after the stop is completed

#### Scenario: Leaving the simulation
- **GIVEN** a simulated position is shown
- **WHEN** the mode changes to „Ohne Ortung“
- **THEN** no position is shown and the route starts at the entrance
