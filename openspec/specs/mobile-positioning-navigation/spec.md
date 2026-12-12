# mobile-positioning-navigation Specification

## Purpose
Defines iOS customer positioning and route guidance behavior, including iBeacon/iBKS beacon anchors, Blue Dot confidence, sensor smoothing, route-line guidance, live rerouting, offline layout fallback, and mobile platform scope.
## Requirements
### Requirement: iOS positioning uses configured beacon anchors
The mobile app SHALL derive customer position from beacons placed in the active layout and SHALL treat each beacon anchor as a known map coordinate with UUID and optional major/minor identifiers.

#### Scenario: Layout contains positioned beacons
- **GIVEN** the active layout contains beacon elements with map coordinates and identifiers
- **WHEN** the mobile app loads the layout
- **THEN** the app can build the beacon anchor set used for positioning

#### Scenario: Beacon identity is incomplete
- **GIVEN** a layout beacon element lacks a usable UUID or required identifier
- **WHEN** the mobile app configures scanning
- **THEN** that element is not used as a reliable positioning anchor

### Requirement: iBeacon ranging is the primary BLE mode for MVP
The mobile app SHALL support iBeacon ranging for the Accent Systems iBKS USB beacon setup and MAY keep generic BLE RSSI scanning as a fallback/debug mode.

> **Status 2026-12-12 — PARTLY MET:** ranging, BLE scanning, heading and the position tick run only after the user selects „Mit Ortung“ in the settings: `BeaconManager.trackingMode` starts as `.debugNoBeacons` (title „Ohne Ortung“) and only `setTrackingMode(.beacon)` from the `StoreMapPage` settings binding switches it; nothing enables it automatically. Tracked: none.

#### Scenario: iBeacon-capable hardware is configured
- **GIVEN** iBKS USB beacons are configured as iBeacon transmitters
- **WHEN** the mobile app scans in normal customer mode
- **THEN** it matches ranged beacons by UUID and major/minor where available

#### Scenario: Ranging cannot be started
- **GIVEN** iBeacon ranging is unavailable because permissions or platform state block it
- **WHEN** the mobile app starts positioning
- **THEN** it exposes a clear positioning status instead of silently showing a trusted Blue Dot

### Requirement: Blue Dot requires enough fresh beacon data
The mobile app SHALL display a trusted Blue Dot only when enough fresh beacon measurements exist for a position solution, with three usable beacons as the MVP threshold for triangulation/trilateration, and SHALL NOT present a position that is older than the hold time as the current position (see „Position without a solution ages out to an unknown state“). The app MAY show an approximate radius or proximity state when fewer than three usable beacons are visible; such a state SHALL NOT claim an exact aisle-side position. This is a constraint on any such state, not a statement that one exists.

#### Scenario: Three usable beacons are visible
- **GIVEN** at least three active layout beacons have fresh measurements
- **WHEN** the mobile app computes position
- **THEN** the Blue Dot can be updated from the solved estimate and confidence

#### Scenario: Fewer than three usable beacons are visible
- **GIVEN** only one or two usable beacons are visible
- **WHEN** the mobile app computes position for MVP navigation
- **THEN** it must not present the position as a fully trusted Blue Dot

### Requirement: Positioning is smoothed and confidence-aware
The mobile app SHALL smooth noisy radio measurements and sensor signals so the displayed position remains stable while still responding to real movement.

> **Status 2026-12-12 — NOT WIRED:** the motion-aided mode exists in the core (`MotionConfig.motionAided = false`, `PositioningPipeline` step and heading observations) but the app never enables it and never calls `observe(MotionObservation)`; `BeaconManager.startMotionUpdates` feeds only the displayed heading. Tracked: improve-positioning-with-motion.

#### Scenario: RSSI measurements fluctuate
- **GIVEN** beacon RSSI values fluctuate while the user is stationary
- **WHEN** the mobile app updates the displayed position
- **THEN** the per-beacon time-constant filter, the confidence-weighted estimate smoothing, the jump gate and the projection onto the walkable graph reduce visible Blue Dot jitter

#### Scenario: Sensor data is available
- **GIVEN** motion, heading, or step-like sensor data is available on the device
- **WHEN** recent beacon estimates are stale or noisy
- **THEN** the position is not predicted from sensor data between ticks; step and heading data may influence the estimate only through the motion-aided mode (`MotionConfig.motionAided`, default off), and no customer position is stored server-side

### Requirement: Positioning quality targets are explicit
The mobile app SHALL define positioning quality by the metrics of the positioning benchmark (correct-aisle rate, wrong-aisle rate, jump rate, failure rate, time to first fix; median, P90 and P95 error as secondary figures) and SHALL NOT promise an absolute metre accuracy before a benchmark baseline and recorded field walks exist. Stationary Blue Dot jitter and movement smoothness SHALL be reported by replay metrics (`projectedJumps`, `maxProjectedStepMeters`, lag), and movement SHALL stay smooth enough for mid-range phones. Numeric targets SHALL be added by an OpenSpec delta that cites the baseline they are derived from.

#### Scenario: Position estimate is stable enough
- **GIVEN** beacon coverage and layout calibration are adequate
- **WHEN** the customer stands still in the market
- **THEN** the replay of the recording reports the stationary jitter metric and the value is compared with the committed baseline

#### Scenario: Position quality is insufficient
- **GIVEN** confidence drops below the navigation threshold
- **WHEN** the app would otherwise draw precise guidance
- **THEN** it shows degraded/low-confidence behavior instead of over-promising exact position

### Requirement: Route guidance is a map line, not turn-by-turn MVP
The mobile navigation MVP SHALL draw a route line from the current customer position to the product target and SHALL NOT require spoken or textual turn-by-turn instructions as baseline behavior. A change that adds turn-by-turn arrows or instructions as baseline behaviour SHALL define instruction generation, UI behaviour and recalculation rules in its proposal before implementation; this is a proposal rule, checked in review, not an app behaviour.

#### Scenario: Product route is available
- **GIVEN** the user has selected a product with a resolved target location
- **WHEN** the app calculates a route
- **THEN** the customer sees a route line on the store map from Blue Dot to target

### Requirement: Routes recalculate when the user leaves the path
The mobile app SHALL support live route recalculation when the user's projected position has remained meaningfully off the current route, using the single off-route rule of the navigation session (distance threshold and hold time while confidence is not low) and without any cooldown or alternative-route gate.

#### Scenario: User deviates from route
- **GIVEN** an active route exists and the user has moved away from it
- **WHEN** the distance from user position to route exceeds the configured threshold for the configured hold time while confidence is not low
- **THEN** the app rebuilds the route to the active stop from the projected position

#### Scenario: User briefly jitters off route
- **GIVEN** radio jitter briefly places the user outside the route
- **WHEN** the off-route condition does not persist long enough
- **THEN** the app keeps the current route to avoid battery waste and visual churn

### Requirement: Mobile layout can fall back when network is unavailable
The mobile app SHALL keep the map usable during short network failures by using persisted layout selection, recently known layout versions, or bundled layout JSON when server layout retrieval fails.

#### Scenario: Current server layout loads
- **GIVEN** the mobile app can reach the backend
- **WHEN** it opens the active store map
- **THEN** it loads the current server layout or the selected version

#### Scenario: Network is unavailable
- **GIVEN** the mobile app cannot reach the backend during startup
- **WHEN** it needs a map for customer navigation
- **THEN** it uses the best available cached, historical, or bundled layout fallback and clearly distinguishes fallback state

### Requirement: Product search requires network while map display can survive outages
The mobile experience SHALL treat product search as online behavior while allowing already available map data to remain visible during short connectivity loss.

#### Scenario: Search is online
- **GIVEN** the customer enters a product query
- **WHEN** the mobile app searches the catalog
- **THEN** the app calls the public backend search endpoint and handles unavailable network as a search error

#### Scenario: Map is already loaded
- **GIVEN** a layout has already been loaded or cached
- **WHEN** the network is lost temporarily
- **THEN** the map remains visible for orientation even if new catalog searches cannot complete

### Requirement: Mobile platform scope is iOS first
The mobile app SHALL treat iOS 18.5 or later on iPhone and iPad as the current primary platform baseline, matching the deployment target of the canonical Xcode project, and SHALL treat Android parity as future scope unless explicitly specified.

#### Scenario: iOS app is built
- **GIVEN** the current app is Swift/SwiftUI and uses Apple BLE/location APIs
- **WHEN** mobile behavior is changed
- **THEN** iOS constraints and permissions are addressed first and the change remains buildable with deployment target iOS 18.5

#### Scenario: Older iOS support is requested
- **GIVEN** a stakeholder asks for iOS versions below 18.5
- **WHEN** the change is proposed
- **THEN** it must list every API used by the app that requires iOS 17 or later and define replacements before lowering the deployment target

#### Scenario: Android support is requested
- **GIVEN** a future change asks for Android parity
- **WHEN** the change is proposed
- **THEN** it must define Android-specific BLE, permission, layout, and routing requirements

### Requirement: Positioning pipeline parameters have documented defaults
The iOS positioning and navigation pipeline SHALL read all tuning values from one `StabilizedNavigationConfig` value whose defaults are: update interval 0.35 s, warm-up 1.2 s, stale measurement age 2.0 s, position hold time 6.0 s, minimum beacons for a solution 3, distance clamp 0.35–11.0 m, path-loss exponent 2.8, default reference RSSI (TX power) −72 dBm, distance filter kind „time constant“ with a time constant of 2.0 s, solver residual scale 0.85 m, solver damping 0.55; estimator smoothing 0.46 at full confidence and 0.18 at zero confidence, maximum plausible speed 2.5 m/s, jump margin 0.85 m, 3 jump confirmations, jump cluster radius 1.275 m; route turn penalty 1.5; progress backtrack tolerance 3.0 m; off-route distance 4.0 m and off-route hold 2.5 s; 2-opt minimum gain 0.01 m and at most 50 passes; confidence low threshold 0.35 and recovery threshold 0.55. Values that have not yet been calibrated from recorded store walks SHALL be marked as provisional in a code comment next to the value.

#### Scenario: A tuning value is changed
- **GIVEN** replay of recorded store walks suggests a different off-route hold time
- **WHEN** the value is changed
- **THEN** it is changed in `StabilizedNavigationConfig`, its provisional marker is updated, and this requirement is updated by an OpenSpec delta

#### Scenario: Removed tuning values are gone
- **GIVEN** the pipeline has been simplified
- **WHEN** a developer searches `StabilizedNavigationConfig`
- **THEN** no display update interval, display smoothing, iBeacon accuracy blend, accuracy jump clamp, map-matcher weight, prediction, reroute cooldown, minimum reroute movement, or route replacement relevance value exists

### Requirement: RSSI samples are windowed and filtered per beacon
WHILE tracking mode is beacon and the warm-up has elapsed, the iOS app SHALL, on every update tick, process the buffered RSSI samples of each layout beacon whose RSSI source is selected by keeping at most the last 12 samples, dropping the minimum and maximum WHEN at least five samples exist, averaging the rest, smoothing the average in dB with a time-constant filter that belongs only to this beacon and the RSSI source, converting the smoothed value to meters with `10^((reference − rssi) / (10 · 2.8))` clamped to 0.35–11 m, where `reference` is the per-beacon reference RSSI defined by „Per-beacon reference RSSI has a defined precedence“, and computing a quality score `0.42 · stability + 0.33 · sampleCount + 0.25 · freshness`. The time-constant filter SHALL update with gain `1 − exp(−dt / tau)` where `dt` is the time since its previous update (limited to the stale age) and `tau` is the configured time constant. RSSI values 0 and 127 SHALL be ignored. A beacon without samples for longer than the stale age SHALL be reset to zero distance and zero quality, and its RSSI filter SHALL be reset. The legacy fixed-gain Kalman filter SHALL be used only WHEN the filter kind is configured as „kalman“.

#### Scenario: Five noisy samples
- **GIVEN** samples −70, −72, −90, −71, −55 for one beacon whose RSSI source is selected
- **WHEN** the tick processes them
- **THEN** −90 and −55 are dropped and the average of −72, −71, −70 is used

#### Scenario: Beacon disappears
- **GIVEN** a beacon has not been seen for 2.5 seconds
- **WHEN** the next tick runs
- **THEN** its filters are reset and it no longer contributes to the solution

#### Scenario: Step response does not depend on the update rate
- **GIVEN** the RSSI filter has converged at −70 dB and `tau` is 2.0 s
- **WHEN** the input steps to −80 dB and is sampled once with dt = 2.0 s
- **THEN** the filtered value is −76.32 dB (63.2 % of the step) within 0.01 dB, and the same step sampled in four updates of dt = 0.5 s reaches the same value within 0.01 dB

### Requirement: iBeacon ranging measurements are stabilized
WHEN CoreLocation ranges a layout beacon with negative RSSI and a finite positive accuracy, the iOS app SHALL clamp the accuracy to 0.35–11 m, SHALL smooth `10 · log10(accuracy)` with a time-constant filter that belongs only to this beacon and the ranging source (same gain rule and time constant as the RSSI filter), SHALL store `10^(smoothed / 10)` meters as the beacon distance without any further blending or jump clamping, and SHALL compute quality as `0.42 · signal + 0.38 · distance + 0.20 · proximity` with proximity weights immediate 1.0, near 0.8, far 0.28, unknown 0.05. WHEN the filter kind is configured as „kalman“, the fixed-gain Kalman filter (process noise 0.02, measurement noise 4.0) SHALL be applied to the distance instead.

#### Scenario: Accuracy jumps from 2 m to 8 m
- **GIVEN** the ranging filter of a beacon has converged at 2.0 m and `tau` is 2.0 s
- **WHEN** ranging reports 8.0 m once after 1.0 s
- **THEN** the stored distance is `10^((10·log10(2) + (1 − exp(−0.5)) · (10·log10(8) − 10·log10(2))) / 10)` = 3.45 m within 0.01 m and no 18 % step limit or second blend is applied

### Requirement: Layout beacons are matched by identity with numeric fallback
The iOS app SHALL match a ranged or advertised iBeacon to a layout beacon by exact UUID, major, and minor. IF no exact match exists THEN the app SHALL consider only layout beacons whose UUID equals the UUID of the received beacon and SHALL match among them a layout beacon whose label ends with an integer equal to both major and minor, then equal to minor, then equal to major. A layout beacon without a UUID SHALL never be matched by the numeric fallback. WHEN a layout beacon lacks major or minor, the trailing integer of its label SHALL be used as default. A received iBeacon that matches no layout beacon SHALL NOT contribute to the position and SHALL be counted per identity for the debug status. Advertisements whose local name contains „Indooro“ SHALL additionally be recorded as samples under that name only WHEN the frame carries no iBeacon identity. One implementation (`BeaconCatalog.match`) SHALL be used by the live app and by the positioning engine.

#### Scenario: Layout lacks major and minor
- **GIVEN** a layout beacon labeled „Beacon 3“ with UUID U but no major/minor
- **WHEN** a beacon with UUID U, major 3, and minor 3 is ranged
- **THEN** the measurement is assigned to „Beacon 3“ as a fallback match

#### Scenario: Foreign UUID with colliding minor
- **GIVEN** a layout beacon labeled „Indooro3“ with UUID U and a ranged beacon with UUID V ≠ U, major 9, minor 3
- **WHEN** the beacon is ranged
- **THEN** the match result is unmatched, no measurement is stored for „Indooro3“, and the identity (V, 9, 3) is counted in the unmatched list

#### Scenario: Layout beacon without UUID
- **GIVEN** a layout beacon labeled „Indooro3“ without UUID
- **WHEN** any ranged beacon with minor 3 is received
- **THEN** the match result is unmatched

#### Scenario: Foreign beacon advertises a layout name
- **GIVEN** a BLE frame with iBeacon identity (V, 9, 3) that matches no layout beacon and the local name „Indooro3“
- **WHEN** the frame is processed
- **THEN** no sample is recorded under „Indooro3“

### Requirement: Position solution combines solver and tracking confidence
WHEN at least three usable measurements exist, the iOS app SHALL solve the position by weighted Gauss-Newton trilateration with at most 10 iterations inside the layout bounds, SHALL use the refined point WHEN its residual is at most 0.05 m worse than the residual of the weighted centroid and the weighted centroid otherwise, and SHALL compute the final confidence as `0.45 · trackingConfidence + 0.55 · solverConfidence`, where tracking confidence weights beacon count 0.30, mean quality 0.30, freshness 0.20, and proximity 0.20, and solver confidence weights count, geometry, quality, and residual with 0.24, 0.28, 0.24, and 0.24.

#### Scenario: Only two beacons are fresh
- **GIVEN** two usable measurements
- **WHEN** a tick runs
- **THEN** no solved position is published and the confidence equals the tracking confidence

### Requirement: Displayed position suppresses implausible jumps
The iOS position estimator SHALL evaluate every solved point at the update tick rate, SHALL hold a solved point that is farther than `maxPlausibleSpeed · dt + jumpMargin` from the current estimate, where `dt` is the time since the last accepted solved point, and SHALL accept held points only WHEN `jumpConfirmations` consecutive held points lie within `jumpClusterRadius` of each other. The displayed position SHALL be the projected position of the latest estimate and SHALL be published on every estimator update without an additional time, distance, or smoothing gate; visual smoothness SHALL come from marker animation only.

#### Scenario: Single outlier
- **GIVEN** the estimate is at 5 m / 5 m
- **WHEN** one solved point at 15 m / 5 m arrives followed by solved points near 5 m / 5 m
- **THEN** the estimate and the displayed position never move toward 15 m / 5 m

#### Scenario: Confirmed relocation
- **GIVEN** the estimate is at 5 m / 5 m
- **WHEN** three consecutive solved points arrive near 15 m / 5 m within 1.275 m of each other
- **THEN** the third point is accepted and the estimate starts moving toward 15 m / 5 m

#### Scenario: Normal walking is not held
- **GIVEN** solved points advance 0.45 m per 0.35 s tick along an aisle
- **WHEN** the estimator processes them
- **THEN** no point is held and the displayed position is updated on every tick

### Requirement: Manual calibration resets the pipeline at a walkable point
WHEN the customer sets the position manually or requests recalibration at the current estimate, the iOS app SHALL project the given point onto the nearest walkable point, SHALL reset the estimator to the projected point, SHALL clear any held jump candidates, SHALL let the navigation session rebuild only the route to the active stop from that point without changing the planned stop order, SHALL publish the projected point as both raw and displayed position, SHALL clear the heading, and SHALL emit a manual calibration event with an increasing revision.

#### Scenario: Calibration during route guidance
- **GIVEN** a tour with active stop „Molkerei“ and a route to it exists
- **WHEN** the customer calibrates at a new point
- **THEN** the route to „Molkerei“ is rebuilt from the projected point, the active stop and stop order are unchanged, and the AR view receives the new calibration revision

### Requirement: Debug tracking mode disables radio positioning
WHEN tracking mode switches to „Debug (ohne Beacons)“, the iOS app SHALL stop iBeacon ranging, BLE scanning, and heading updates, SHALL clear all beacon measurements and buffers, SHALL disable „Tap setzt Ziel“, SHALL leave low confidence, and SHALL clear the status message. WHEN tracking mode switches back to „Beacon“, scanning and ranging SHALL be reconfigured.

#### Scenario: Demo without hardware
- **GIVEN** no beacons are installed
- **WHEN** the presenter selects the debug mode and taps the map
- **THEN** the tap calibrates the user position and routes can be demonstrated

### Requirement: Heading uses compass first and movement second
WHILE tracking mode is beacon and location is authorized, the iOS app SHALL receive compass headings with a 1-degree filter, SHALL map a true (or magnetic) bearing θ to map heading `π − θ` assuming the layout's negative y-axis points north, SHALL mark the heading reliable only WHILE compass accuracy is between 0 and 25 degrees, SHALL fall back to a movement heading derived from solved positions that moved more than 0.12 m within the last 1.4 s, SHALL smooth the displayed heading with alpha 0.24, and SHALL request the system calibration prompt WHEN compass accuracy is unknown or worse than 20 degrees.

#### Scenario: Compass is disturbed
- **GIVEN** compass accuracy is 40 degrees
- **WHEN** the heading is published
- **THEN** `isUserHeadingReliable` is false and the calibration prompt may be shown

### Requirement: Walkable graph is derived from the layout grid
WHEN a layout is applied, the iOS app SHALL build a one-meter grid graph over `gridWidth × gridHeight`, SHALL block every cell whose center lies inside, or whose area is crossed by the edges of, the footprint of every element except the non-blocking types of the capability `spatial-store-model` (`beacon`, `entrance`, `anchor`, `poi`), where the footprint is the rectangle `x, y, max(width, 1), max(height, 1)` rotated by `rotation` degrees around its center, SHALL create a node at each free cell center, SHALL connect horizontally and vertically adjacent free nodes with cost 1, and SHALL find routes with A* (with the turn penalty of „Route search is deterministic and turn-averse“) between the nearest nodes to start and destination, prefixing the polyline with the start point and suffixing it with the destination.

> **Status 2026-12-12 — PARTLY MET:** `IndoorGraphBuilder.footprintCells` exempts only `beacon`, `entrance` and `anchor` elements, so a `poi` element blocks cells in the iOS graph although `spatial-store-model` says it must not (registered as a known divergence in `SpatialGridVectorTests`). Tracked: none.

#### Scenario: Destination is inside a shelf
- **GIVEN** the destination is a shelf center whose cells are blocked
- **WHEN** a route is requested
- **THEN** the route ends at the nearest free node and the polyline's last point is the shelf center

#### Scenario: No path exists
- **GIVEN** start and destination are in disconnected free areas
- **WHEN** a route is requested
- **THEN** no route is published and the route line is cleared

#### Scenario: Shelf rotated by 90 degrees
- **GIVEN** a 4 m × 1 m shelf at x=2, y=2 with `rotation: 90`
- **WHEN** the graph is built
- **THEN** the blocked cells form a vertical 1 × 4 strip centered at 4 m / 2.5 m instead of a horizontal strip

### Requirement: Product target resolves to the first matching shelf
WHEN a product becomes the navigation target or a shopping item is resolved to a stop, the iOS app SHALL split the layout code by „/“, SHALL require at least two segments with a numeric second segment, SHALL select the first non-beacon layout element whose category base (the category text before the first „/“) equals the first segment exactly and whose effective meter equals the second segment WHEN the element defines a meter, and SHALL use the element center as destination. IF no element matches, the single target SHALL be cleared together with its route, and the shopping item SHALL be listed as unresolved. WHEN the active store changes or a store layout fails to load, the route target SHALL be cleared.

#### Scenario: Product with meter
- **GIVEN** elements with categories `520/1` and `520/2`
- **WHEN** a product with layout code `520/2/3/1` becomes the target
- **THEN** the destination is the center of the `520/2` element

#### Scenario: Category prefix does not match
- **GIVEN** the only shelf has category `310`
- **WHEN** a product with layout code `31/1/1/1` becomes the target
- **THEN** no shelf matches and the target and route are cleared

### Requirement: Off-route rerouting is rate-limited
The iOS navigation session SHALL record off-route evidence only WHILE the projected position is farther than `offRouteDistance` from the active route polyline and confidence is not low, SHALL clear the evidence as soon as either condition stops holding, and WHEN the evidence has lasted `offRouteHold` SHALL rebuild only the route to the active stop from the projected position and clear the evidence. No other gate (cooldown, minimum movement, alternative-edge gain, or route replacement relevance) SHALL decide about rerouting. Rerouting SHALL NOT change the planned stop order or the active stop. A route whose start and destination resolve to the same graph node SHALL be treated as no route.

> **Status 2026-12-12 — PARTLY MET:** `NavigationSessionCore.evaluateOffRoute` adds one more gate, `aisleEvidenceHolds`, but only when `NavigationQualityConfig.aislePosteriorEnabled` is on; it is off by default and switchable only by a DEBUG settings toggle, so the shipped behaviour is the rule above. The requirement name is historical: no rate limit exists. Tracked: use-aisle-confidence-in-navigation (aisle gate), add-reroute-on-deviation (rate limits, not implemented).

#### Scenario: Short detour
- **GIVEN** the customer is more than 4.0 m from the route for 2.0 seconds
- **WHEN** they return within 4.0 m of the route
- **THEN** no reroute is performed

#### Scenario: Wrong aisle
- **GIVEN** a tour with active stop „Backwaren“ and the customer walks into a parallel aisle
- **WHEN** the projected position stays more than 4.0 m from the route for 2.5 seconds with normal confidence
- **THEN** exactly one new route to „Backwaren“ is built from the projected position and the stop order is unchanged

### Requirement: Tour route has an origin without a trusted position
WHILE a shopping tour or single target is active and no trusted projected position exists, the navigation session SHALL build the route to the active stop from a fallback origin: the walkable point of the last completed or skipped stop if one exists in the current tour, otherwise the walkable point of the first layout element of type `entrance`. A trusted projected position SHALL replace the fallback origin as soon as it is available, and the fallback origin SHALL NOT be used again until the trusted position is lost. A position is trusted WHEN tracking uses beacons, confidence is not low and at least three fresh beacon measurements exist, or WHEN the customer has set the position manually and no newer confident solver update exists. WHEN the layout has no entrance and no stop was completed, the session SHALL keep the current behavior and draw no route.

#### Scenario: Tour start without beacons
- **GIVEN** a layout with one entrance and a planned tour with three stops
- **AND** no trusted position exists
- **WHEN** the tour starts
- **THEN** the route to the first stop starts at the entrance's walkable point

#### Scenario: Stop completed without beacons
- **GIVEN** an active tour without a trusted position and the active stop „Backzutaten“
- **WHEN** the customer taps „Erledigt“
- **THEN** the route to the next stop starts at the walkable point of „Backzutaten“

#### Scenario: Trusted position arrives
- **GIVEN** a route that starts at the entrance as fallback origin
- **WHEN** a trusted projected position arrives
- **THEN** the route is rebuilt once from the trusted position and the fallback origin is no longer used

#### Scenario: Layout without entrance
- **GIVEN** a layout without an `entrance` element and no completed stop
- **WHEN** a tour starts without a trusted position
- **THEN** no route is drawn and no error is raised

### Requirement: Recordings carry anonymous session metadata
A DEBUG recording SHALL start with exactly one `session` line of schema `indooro-recording/3` with `origin` `measured` that contains the app version, the hardware model identifier (not the device name or a device identifier) and the iOS version, and optionally a scenario (`S1` to `S4`), a role (`calibration`, `evaluation` or `exploration`) and the flag `shadowMode`. `truth` lines SHALL carry the marker selected in the settings as `marker` matching `^M[0-9]{1,3}$` and SHALL omit the field when none is selected; they MAY carry `kind` `marker`, and a `truth` line with a `marker` SHALL NOT carry another `kind`. The recorder SHALL write `sync` lines with a label matching `^sync-[0-9]{1,4}$`, numbered consecutively per recording. These lines SHALL contain no free text. Recordings written by earlier builds (`indooro-recording/2`, or without `session`, `sync` or `marker`) SHALL remain readable, and the replay SHALL keep positioning calculations independent of `session` and `sync` lines and SHALL report the resolved origin per `recording-format`. The format itself is specified by the capability `recording-format`.

> **Status 2026-12-12 — NOT MET:** the app writer still emits `indooro-recording/2` without `origin` (`RecordingMetadata.schema` in `NavigationReplay.swift`, used by `NavigationRecorder`, DEBUG only); readers accept `/2` and `/3`, so app recordings resolve to origin `unknown`. Tracked: none (task 7.1 of the archived `extend-recording-format-provenance` stayed open).

#### Scenario: Recording with scenario, marker and sync mark
- **GIVEN** scenario S1, role evaluation and marker M3 selected in the DEBUG settings
- **WHEN** a recording is started, a long press sets a truth point and a sync mark is set
- **THEN** the first line is a `session` line with schema `indooro-recording/3`, origin `measured`, scenario `S1` and role `evaluation`, the `truth` line has `"marker":"M3"` and a `sync` line has label `sync-1`

#### Scenario: Old recording without session line
- **GIVEN** a recording from an earlier build without `session`, `sync` or `marker`, or with a `session` line of schema `indooro-recording/2`
- **WHEN** it is parsed and replayed
- **THEN** it decodes unchanged and yields the same replay metrics

#### Scenario: Anonymization check of the new lines
- **GIVEN** a `session` line with an additional free-text field or a `truth` line with marker `Punkt A`
- **WHEN** the anonymization checker runs
- **THEN** it reports a violation and a recording with only the specified fields and patterns passes

#### Scenario: Provenance does not change the replay
- **GIVEN** one recording with a `/2` session line and the same recording with a `/3` session line that declares origin `simulated`
- **WHEN** both are replayed with the same layout
- **THEN** the replay metrics and tick lists are identical

### Requirement: Applied layouts are cached per store
WHEN a store layout or the default layout is applied from the server, the iOS app SHALL persist the layout response as JSON in `Application Support/LayoutCache/<storeId>.json` or `default.json`, excluded from device backup, together with the time it was saved. WHEN a later server request for the same store or the default layout fails, the app SHALL apply the cached copy before falling back to history or the bundled layout and SHALL describe it as „<store> • Offline-Kopie vom <Datum>“.

#### Scenario: Store opened offline
- **GIVEN** the layout of store S was applied yesterday
- **WHEN** store S is selected while offline
- **THEN** yesterday's layout is shown with „Offline-Kopie vom <Datum>“

#### Scenario: No cached copy exists
- **GIVEN** store T was never loaded
- **WHEN** store T is selected while offline
- **THEN** the store-layout failure behavior applies

### Requirement: Each beacon uses one measurement source at a time
The iOS app SHALL use CoreLocation ranging measurements for a layout beacon WHILE a ranging measurement of that beacon is younger than the stale measurement age, and SHALL use CoreBluetooth RSSI samples for that beacon only otherwise. Measurements of the two sources SHALL never be fed into the same filter or overwrite each other's distance within one tick.

#### Scenario: Both sources see the same beacon
- **GIVEN** a beacon is ranged by CoreLocation and also advertises a local name containing „Indooro“
- **WHEN** the next update tick runs
- **THEN** only the ranging distance of that beacon is used and the RSSI filter of that beacon is not updated with ranging values

#### Scenario: Ranging stops for one beacon
- **GIVEN** the last ranging measurement of a beacon is 2.5 seconds old and RSSI samples of it are fresh
- **WHEN** the next update tick runs
- **THEN** the beacon contributes its RSSI-based distance

### Requirement: Position is solved only on the update tick
The iOS app SHALL solve the position only from the update timer. Ranging callbacks, CoreBluetooth discoveries, compass updates, and motion updates SHALL only store measurements or heading data and SHALL NOT trigger position solving, estimation, projection, or route evaluation.

#### Scenario: Several ranging callbacks per second
- **GIVEN** three ranging constraints deliver callbacks within one 0.35 s tick
- **WHEN** the tick ends
- **THEN** exactly one position solution and one estimator update are computed for that tick

### Requirement: Position estimate is smoothed without speed caps
The iOS position estimator SHALL smooth accepted solved points with `estimate += alpha · (point − estimate)`, where `alpha` is interpolated linearly between the zero-confidence and full-confidence smoothing values by the current confidence, and SHALL NOT scale `alpha` by an estimated speed, extrapolate velocity, or update the estimate between update ticks.

#### Scenario: Walking at normal speed
- **GIVEN** confidence is 1.0 and the customer walks 1.3 m/s along a straight aisle with exact solved points
- **WHEN** 20 seconds of ticks are processed
- **THEN** the estimate trails the true position by less than 1.0 m

#### Scenario: Standing still between ticks
- **GIVEN** no new tick has run
- **WHEN** motion or compass updates arrive
- **THEN** the estimate does not change

### Requirement: Projected position is history-free and unbiased
The iOS app SHALL project every estimate onto the nearest point of the walkable graph without using previous projections, heading, or the active route. The projection SHALL only move estimates that lie inside blocked cells or between graph edges onto the nearest walkable point.

#### Scenario: Aisle change through a shelf
- **GIVEN** the previous projected position lies in aisle A
- **WHEN** the estimate moves across a shelf into aisle B
- **THEN** the projected position lies in aisle B as soon as aisle B is the nearest walkable area

#### Scenario: Walking left in an aisle
- **GIVEN** the estimate is in a horizontal aisle and the customer walks toward smaller x
- **WHEN** the estimate is projected
- **THEN** the projected point lies on the aisle's horizontal walkable line, independent of the walking direction

### Requirement: Position stages have defined consumers
The iOS app SHALL keep three position stages: the solved point (debug overlay only), the estimate (input to projection only), and the projected position. The projected position SHALL be the only position used for the Blue Dot, route progress, off-route evaluation, route start points, and planning start points.

#### Scenario: Raw solved point changes
- **GIVEN** a tour is active
- **WHEN** only the solved point changes and the projected position stays the same
- **THEN** no planning, route building, or progress change happens

### Requirement: Navigation session is the single owner of route and active stop
The iOS app SHALL have exactly one navigation session object that owns the planned stop order, the active stop, the active route, route progress, and off-route evidence. Position updates SHALL only update route progress and off-route evidence. Only the events tour start, single-target selection, stop completed, stop skipped, list changed, route mode toggled, replan requested, layout changed, confirmed off-route, manual calibration, tour stop, and target cleared SHALL change the plan, the active stop, or the route.

#### Scenario: Customer stands near the boundary between two stops
- **GIVEN** a tour is active with active stop A and stop B at almost the same route distance
- **WHEN** 60 seconds of noisy position updates arrive
- **THEN** the active stop stays A and the route is not rebuilt

#### Scenario: View updates do not plan
- **GIVEN** a tour is active
- **WHEN** SwiftUI re-evaluates any view body
- **THEN** no stop ordering, graph construction, or route search is executed

### Requirement: Route search is deterministic and turn-averse
The iOS app SHALL build the walkable graph once per applied layout revision and share it for routing and planning. Route search SHALL add the turn penalty to the path cost whenever the walking direction changes between consecutive edges, SHALL use a binary-heap open set, and SHALL break cost ties by lower f, lower g, lower node id, and a fixed direction order, so that identical inputs always yield identical routes.

#### Scenario: Small start jitter
- **GIVEN** a fixed destination shelf
- **WHEN** routes are requested from 40 start points within ±0.4 m of one walkable point
- **THEN** all routes after their first graph node follow the same edge sequence

#### Scenario: Straight corridor preferred
- **GIVEN** two equally long paths, one with one turn and one with five turns
- **WHEN** a route is requested
- **THEN** the path with one turn is returned

### Requirement: Route progress is monotonic along the active route
The iOS navigation session SHALL compute route progress as the arc length of the projection of the projected position onto the active route polyline, SHALL keep the maximum progress reached, and SHALL decrease progress only WHEN the new projection lies more than the backtrack tolerance behind the maximum. The remaining route SHALL be the polyline from the progress point to the destination.

#### Scenario: Jitter backwards
- **GIVEN** progress is 12.0 m on a 30 m route
- **WHEN** the projected position falls back to 10.5 m on the route
- **THEN** progress stays 12.0 m

#### Scenario: Customer turns back
- **GIVEN** progress is 12.0 m on a 30 m route
- **WHEN** the projected position falls back to 8.0 m on the route
- **THEN** progress becomes 8.0 m

### Requirement: Low confidence suspends rerouting
The iOS navigation session SHALL enter low confidence WHEN confidence drops below the low threshold and SHALL leave it WHEN confidence reaches the recovery threshold. WHILE in low confidence, the session SHALL keep the active route and the active stop, SHALL clear off-route evidence, SHALL publish `isLowConfidence = true`, and SHALL publish the status message „Signal schwach - Kalibrierung empfohlen“. Leaving low confidence SHALL clear the status message.

#### Scenario: Confidence recovers between thresholds
- **GIVEN** the session is in low confidence
- **WHEN** confidence rises to 0.45
- **THEN** the session stays in low confidence and no reroute happens

#### Scenario: Off-route during weak signal
- **GIVEN** confidence is 0.2 and the projected position is 6 m from the route for 10 seconds
- **WHEN** the session evaluates off-route evidence
- **THEN** no reroute happens and the route stays visible

### Requirement: Navigation can be recorded and replayed in debug builds
DEBUG builds of the iOS app SHALL offer a settings toggle „Messungen aufzeichnen“ that writes beacon measurements, layout identity, navigation events, and optional ground-truth markers as JSON Lines into the app's local Documents folder and SHALL offer to share the file. Release builds SHALL NOT contain the recorder. A replay driver SHALL feed recordings through the measurement layer, estimator, projection, and navigation session with a virtual clock and SHALL report reroutes per minute, active-stop changes without an event, projected jumps above the jump margin, lag against ground truth, off-route detection delay, and low-confidence toggles.

#### Scenario: Recording a store walk
- **GIVEN** a DEBUG build with the toggle enabled
- **WHEN** the developer walks a tour and stops recording
- **THEN** a JSON Lines file with measurement and event lines exists locally and nothing is sent to a server

#### Scenario: Replaying the same file twice
- **GIVEN** one recording
- **WHEN** it is replayed twice
- **THEN** both runs report identical metrics

### Requirement: Graph building is total for any element geometry and grid size
Building the walkable graph and the shelf access cells (`IndoorGraphBuilder.fromLayout`, `IndoorGraphBuilder.footprintCells`, `ShelfAccessCells`, `LayoutGraphSnapshot`, `NavigationReplay.makeGraph`) SHALL NOT terminate the process for any `Double` or `Int` input. An element whose `x`, `y`, present `width` or present `height` is not finite or has an absolute value above 2000 (`LayoutElement.maxElementMagnitude`), or whose present `rotation` is not finite or whose radians (`rotation` times pi divided by 180) are not finite, SHALL be treated as an element without usable geometry: it SHALL block no cell, SHALL NOT be a shelf target and SHALL NOT be used as the entrance. A finite `rotation` whose radians are finite and any `accessAngle` SHALL be accepted. A grid size converted from `GridSize` or passed as `Int` SHALL be limited to 0 through 1000 per side (NaN gives 0), and a grid of size 0 SHALL give an empty graph. For every layout that satisfies the decode bounds the result SHALL be the same as before this requirement.

#### Scenario: Huge element number
- **GIVEN** an element geometry with `x` = 1e300 (or `-1e300`, `Double.greatestFiniteMagnitude`) given to the footprint computation
- **WHEN** the footprint cells are computed
- **THEN** the result is empty and the process does not terminate

#### Scenario: Huge size inside the grid
- **GIVEN** an element at (2, 2) with `width` 1e300 on a 20 x 20 grid
- **WHEN** the footprint cells are computed
- **THEN** the result is empty (the element has no usable geometry), and an element with `width` 2000 at (0, 0) blocks only cells inside the grid

#### Scenario: Non-finite rotation
- **GIVEN** a layout decoded with a lenient float strategy so that a shelf has `rotation` infinity
- **WHEN** the graph is built
- **THEN** the shelf blocks no cell and the process does not terminate

#### Scenario: Finite rotation that overflows in radians
- **GIVEN** a layout decoded with the default `JSONDecoder` in which a shelf has `rotation` 1.7e308
- **WHEN** the graph is built
- **THEN** the shelf blocks no cell and the process does not terminate

#### Scenario: Huge rotation stays valid
- **GIVEN** a shelf with `rotation` 1e300 and finite size
- **WHEN** the graph is built
- **THEN** the build completes and the blocked cells lie inside the grid

#### Scenario: Grid size from code
- **GIVEN** `GridSize(width: 1e300, height: .nan)`
- **WHEN** `columns` and `rows` are read, as the graph snapshot does for a layout
- **THEN** they are 1000 and 0, and the process does not terminate

#### Scenario: Integer grid out of range
- **GIVEN** `IndoorGraphBuilder.fromLayout(gridWidth: Int.max, gridHeight: -5, elements: [])`
- **WHEN** the graph is built
- **THEN** the graph has no nodes and the process does not terminate

#### Scenario: Valid layouts do not change
- **GIVEN** the golden cell counts and the spatial conformance vectors that passed before this change
- **WHEN** the test suite runs
- **THEN** they pass unchanged

### Requirement: Position without a solution ages out to an unknown state
The iOS positioning pipeline SHALL report for every tick a display state: live (a projected point of this tick), last known (no solution this tick, the last live point is not older than the position hold time, with its age), or unknown (no solution and the last live point is older than the hold time, or no live point exists). The default hold time SHALL be 6.0 s (provisional). WHEN the state changes from last known to unknown, the pipeline SHALL reset the estimator and the solver seed once, so that the first following solution is accepted without jump-gate hold and without smoothing from the stale estimate. The live app SHALL clear the displayed user position and the raw solver position in state unknown (so that no marker is drawn), SHALL NOT mark a last-known or unknown position as trusted, and SHALL show the status „Position unbekannt - Standort setzen oder QR-Code scannen“ in state unknown. The replay SHALL report `unknownSeconds` and `maxLastKnownSeconds`.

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

### Requirement: Per-beacon reference RSSI has a defined precedence
The iOS app SHALL select the reference RSSI used for RSSI-to-distance conversion per layout beacon in this order: (1) the measured power of the layout or beacon registry (`measuredPowerDbm`), (2) the latest valid measured-power byte of a received iBeacon frame of that beacon, (3) the TX power level advertised by CoreBluetooth when present, (4) the configured default (−72 dBm). A measured-power byte SHALL be valid only within −100 to −20 dBm. The selection SHALL be one pure function that is unit-tested, and the default SHALL be used only when none of (1) to (3) exists.

#### Scenario: Registry value wins
- **GIVEN** a layout beacon with `measuredPowerDbm` −59 and a received frame with measured-power byte −65
- **WHEN** the reference RSSI is selected
- **THEN** −59 is used

#### Scenario: Byte is used when the layout has no value
- **GIVEN** a layout beacon without `measuredPowerDbm` and a frame with measured-power byte 0xC5 (−59)
- **WHEN** the reference RSSI is selected
- **THEN** −59 is used and an RSSI of −59 dBm converts to 1.0 m (before clamping)

#### Scenario: Invalid byte
- **GIVEN** a frame with measured-power byte 0x00 and no layout value
- **WHEN** the reference RSSI is selected
- **THEN** the byte is ignored and the default −72 dBm is used

### Requirement: iBeacon advertisements expose their measured power
The iBeacon manufacturer-data parser SHALL return, together with UUID, major and minor, the signed measured-power byte (index 24) of a 25-byte frame, and SHALL reject frames shorter than 25 bytes as before. The live app and the positioning engine SHALL use this single parser.

#### Scenario: Frame with measured power
- **GIVEN** manufacturer data `4C 00 02 15 <16 bytes UUID> 00 01 00 02 C5`
- **WHEN** it is parsed
- **THEN** major is 1, minor is 2, and the measured power is −59 dBm

#### Scenario: Short frame
- **GIVEN** manufacturer data with 24 bytes
- **WHEN** it is parsed
- **THEN** the result is nil

### Requirement: Synthetic test fixtures do not share constants with the solver
Synthetic recordings used as replay fixtures SHALL be generated with signal constants that differ from the pipeline defaults (reference RSSI differs by at least 5 dB, path-loss exponent differs), SHALL include a per-beacon offset and per-packet fading, and SHALL deliver ranging values once per second, not once per tick. A unit test SHALL fail WHEN the generator constants equal the solver defaults. Replay thresholds derived from such fixtures SHALL be recorded with their old and new values in `NavigationFixtures/BASELINE.md` and SHALL be described as regression values, not field accuracy.

#### Scenario: Generator constants are checked
- **GIVEN** the fixture generator uses reference RSSI −65 dBm and exponent 2.3 and the solver defaults are −72 dBm and 2.8
- **WHEN** the guard test runs
- **THEN** it passes; setting the generator reference RSSI to −72 dBm makes it fail

#### Scenario: Ranging rate
- **GIVEN** a generated 60 s ranging recording with 4 beacons in range
- **WHEN** the measurement lines are counted
- **THEN** each beacon has between 55 and 65 ranging lines

### Requirement: Route destination uses the shelf access cell
WHEN a shopping stop or product target refers to a shelf element, the iOS app SHALL route to the access cell of that shelf as defined by the capability `spatial-store-model` (using `accessAngle` when present) instead of the free cell nearest to the shelf centre, SHALL keep the shelf centre as map point of the stop, and SHALL report a shelf without access cell as unreachable. The route start and destination graph nodes SHALL be the same for repeated requests with identical inputs regardless of dictionary iteration order.

#### Scenario: Access angle selects the aisle side
- **GIVEN** a shelf with free cells on both long sides and `accessAngle` pointing to the south side
- **WHEN** a route to this shelf is built from a point north of the shelf
- **THEN** the destination node is a cell on the south side

#### Scenario: Shelf without access cell
- **GIVEN** a shelf fully enclosed by other blocked cells
- **WHEN** a route to it is requested
- **THEN** no route is built and the stop is listed as unreachable

### Requirement: Elements without usable geometry block no cell
When the iOS app builds the walkable graph and the shelf access cells from a layout, an element whose `x` or `y` is not finite, or whose present `width` or `height` is not finite or not greater than 0, SHALL be ignored: it SHALL block no cell, it SHALL NOT be a shelf target of the access cells, and an `entrance` element of this kind SHALL NOT be used to find the entrance cell. An absent `width` or `height` SHALL count as 1. A positive size SHALL keep blocking at least one cell as before (`max(1, ceil(size))` cells for unrotated elements). The same rule SHALL apply to elements with and without `rotation`. The debug list of unreachable shelves SHALL NOT contain such an element. This requirement takes precedence over the blocking rule of "Walkable graph is derived from the layout grid" for these elements.

#### Scenario: Zero width and negative height are ignored
- **GIVEN** a 6 x 1 layout with shelves at (1,0) with `width` 0, at (3,0) without size and at (5,0) with `height` -1
- **WHEN** the graph is built
- **THEN** only cell 3 is blocked (`...#..`), the free cells form the components of size 3 (first cell [0,0]) and 2 (first cell [4,0]), and the shelves at x=1 and x=5 are not targets of the access cells

#### Scenario: Small positive size still blocks one cell
- **GIVEN** a wall at (2,0) with `width` 0.01 and `height` 3 on a 5 x 3 grid
- **WHEN** the graph is built
- **THEN** the cells (2,0), (2,1) and (2,2) are blocked

#### Scenario: Rotation does not change the rule
- **GIVEN** a shelf with `width` 0 and `rotation` 45, and the same shelf without `rotation`
- **WHEN** the graph is built for each
- **THEN** neither shelf blocks a cell

#### Scenario: Entrance of zero size
- **GIVEN** an `entrance` element with `width` 0 next to a free cell
- **WHEN** the access cells are derived
- **THEN** no entrance cell is found for it and no component becomes reachable through it

#### Scenario: Conformance vector
- **GIVEN** the vector `invalid-size-ignored-and-missing-size`
- **WHEN** the Swift conformance runners derive grid, blocked rows, components and targets
- **THEN** the case matches the expected values and is not listed as a known divergence

