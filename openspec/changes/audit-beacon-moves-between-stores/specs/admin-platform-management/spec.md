## ADDED Requirements

### Requirement: Beacon moves are audited in both stores
When an active beacon that is assigned to one store is assigned to a different store, the system SHALL, in the same transaction as the assignment change, write an audit entry of entity type `BEACON` and action `UNASSIGN` that belongs to the store the beacon left (and that store's region), in addition to the `ASSIGN` entry of the store the beacon was moved to. The `UNASSIGN` entry SHALL carry the acting user, the assignment of the old store as `before` snapshot (still active), and a snapshot that names the target store as `after`. The `UNASSIGN` entry SHALL be written before the `ASSIGN` entry. Assigning a beacon that has no active assignment, and assigning a beacon to the store it already belongs to, SHALL NOT write an `UNASSIGN` entry. If either audit entry cannot be written, the assignment change SHALL be rolled back.

#### Scenario: Move writes UNASSIGN for the old store and ASSIGN for the new store
- **GIVEN** an active beacon is assigned to store A
- **WHEN** an `admin` assigns the beacon to store B
- **THEN** two `BEACON` audit entries for that beacon are written, first `UNASSIGN` with the store scope of A, then `ASSIGN` with the store scope of B
- **AND** both entries carry the acting user

#### Scenario: UNASSIGN snapshots name the old assignment and the target store
- **GIVEN** an active beacon is assigned to store A
- **WHEN** the beacon is moved to store B
- **THEN** the `before` snapshot of the `UNASSIGN` entry holds the store id and store code of A and `isActive` true
- **AND** the `after` snapshot holds `unassigned` true and `movedToStoreId` equal to the id of B

#### Scenario: Store A history shows the removal
- **GIVEN** a beacon was assigned to store A and later moved to store B
- **WHEN** a user with access to store A reads the audit history of store A
- **THEN** the history contains the `ASSIGN` entry and, newer, the `UNASSIGN` entry of that beacon
- **AND** the history of store B contains the `ASSIGN` entry of the move and no `UNASSIGN` entry of that beacon

#### Scenario: Region manager sees the removal for a cross-region move
- **GIVEN** store A belongs to region R1, store B to region R2, and a beacon is moved from A to B
- **WHEN** a `region-manager` of R1 lists audit events for their region
- **THEN** the list contains the `UNASSIGN` entry
- **AND** the `ASSIGN` entry appears only for the `region-manager` of R2

#### Scenario: First assignment of a free beacon writes only ASSIGN
- **GIVEN** an active beacon without an active assignment
- **WHEN** an `admin` assigns it to store A
- **THEN** exactly one audit entry (`ASSIGN`, scope store A) is written and no `UNASSIGN` entry

#### Scenario: Assigning a beacon to its current store writes nothing
- **GIVEN** an active beacon is assigned to store A
- **WHEN** an `admin` assigns it to store A again
- **THEN** the system returns the existing assignment
- **AND** no audit entry is written

#### Scenario: A failing audit write rolls the move back
- **GIVEN** an active beacon is assigned to store A and the audit write fails
- **WHEN** an `admin` assigns the beacon to store B
- **THEN** the request fails
- **AND** the assignment to store A is still active and no assignment to store B exists

#### Scenario: A user without access to the old store cannot move the beacon
- **GIVEN** a beacon is assigned to store A and a `store-manager` is assigned to store B only
- **WHEN** the store manager assigns the beacon to store B
- **THEN** the system rejects the request with 403
- **AND** no assignment changes and no audit entry is written
