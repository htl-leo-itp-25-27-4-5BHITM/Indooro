## MODIFIED Requirements

### Requirement: Admin mutations are transactional and audited
Every mutation of regions, stores, beacons, beacon assignments, layout versions, recipes, recipe ingredients, recipe steps, and ingredient-product mappings SHALL run in a transaction and SHALL write an `audit_logs` row with entity type, entity id, action, German summary, and JSON snapshots of the state before and after the mutation where applicable. Every audit row that belongs to a store or region SHALL also carry that `store_id` and `region_id` (the region the store belonged to when the row was written); rows of global entities (categories, recipes, recipe tags, access assignments, the search index, the legacy layout) SHALL carry neither. Audit rows SHALL be readable by `admin` users without restriction, by `region-manager` users for rows of their region, and by `store-manager` users for rows of their store; rows without scope and rows of entity type `USER_ACCESS` SHALL be readable by `admin` users only. Store audit history SHALL list every row whose `store_id` is that store, for users with access to that store.

#### Scenario: A store is updated
- **GIVEN** a region manager updates a store in the assigned region
- **WHEN** the transaction commits
- **THEN** an audit row with entity type `STORE`, action `UPDATE`, before/after snapshots, that store's `store_id` and its `region_id` exists

#### Scenario: A mutation fails validation
- **GIVEN** a store update with a duplicate store code
- **WHEN** the service rejects it with 409
- **THEN** no store change and no audit row are committed

#### Scenario: A beacon assignment appears in the store history
- **GIVEN** an administrator assigns a beacon to store A
- **WHEN** a user with access to store A reads the store audit history
- **THEN** the history contains an entry of entity type `BEACON`, action `ASSIGN`, with the acting user

## ADDED Requirements

### Requirement: Audit rows are append-only
The database SHALL reject every UPDATE of an `audit_logs` row and every DELETE of an `audit_logs` row unless the transaction has set the setting `indooro.audit_purge` to `on` (DELETE) or, for an UPDATE that changes only `actor_label`, `actor_subject`, `summary`, `before_json` and `after_json`, the setting `indooro.audit_anonymise` to `on` (used by the opt-in retention step `audit-actors` of `add-privacy-and-retention-controls`). The application SHALL NOT set `indooro.audit_purge` in this change. The guard protects against application errors and mistaken statements; it does not claim to protect against a database owner who drops the trigger.

#### Scenario: Update is rejected
- **GIVEN** an existing audit row in a PostgreSQL database migrated with Flyway
- **WHEN** a statement updates any column of that row
- **THEN** the statement fails with the message `audit_logs is append-only` and the row is unchanged

#### Scenario: Delete is rejected, explicit purge allowed
- **GIVEN** an existing audit row
- **WHEN** a statement deletes it without the setting
- **THEN** the statement fails and the row remains
- **WHEN** the same transaction first runs `SET LOCAL indooro.audit_purge = 'on'`
- **THEN** the delete succeeds

#### Scenario: Existing rows get their scope
- **GIVEN** audit rows of entity types `STORE`, `LAYOUT`, `LAYOUT_UNDERLAY`, `PRODUCT_CATALOG` and `BEACON` (`ASSIGN`, `RELEASE`) written before the migration
- **WHEN** the migration has run
- **THEN** each of these rows has the `store_id` of its store, and rows of other entity types have none

### Requirement: Every admin mutation endpoint is audited or exempted in writing
A test SHALL fail when a JAX-RS method annotated `@POST`, `@PUT`, `@PATCH` or `@DELETE` in `at.htl.resource.admin` or directly in `at.htl.resource` (outside the `mobile` package) has no entry in `src/test/resources/audit-coverage.properties`, when an entry names a method that no longer exists, or when an `EXEMPT` entry has no reason. The admin search index operations (create, delete, reindex, activate) SHALL write an audit entry of entity type `SEARCH_INDEX`; a failure to write it SHALL be logged and SHALL NOT change the response.

#### Scenario: A new mutation without an entry
- **GIVEN** a new `@POST` method in an admin resource that is not listed in the coverage file
- **WHEN** the backend tests run
- **THEN** `AdminMutationAuditCoverageTest` fails and names the method

#### Scenario: Reindex is audited
- **GIVEN** an administrator calls `POST /api/admin/index/reindex` successfully
- **WHEN** the call returns
- **THEN** an audit row with entity type `SEARCH_INDEX` and action `REINDEX` exists
