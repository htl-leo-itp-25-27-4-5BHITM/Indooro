## ADDED Requirements

### Requirement: Beacon inventory import validates all rows before creating any beacon
The system SHALL provide an admin-only operation `POST /api/beacons/inventory-import` that accepts up to 1000 structured rows (`line`, `beaconCode`, `uuid`, `major`, `minor`, `notes`, `txPowerDbm`, `advIntervalMs`) and a `dryRun` flag. The system MUST validate each row with the same identity rules as beacon creation (UUID of 32 hexadecimal characters with optional hyphens, major and minor both set or both empty, values 0 to 65535, beacon code of at most 60 characters unique case-insensitively, identity key unique), MUST classify each row as `NEW`, `UNCHANGED` or `REJECTED` with a machine-readable code and a German message that names the file line, and MUST report all rows in one response. With `dryRun` true the system SHALL NOT write anything.

#### Scenario: Dry run reports every problem at once
- **GIVEN** a file with one valid row, one row with an invalid UUID and one row whose beacon code already exists
- **WHEN** an admin posts the rows with `dryRun` true
- **THEN** the response lists three rows with the statuses `NEW`, `REJECTED` (`UUID_INVALID`) and `REJECTED` (`CODE_TAKEN`), `applied` is false and no beacon was created

#### Scenario: Rows with different UUIDs and majors are accepted
- **GIVEN** two rows with different UUIDs and different majors and unused codes
- **WHEN** an admin posts them with `dryRun` false
- **THEN** both beacons are created with the identity keys of their own UUID, major and minor and the response lists them in `created`

#### Scenario: Duplicates inside the file are rejected on the later row
- **GIVEN** two rows with the same beacon code differing only in case
- **WHEN** the rows are validated
- **THEN** the first row is `NEW` and the second is `REJECTED` with `CODE_DUPLICATE_IN_FILE` naming the line of the first

### Requirement: Beacon inventory import applies all or nothing and is safe to repeat
When `dryRun` is false the system SHALL create the beacons only if no row is `REJECTED`, in one transaction, and SHALL create nothing otherwise (`applied` false). A row whose beacon code and identity key both equal one existing beacon (active or archived) MUST be `UNCHANGED` and MUST NOT be written or modified. A row whose code or identity key matches an existing beacon in any other way MUST be `REJECTED`.

#### Scenario: One rejected row prevents all writes
- **GIVEN** a file with 5 valid rows and 1 rejected row
- **WHEN** an admin posts it with `dryRun` false
- **THEN** `applied` is false, `created` is empty and the beacon list is unchanged

#### Scenario: Re-importing the same file creates nothing
- **GIVEN** a file that was imported successfully
- **WHEN** the same file is imported again with `dryRun` false
- **THEN** every row is `UNCHANGED`, `applied` is true, `created` is empty and no beacon or audit row is added

#### Scenario: Same code with a different identity is rejected
- **GIVEN** an existing beacon `B-001` with minor 1
- **WHEN** a row has code `b-001` and minor 2
- **THEN** the row is `REJECTED` with `CODE_TAKEN`

### Requirement: Beacon inventory import is restricted and bounded
The system SHALL allow the inventory import (dry run and apply) only for the `admin` role and MUST reject requests from other roles with 403. The system MUST reject a request with more than 1000 rows or no rows with 400, and MUST NOT create beacons through any path other than the registry rules of beacon creation.

#### Scenario: Store manager is refused
- **GIVEN** an authenticated `store-manager`
- **WHEN** the user posts an inventory import with `dryRun` true
- **THEN** the system answers 403 and discloses no beacon data

#### Scenario: Too many rows
- **GIVEN** a request with 1001 rows
- **WHEN** it is posted
- **THEN** the system answers 400 with a German message and creates nothing

### Requirement: Radio values in an inventory are checked and not silently stored
The system SHALL check `txPowerDbm` (integer -40 to 20) and `advIntervalMs` (integer 20 to 10240) when present and MUST report a value outside its range as `RADIO_OUT_OF_RANGE`. While the beacon registry has no radio fields, the system MUST NOT persist these values and MUST add the warning `RADIO_NOT_STORED` to every row that carries one.

#### Scenario: Radio value is echoed as not stored
- **GIVEN** a valid row with `txPowerDbm` -12 and the registry without radio fields
- **WHEN** the row is validated
- **THEN** the row is `NEW` with the warning `RADIO_NOT_STORED` and the created beacon has no TX power

#### Scenario: Radio value out of range
- **GIVEN** a row with `advIntervalMs` 5
- **WHEN** the row is validated
- **THEN** the row is `REJECTED` with `RADIO_OUT_OF_RANGE`
