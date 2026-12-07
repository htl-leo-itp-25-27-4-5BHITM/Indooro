## ADDED Requirements

### Requirement: Offline store detection runs only after the online lookup could not answer
The iOS app SHALL start every store lookup with `GET /mobile/stores/by-beacon`. It SHALL use the stored packages to answer the lookup only WHEN the request fails with a connectivity failure (no connection, timeout or other transport failure, HTTP 502, 503 or 504) or WHEN no answer has arrived after the online deadline (provisional 4 s, not measured) and the stored packages resolve the beacon. It SHALL NOT consult the stored packages after an answer (a store, or 404), after HTTP 400 or 409, after a decoding error or after a cancellation. WHEN the stored packages cannot resolve the beacon, the original failure SHALL be handled exactly as before this requirement (no cooldown, no change of the detected store, no default layout). The offline answer SHALL pass through the same store entry decision as an online answer.

#### Scenario: No connection, stored package knows the beacon
- **GIVEN** no network and a usable stored package of store A containing the beacon
- **WHEN** the beacon is heard
- **THEN** the lookup result is store A and the store entry decision receives it like an online result

#### Scenario: Server says unknown
- **GIVEN** a reachable server that answers 404 and a stored package containing the beacon
- **WHEN** the beacon is heard
- **THEN** the result is "not found" and the stored package is not consulted

#### Scenario: Server error that is not a connectivity problem
- **GIVEN** the lookup answers 409 and a stored package containing the beacon
- **WHEN** the beacon is heard
- **THEN** the stored package is not consulted

#### Scenario: Slow server
- **GIVEN** a server that has not answered after 4 seconds and a stored package containing the beacon
- **WHEN** the deadline passes
- **THEN** the stored result is used and the online request is cancelled

#### Scenario: Slow server, unknown beacon
- **GIVEN** a server that has not answered after 4 seconds and no stored package containing the beacon
- **WHEN** the deadline passes
- **THEN** the app keeps waiting for the online result

#### Scenario: Offline and nothing stored
- **GIVEN** no network and no stored package resolving the beacon
- **WHEN** the beacon is heard
- **THEN** the failure is handled as before: the detected store is not cleared, no default layout is loaded and no cooldown starts

#### Scenario: Single weak reading offline
- **GIVEN** no store is active and a stored package of store B
- **WHEN** one offline lookup resolves store B from one reading of -95 dBm
- **THEN** no layout is loaded, as for an online result

### Requirement: Detection UUIDs fall back to the stored packages
WHEN `GET /mobile/stores/beacon-identities` fails with a connectivity failure, the app SHALL use the UUIDs of the usable stored packages as the additional detection UUIDs for ranging. A successful online answer SHALL take precedence.

#### Scenario: Ranging without network
- **GIVEN** no network and usable packages with beacons of UUID U
- **WHEN** the detection UUIDs are requested
- **THEN** the result contains U

### Requirement: Offline store detection sends and stores no shopper data
Offline store detection SHALL read local files only, SHALL NOT issue any network request, SHALL NOT persist readings, beacon identities of heard beacons or the detection result, and SHALL NOT write a log line with UUID, major, minor or position in release builds. The only data written by this feature is the public store summary kept with each stored package.

#### Scenario: Offline detection makes no request
- **GIVEN** a transport double that records requests
- **WHEN** a lookup is answered from the stored packages
- **THEN** no request other than the failed online one was made

#### Scenario: Nothing persisted by a detection
- **GIVEN** the package directory is snapshotted
- **WHEN** a lookup is answered from the stored packages
- **THEN** the directory content is unchanged
