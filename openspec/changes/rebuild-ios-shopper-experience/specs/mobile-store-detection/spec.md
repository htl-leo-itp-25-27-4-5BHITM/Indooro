# mobile-store-detection delta

## MODIFIED Requirements

### Requirement: iOS applies store lookup results to the layout
WHEN a store lookup returns HTTP 2xx with a decodable body, the behaviour depends on the feature profile. In profile `full`, `BeaconManager` SHALL ask `StoreContext` to load the store with origin beacon unless that store is already active. In the shipped profile `pilot`, the app SHALL NOT load a layout and SHALL NOT change the active store: IF the shopper has not chosen a store since the app started (no active store, or only the store restored at launch) and the detected store is not the active one, it SHALL only set `BeaconManager.suggestedStore`, which makes the root view ask „Filiale erkannt: <name> – öffnen?“; the layout loads only after the customer confirms with „Öffnen“. WHEN the lookup returns HTTP 404, the app SHALL record the failure time and SHALL load the default server layout IF the active store was opened by beacon detection; a store the shopper chose or that was restored SHALL stay active. Other failures SHALL only be logged.

#### Scenario: Beacon of a new store in profile full
- **GIVEN** profile `full` and the active layout belongs to store A
- **WHEN** a lookup resolves store B
- **THEN** store B's current layout is loaded and an open store picker closes

#### Scenario: Beacon of a store in profile pilot
- **GIVEN** profile `pilot` and no store is active
- **WHEN** a lookup resolves store B
- **THEN** the alert „Filiale erkannt: B – öffnen?“ is shown and no layout is loaded until the customer taps „Öffnen“

#### Scenario: Another store than the restored one in profile pilot
- **GIVEN** profile `pilot` and store A was restored at launch
- **WHEN** a lookup resolves store B
- **THEN** the alert „Filiale erkannt: B – öffnen?“ is shown and store A stays active until the customer taps „Öffnen“

#### Scenario: Store already active in profile pilot
- **GIVEN** profile `pilot` and the customer chose store A
- **WHEN** a lookup resolves store B
- **THEN** store A stays active and no alert is shown

#### Scenario: Unknown beacon
- **GIVEN** the backend returns 404 for a UUID
- **WHEN** the response is processed
- **THEN** a store opened by beacon detection is left and the same UUID is not looked up again for 15 seconds

### Requirement: iOS store layout failures keep the store context visible
WHEN loading a detected or selected store layout fails and no offline copy exists for that store, `StoreContext` SHALL end the loading state, SHALL keep the previously active store together with its floor plan, SHALL set the selection to failed with the store and the reason, and the app SHALL show that reason with a retry action. For a detected store the 15-second lookup cooldown SHALL start for the detecting identity. WHEN an offline copy exists for that store, the app SHALL apply it and make that store the active one. The app SHALL NOT show the name of one store with the floor plan of another.

#### Scenario: Store layout returns 500
- **GIVEN** store A is active and store B has no offline copy
- **WHEN** the customer selects store B and its layout request fails with HTTP 500
- **THEN** store A and its floor plan stay active and the message „Der Server meldet einen Fehler (HTTP 500).“ with a retry action is shown

#### Scenario: Store layout fails with cache
- **GIVEN** store „EUROSPAR Leonding/Hart“ has an offline copy
- **WHEN** its layout request fails
- **THEN** the offline copy is shown with its date and the store is the active store

### Requirement: Manual store selection remains possible
The mobile experience SHALL support store search or selection flows that do not depend on BLE detection so customers can still search products and view maps when beacon detection fails. The iOS store picker SHALL list the stores by name and address without a map and SHALL NOT invent store positions. A store map, where one exists, SHALL use real persisted store coordinates only.

#### Scenario: BLE signal is unavailable
- **GIVEN** active store, beacon, and assignment data are available as described
- **WHEN** a mobile device cannot detect a usable beacon signal
- **THEN** the mobile client can still use public store listing or search flows to choose a store

#### Scenario: Store is selected manually
- **GIVEN** active store, beacon, and assignment data are available as described
- **WHEN** a customer manually selects a store
- **THEN** product search and current layout retrieval can proceed for that store

#### Scenario: Many stores
- **GIVEN** six or more stores are listed
- **WHEN** the customer types into „Markt oder Ort suchen“
- **THEN** the list is narrowed to the matching stores

### Requirement: iOS store lookup is de-duplicated and throttled
WHEN an iBeacon is ranged or its manufacturer data (Apple company id `0x004C`, type `0x02`, length `0x15`) is advertised with RSSI of at least −95 dBm, the iOS app SHALL look up the store with `GET /mobile/stores/by-beacon?uuid=<32 lowercase hex>&major=<n>&minor=<n>` unless a lookup for the same UUID is pending, the UUID is the one of the last successful lookup (also when profile `pilot` only suggested that store), or a lookup for the same UUID failed less than 15 seconds ago. Ranged beacons with non-negative RSSI SHALL be treated as −95 dBm for this decision.

#### Scenario: Weak advertisement
- **GIVEN** an iBeacon advertisement with RSSI −97 dBm
- **WHEN** it is received
- **THEN** no store lookup is sent

#### Scenario: Repeated ranging of the active store beacon
- **GIVEN** store S was detected through UUID U
- **WHEN** U is ranged again
- **THEN** no new lookup is sent
