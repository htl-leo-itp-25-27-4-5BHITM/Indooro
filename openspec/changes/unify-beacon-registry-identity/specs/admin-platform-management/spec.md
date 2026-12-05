## ADDED Requirements

### Requirement: Beacon registry stores radio configuration
The beacon registry SHALL store per beacon, all optional: measured power at 1 m in dBm (`measuredPowerDbm`, integer -127 to 0), TX power setting in dBm (`txPowerDbm`, integer -40 to 20), advertising interval in milliseconds (`advIntervalMs`, integer 20 to 10240), mounting height above the floor in metres (`mountHeightM`, 0 to 10, two decimals), battery installation date (`batteryDate`, not later than tomorrow) and hardware model (`hardwareModel`, at most 80 characters without control characters). Create and bulk-create requests SHALL accept them (bulk: one shared set), `BeaconResponse` SHALL return them, and `PATCH /api/beacons/{beaconId}/radio` SHALL replace the whole set (explicit null clears a value), write an audit entry with before and after, and require the same role and scope as editing the beacon. `PUT /api/beacons/{beaconId}` SHALL leave the radio configuration unchanged. Values outside the ranges SHALL be rejected with HTTP 400. The ranges are provisional until the field protocol fixes the hardware.

#### Scenario: Set radio configuration
- **GIVEN** a beacon without radio data
- **WHEN** a store manager of its store patches `measuredPowerDbm` -62, `txPowerDbm` -4 and `advIntervalMs` 500
- **THEN** the response contains those values and an audit entry `RADIO_UPDATE` exists

#### Scenario: Out of range
- **WHEN** a patch sends `advIntervalMs` 5
- **THEN** the response is HTTP 400 and nothing changes

#### Scenario: Identity update keeps radio data
- **GIVEN** a beacon with radio data
- **WHEN** an admin changes its minor with `PUT /api/beacons/{id}`
- **THEN** the radio configuration is unchanged

#### Scenario: Out-of-scope store manager
- **WHEN** a store manager of another store patches the radio data
- **THEN** the response is HTTP 403

### Requirement: Beacons page shows and edits radio configuration
The admin beacons page SHALL show hardware model, measured power, advertising interval, mounting height and battery date per beacon ("–" when empty), SHALL let authorised users edit them, and the bulk-create form SHALL accept an optional shared hardware model, measured power, TX power and interval. Layout inspectors and the readiness page SHALL NOT present missing radio data as an error.

#### Scenario: Edit in the table
- **GIVEN** the beacons page lists beacon `SPAR800-B01`
- **WHEN** an admin saves hardware model "iBKS105" and measured power -60
- **THEN** the row shows both values after reload

## MODIFIED Requirements

### Requirement: Beacon validation protects identity consistency
The backend SHALL validate beacon identity input so `uuid` is required, `beaconCode` is unique, identity keys are unique, and `major`/`minor` are either both supplied or both absent. A change of a beacon's identity SHALL become visible to bound layout beacons without re-saving a layout (the registry is the source of identity, see `store-layout-management`).

#### Scenario: Major without minor is submitted
- **GIVEN** a beacon create or update request includes `major` but omits `minor`
- **WHEN** the backend validates the request
- **THEN** it rejects the request with a bad-request error

#### Scenario: Duplicate identity is submitted
- **GIVEN** another beacon already uses the same identity key
- **WHEN** a beacon create or update request would duplicate it
- **THEN** the backend rejects the mutation

#### Scenario: Identity change reaches the layout
- **GIVEN** a beacon bound in the active layout of its store
- **WHEN** an admin changes its minor
- **THEN** the next mobile layout response shows the new minor for that element
