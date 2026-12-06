## MODIFIED Requirements

### Requirement: Blue Dot requires enough fresh beacon data
The mobile app SHALL display a trusted Blue Dot only when enough fresh beacon measurements exist for a position solution, with three usable beacons as the MVP threshold for triangulation/trilateration, and SHALL NOT present a position that is older than the hold time as the current position (see „Position without a solution ages out to an unknown state“).

#### Scenario: Three usable beacons are visible
- **GIVEN** at least three active layout beacons have fresh measurements
- **WHEN** the mobile app computes position
- **THEN** the Blue Dot can be updated from the solved estimate and confidence

#### Scenario: Fewer than three usable beacons are visible
- **GIVEN** only one or two usable beacons are visible
- **WHEN** the mobile app computes position for MVP navigation
- **THEN** it must not present the position as a fully trusted Blue Dot

#### Scenario: Single-beacon proximity fallback is shown
- **GIVEN** fewer than three usable beacons are visible and a proximity fallback is implemented
- **WHEN** the app presents fallback location feedback
- **THEN** it may show an approximate radius/proximity state without claiming exact aisle-side position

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

#### Scenario: Android support is requested
- **GIVEN** a future change asks for Android parity
- **WHEN** the change is proposed
- **THEN** it must define Android-specific BLE, permission, layout, and routing requirements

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

## ADDED Requirements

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
