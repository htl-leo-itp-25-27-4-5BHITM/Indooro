# mobile-positioning-navigation delta

## RENAMED Requirements

- FROM: `### Requirement: Debug tracking mode disables radio positioning`
- TO: `### Requirement: Positioning off disables radio positioning`

## MODIFIED Requirements

### Requirement: Positioning off disables radio positioning
WHEN tracking mode switches to „Ohne Ortung“, the iOS app SHALL stop iBeacon ranging, BLE scanning, and heading updates, SHALL clear all beacon measurements and buffers, SHALL disable „Tippen setzt Ziel“, SHALL leave low confidence, SHALL clear the status message, and SHALL keep a position that the shopper did not set visible but untrusted. WHEN tracking mode switches back to „Mit Ortung“, scanning and ranging SHALL be reconfigured.

#### Scenario: Demo without hardware
- **GIVEN** no beacons are installed
- **WHEN** the presenter switches to „Mit Ortung“, back to „Ohne Ortung“ and taps the map
- **THEN** the tap sets the position and routes can be demonstrated

### Requirement: Mobile layout can fall back when network is unavailable
The mobile app SHALL keep the map usable during short network failures by using the persisted store selection, the cached floor plan, a saved layout version, or bundled layout JSON when server layout retrieval fails.

> **Status 2026-12-22 — PARTLY MET:** `StoreContext.layoutNotice` marks an offline copy and a server substitute, but not the bundled plan; a store is loaded from server or cache only, the version history and the bundle serve only the plan without a store, and on a first start offline the store picker hides the map. Tracked: KI-27.

#### Scenario: Current server layout loads
- **GIVEN** the mobile app can reach the backend
- **WHEN** it opens the active store map
- **THEN** it loads the current server layout

#### Scenario: Network is unavailable
- **GIVEN** the mobile app cannot reach the backend during startup
- **WHEN** it needs a map for customer navigation
- **THEN** it uses the best available cached, historical, or bundled layout fallback and clearly distinguishes fallback state

### Requirement: Applied layouts are cached per store
WHEN a store layout or the default layout is applied from the server, the iOS app SHALL persist the layout response as JSON in `Application Support/LayoutCache/<storeId>.json` or `default.json`, excluded from device backup, together with the time it was saved. WHEN a later server request for the same store or the default layout fails, the app SHALL apply the cached copy before falling back to history or the bundled layout and SHALL describe it with the notice „Offline-Kopie vom <Datum>“ next to the store name.

#### Scenario: Store opened offline
- **GIVEN** the layout of store S was applied yesterday
- **WHEN** store S is selected while offline
- **THEN** yesterday's layout is shown with „Offline-Kopie vom <Datum>“

#### Scenario: No cached copy exists
- **GIVEN** store T was never loaded
- **WHEN** store T is selected while offline
- **THEN** the store-layout failure behavior applies

### Requirement: Position without a solution ages out to an unknown state
The iOS positioning pipeline SHALL report for every tick a display state: live (a projected point of this tick), last known (no solution this tick, the last live point is not older than the position hold time, with its age), or unknown (no solution and the last live point is older than the hold time, or no live point exists). The default hold time SHALL be 6.0 s (provisional). WHEN the state changes from last known to unknown, the pipeline SHALL reset the estimator and the solver seed once, so that the first following solution is accepted without jump-gate hold and without smoothing from the stale estimate. The live app SHALL clear the displayed user position and the raw solver position in state unknown (so that no marker is drawn), SHALL NOT mark a last-known or unknown position as trusted, and SHALL show the status „Position unbekannt - Standort setzen oder QR-Code scannen“ in state unknown. The replay SHALL report `unknownSeconds` and `maxLastKnownSeconds`.

> **Status 2026-12-22 — PARTLY MET:** without a position the map chip reads „Standort unbekannt“ (`MapPositionChip.title`), so the status text „Position unbekannt - Standort setzen oder QR-Code scannen“ set by the core is not shown on the map. Tracked: KI-30.

#### Scenario: Short dropout stays last known
- **GIVEN** a position was live at t = 100.0 s and all beacons fall silent
- **WHEN** ticks run until t = 105.0 s
- **THEN** every tick in between has state last known with the point of t = 100.0 s and its age, and the displayed position is not cleared

#### Scenario: Long dropout becomes unknown
- **GIVEN** a position was live at t = 100.0 s and all beacons stay silent
- **WHEN** the tick at t = 106.4 s runs
- **THEN** its state is unknown, the displayed user position is cleared, and `maxLastKnownSeconds` is at most 6.0

#### Scenario: Recovery after unknown
- **GIVEN** the state is unknown and the stale estimate lies 20 m away from the true position
- **WHEN** four beacons become audible and the first solution is computed
- **THEN** the estimate equals that solved point on the same tick (no hold, no smoothing from the old point) and the state is live

#### Scenario: Manual position during unknown
- **GIVEN** the state is unknown
- **WHEN** the customer sets the position manually or scans an anchor
- **THEN** the manual position is shown as before and the unknown status text disappears

## ADDED Requirements

### Requirement: A manual position ends with the next finished stop
A position the shopper set by tap or QR code SHALL stay trusted across untrusted ticks until a trusted tick replaces it, another store opens, or a tour stop is finished. WHEN a stop is finished while such a position holds, the app SHALL drop the position and start the next route at the finished stop; „Rückgängig“ SHALL bring the position back. A skipped stop SHALL NOT end the position.

#### Scenario: Position set before the first stop
- **GIVEN** positioning is „Ohne Ortung“, the shopper has set the position and a tour with three stops is active
- **WHEN** the shopper finishes the first stop
- **THEN** no position marker is shown and the route and distance start at the first stop

### Requirement: Every shown position carries its source
The iOS app SHALL publish exactly one shopper position with a source (`beacon`, `manual` for a tap, `anchor` for a scanned QR code, `simulated`) and a trust flag. A position the shopper set SHALL stay in place until a trusted beacon position replaces it or another store becomes active.

#### Scenario: Weak beacon signal after a tap
- **GIVEN** the shopper tapped „Ich bin hier“
- **WHEN** the estimator delivers a point below the trust threshold
- **THEN** the position keeps the tapped point and the source `manual`

### Requirement: Simulated walk is separate from positioning
DEBUG builds of the iOS app SHALL offer the mode „Simulation“, which moves the position with 1.2 m/s along the active route and waits at the active stop until it is completed or skipped. In this mode radio and compass SHALL be off, the source SHALL be `simulated` and the map SHALL say „Simulierter Standort, keine Messung“. The mode SHALL NOT start while a recording or a study task runs, a recording SHALL NOT start while the mode is on, and a study task SHALL end the mode before it starts. Leaving the mode SHALL remove the simulated position at once. Release builds SHALL NOT contain the simulated walk.

#### Scenario: Simulated tour
- **GIVEN** a DEBUG build, a running tour and the mode „Simulation“
- **WHEN** the simulated position reaches the active stop
- **THEN** it stays there, the arrival suggestion appears, and it walks on after the stop is completed

#### Scenario: Leaving the simulation
- **GIVEN** a simulated position is shown
- **WHEN** the mode changes to „Ohne Ortung“
- **THEN** no position is shown and the route starts at the entrance
