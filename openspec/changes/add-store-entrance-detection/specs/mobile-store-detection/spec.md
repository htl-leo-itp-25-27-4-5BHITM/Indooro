## MODIFIED Requirements

### Requirement: iOS applies store lookup results to the layout
WHEN a store lookup returns HTTP 2xx with a decodable body, the iOS app SHALL register the beacon-to-store mapping in memory and feed the store entry decision (requirement "iOS confirms store entry before activating a store"); it SHALL set the detected store, set the active identity, clear the failure cooldown and load the store's current layout with activation source beacon only WHEN that decision reports entered or switched, and unless that store's layout is already active in current-server mode. WHEN the lookup returns HTTP 404, the app SHALL record the failure time, clear the detected store, and load the default server layout IF current-server mode is selected. Other failures SHALL only be logged.

#### Scenario: Beacon of a new store
- **GIVEN** the active layout belongs to store A and no manual store is pinned
- **WHEN** a lookup resolves store B and the entry decision for B becomes `switched`
- **THEN** store B's current layout is loaded and the map tab switches to the indoor view

#### Scenario: Single weak reading
- **GIVEN** no store is active
- **WHEN** one lookup resolves store B from a single reading of -95 dBm
- **THEN** no layout is loaded and the detected store stays empty

#### Scenario: Unknown beacon
- **GIVEN** the backend returns 404 for a UUID
- **WHEN** the response is processed
- **THEN** the detected store is cleared and the same UUID is not looked up again for 15 seconds

## ADDED Requirements

### Requirement: iOS confirms store entry before activating a store
The iOS app SHALL decide store activation with a pure, deterministic tracker that takes observations (store id, beacon key, RSSI, timestamp) and an injected time. A store SHALL be confirmed only WHEN at least `confirmCount` readings of that store lie inside `confirmWindowSeconds` and the mean of its three strongest readings is at least `enterRSSI`. The defaults (3 readings, 10 s, -85 dBm) SHALL be documented as provisional and not measured. Readings with non-negative RSSI SHALL be ignored.

#### Scenario: Three readings confirm
- **GIVEN** no store is active
- **WHEN** three readings of store B with -70 dBm arrive within 6 seconds
- **THEN** the decision `entered(B)` is returned exactly once

#### Scenario: Readings too far apart
- **GIVEN** no store is active
- **WHEN** three readings of store B arrive 8 seconds apart
- **THEN** the decision stays `none`

#### Scenario: Readings too weak
- **GIVEN** no store is active
- **WHEN** five readings of store B with -92 dBm arrive within 8 seconds
- **THEN** the decision stays `none`

### Requirement: Entry decision never guesses between stores
WHEN readings of a second store lie within `rivalMarginDb` (default 6 dB) of the candidate's score or above it, the tracker SHALL return `none`. WHEN a store is already current, a different confirmed store SHALL replace it (`switched`) only WHEN the current store was last heard at least `switchSilenceSeconds` (default 30 s) ago or the candidate's score exceeds the current store's score by at least `rivalMarginDb`.

#### Scenario: Two stores heard equally
- **GIVEN** no store is active
- **WHEN** store B and store C each have three readings of -70 and -72 dBm in the window
- **THEN** the decision stays `none`

#### Scenario: Switch after silence
- **GIVEN** store A is current and last heard 40 seconds ago
- **WHEN** store B is confirmed
- **THEN** the decision is `switched(from: A, to: B)`

#### Scenario: Neighbour store while still in store A
- **GIVEN** store A is current and heard 5 seconds ago with -65 dBm
- **WHEN** store B is confirmed with -75 dBm
- **THEN** the decision is `none`

### Requirement: Leaving is reported after silence
WHEN the current store was last heard `leaveAfterSilenceSeconds` (default 120 s) or longer ago, `tick(now:)` SHALL return `left` once for that store and clear the current store. A manually pinned store SHALL never be reported as left.

#### Scenario: Store beacons no longer heard
- **GIVEN** store A is current and last heard 130 seconds ago
- **WHEN** the tracker is ticked
- **THEN** the decision is `left(A)` and a second tick returns `none`

### Requirement: Manual store choice is not overridden by detection
WHEN the shopper selects a store in the picker, the iOS app SHALL pin it in the tracker. While pinned, a confirmed different store SHALL yield `suggested` once and SHALL NOT load a layout or change the detected store by itself. Selecting the current-server layout SHALL unpin.

#### Scenario: Pinned store and another entrance
- **GIVEN** the shopper picked store A by hand
- **WHEN** store B is confirmed
- **THEN** the decision is `suggested(B)` once, the layout of A stays active, and further B readings return `none`

### Requirement: Store entry detection keeps data in memory only
Store entry detection SHALL keep readings and the beacon-to-store mapping in memory only, SHALL NOT persist or upload them, SHALL NOT issue more store lookups than before this requirement, and SHALL NOT change location permission, background modes or Info.plist location keys.

#### Scenario: App restart
- **GIVEN** a store was detected in the previous run
- **WHEN** the app starts again
- **THEN** no readings or mapping exist until new beacons are heard
