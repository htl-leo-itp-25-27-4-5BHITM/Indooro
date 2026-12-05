## MODIFIED Requirements

### Requirement: Audit logs are admin-visible operational history
The system SHALL provide protected audit log access for users whose role allows operational history inspection: `admin` users for all entries (`/api/admin/logs` and `/api/admin/audit-events`), `region-manager` and `store-manager` users for the entries of their own region or store through `/api/admin/audit-events` and the store audit history.

#### Scenario: Admin opens audit logs
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an authenticated `admin` requests `/api/admin/logs`
- **THEN** the system returns audit log data according to existing pagination or filters

#### Scenario: Non-admin requests audit logs
- **GIVEN** the Admin Platform management surface and role/scope context are available
- **WHEN** an authenticated user without sufficient log permissions requests `/api/admin/logs`
- **THEN** the system rejects the request without returning audit history

## ADDED Requirements

### Requirement: Scoped audit event listing with filters and stable paging
`GET /api/admin/audit-events` SHALL accept the optional query parameters `storeId`, `regionId`, `entityType`, `action`, `actor` (case-insensitive prefix of the actor label, at most 120 characters), `from` (inclusive), `to` (exclusive), `limit` (default 25, 1 to 100) and `cursor`. It SHALL return `entries` ordered by `createdAt` descending, then `id` descending, and `nextCursor` (null on the last page); a page SHALL continue exactly after the last entry of the previous page even when new entries were written meanwhile. The scope SHALL come from the caller's role: `admin` unrestricted, `region-manager` limited to the own region, `store-manager` limited to the own store. A `storeId` or `regionId` outside the caller's scope SHALL answer 403. Entries without store and region and entries of entity type `USER_ACCESS` SHALL be returned to `admin` only. `from` not before `to`, an unknown limit, an entity type longer than 40 characters or a malformed `cursor` SHALL answer 400. The list SHALL NOT contain the actor's Keycloak subject or the before/after snapshots.

#### Scenario: Store manager sees only the own store
- **GIVEN** audit entries for store A and store B and a `store-manager` of store A
- **WHEN** the store manager requests `/api/admin/audit-events`
- **THEN** only entries with `storeId` A are returned, and a request with `storeId` B answers 403

#### Scenario: Region manager sees the region, not global entries
- **GIVEN** entries for two stores of region R, one store of region S, and a category entry without scope
- **WHEN** the `region-manager` of R requests the list
- **THEN** the entries of both stores of R are returned and no other entry

#### Scenario: Paging with new writes in between
- **GIVEN** 30 entries and `limit=10`
- **WHEN** the client reads page one, a new entry is written, and the client then requests page two with the returned `nextCursor`
- **THEN** page two contains entries 11 to 20 of the original order, none twice and none skipped, and the last page has `nextCursor` null

#### Scenario: Filters combine
- **GIVEN** entries of several entity types, actions and actors
- **WHEN** the request has `entityType=LAYOUT`, `action=ACTIVATE` and `actor=ma`
- **THEN** only entries matching all three are returned

#### Scenario: Invalid input
- **WHEN** `from` is after `to`, or `cursor` is not a cursor returned earlier
- **THEN** the system answers 400 and returns no entries

### Requirement: Audit event detail with bounded snapshots
`GET /api/admin/audit-events/{id}` SHALL return the entry with `before` and `after` snapshots. A snapshot whose serialised JSON exceeds 64 KiB SHALL be returned as null with `beforeTruncated` or `afterTruncated` set to true. `actorSubject` SHALL be returned to `admin` users only. An unknown id and an id outside the caller's scope SHALL both answer 404.

#### Scenario: Large layout snapshot
- **GIVEN** an audit entry whose `after` snapshot is larger than 64 KiB
- **WHEN** an administrator opens its detail
- **THEN** `after` is null, `afterTruncated` is true and the other fields are present

#### Scenario: Entry of another store
- **GIVEN** an entry of store B and a `store-manager` of store A
- **WHEN** the store manager requests its detail
- **THEN** the system answers 404

### Requirement: Store audit history covers all changes of the store
`GET /api/stores/{storeId}/audit` SHALL return, for a user with access to the store, the newest 200 audit entries whose store is that store (store, beacon assignment, layout, underlay and catalogue entries), newest first, in the existing response shape.

#### Scenario: Layout activation in the store history
- **GIVEN** a layout version of store A was activated by a store manager
- **WHEN** a region manager of the store's region opens the store history
- **THEN** the history contains the `LAYOUT` / `ACTIVATE` entry with the manager's label

### Requirement: Audit page in the Admin UI
The Admin UI SHALL provide the page "Aenderungsprotokoll" under `/admin/audit/` for the roles `admin`, `region-manager` and `store-manager`. It SHALL offer the filters of the listing API, SHALL load further pages on request, SHALL show before and after snapshots of a selected entry as escaped text with a notice when a snapshot was truncated, and SHALL show an empty state, a loading state and an error state with retry. The store detail history SHALL link to the page with the store filter set.

#### Scenario: Filter and open an entry
- **GIVEN** a store manager opens the audit page
- **WHEN** the manager selects entity type `BEACON` and opens an entry
- **THEN** the table shows only beacon entries of the manager's store and the detail panel shows the escaped before and after text

#### Scenario: Failure
- **GIVEN** the audit API answers 500
- **WHEN** the page loads
- **THEN** an error message with a retry button is shown and no stale entries are displayed
