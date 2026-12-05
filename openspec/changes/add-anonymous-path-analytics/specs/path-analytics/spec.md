## ADDED Requirements

### Requirement: Anonymous walk ingest

The backend SHALL accept a finished walk as an unordered set of 1 m grid cells of a store through `POST /api/mobile/path-analytics/stores/{storeId}/walks` without authentication, and SHALL accept no other data with it. The request body MUST contain only `cells`, an array of `[x, y]` integer pairs, each within the current layout grid of the store (`0 <= x < floor(gridSize.width)`, `0 <= y < floor(gridSize.height)`), with at least 3 and at most 2000 distinct cells after removing duplicates. The system MUST reject unknown JSON properties and MUST NOT define a field for session, device, installation, user, timestamp, accuracy or cell order.

#### Scenario: Valid walk is accepted

- **GIVEN** an active store whose layout grid is 40 by 60
- **WHEN** a client posts `{"cells": [[1,2],[1,3],[2,3]]}` to the walks route of that store
- **THEN** the response status is 202 with an empty body

#### Scenario: Cell outside the grid is rejected

- **GIVEN** an active store whose layout grid is 40 by 60
- **WHEN** a client posts a walk that contains `[40, 0]`
- **THEN** the response status is 400 and no counter changes

#### Scenario: Too short or too long walk is rejected

- **WHEN** a client posts a walk with two distinct cells, or with 2001 distinct cells
- **THEN** the response status is 400 and no counter changes

#### Scenario: Extra property is rejected

- **WHEN** a client posts `{"cells": [[1,2],[1,3],[2,3]], "sessionId": "abc"}`
- **THEN** the response status is 400 and no counter changes

#### Scenario: Unknown store

- **WHEN** a client posts a valid walk for a store id that does not exist or is not active
- **THEN** the response status is 404

### Requirement: Counters only, no per-walk record

The system SHALL persist an accepted walk only as increments of two counters for the store and the ISO week (Monday, UTC): the number of walks of the store, and for each distinct cell of the walk the number of walks that touched that cell. The system MUST NOT persist, log or cache the cell list of a single walk, the client address, request headers, a timestamp finer than the week, or any identifier of the sender.

#### Scenario: Two walks are summed

- **GIVEN** no counters for the store in the current week
- **WHEN** two valid walks that both contain cell `[5,5]` are accepted, the second also containing `[6,5]`
- **THEN** the cell counter of `[5,5]` is 2, of `[6,5]` is 1, and the walk counter of the store is 2

#### Scenario: Duplicate cells in one walk count once

- **WHEN** one walk contains `[5,5]` twice
- **THEN** the cell counter of `[5,5]` increases by 1

#### Scenario: Schema has no identifying column

- **WHEN** the migration of this change is applied
- **THEN** the new tables have no column other than store id, week start, cell x, cell y and the counter value

### Requirement: Heat map read with k-anonymity

The backend SHALL expose `GET /api/stores/{storeId}/path-analytics/heatmap` to the roles `admin`, `region-manager` and `store-manager` with access to the store. For each requested week the response MUST contain walk totals and cell counts only when they are at least `k`, where `k` is the configured threshold (default 10) and is never lower than 5; weeks whose store total is below `k` MUST be reported as `suppressed` without numbers, and cells with a count below `k` MUST be omitted. The suppression MUST be applied per week before any summing over a range. The response MUST NOT contain the current, not yet closed week.

#### Scenario: Cell below k is omitted

- **GIVEN** a closed week with store total 25, cell `[5,5]` count 12 and cell `[6,5]` count 9, and `k` = 10
- **WHEN** an admin requests that week
- **THEN** the response lists `[5,5]` with 12 and does not list `[6,5]`

#### Scenario: Week below k is suppressed

- **GIVEN** a closed week with store total 7
- **WHEN** an admin requests that week
- **THEN** the week is returned with `suppressed` true and no walk total or cells

#### Scenario: Range cannot be subtracted

- **GIVEN** week A with cell `[5,5]` count 12 and week B with the same cell count 4, `k` = 10
- **WHEN** an admin requests the range A to B
- **THEN** `rangeCells` contains `[5,5]` with 12 (not 16), so no request can reveal the value 4

#### Scenario: Open week is not served

- **GIVEN** counters exist for the current week
- **WHEN** an admin requests a range that includes the current week
- **THEN** the current week is not in the response

#### Scenario: Threshold floor

- **GIVEN** the configured threshold is 2
- **WHEN** the application starts
- **THEN** the effective threshold is 5 and a warning is logged

#### Scenario: Access control

- **WHEN** a store manager requests the heat map of a store they are not assigned to
- **THEN** the response status is 403

#### Scenario: Invalid range

- **WHEN** `from` is after `to`, or the range exceeds 26 weeks
- **THEN** the response status is 400

### Requirement: Bounded retention

The system SHALL delete path counters of weeks older than the configured retention (default 26 weeks, allowed 4 to 104) by a scheduled job, and SHALL delete a store's counters when the store is deleted.

#### Scenario: Old weeks are purged

- **GIVEN** counters for a week 30 weeks ago and for last week, retention 26 weeks
- **WHEN** the purge job runs
- **THEN** only the older week is deleted

### Requirement: Abuse limits on ingest

The system SHALL limit walk submissions per client address in memory (default 30 per 600 seconds) without storing the address, and SHALL reject request bodies above 32 KiB.

#### Scenario: Rate limit

- **WHEN** one client address posts more walks than the policy allows within the window
- **THEN** further requests receive 429 until the window passes

#### Scenario: Oversized body

- **WHEN** a client posts a body larger than 32 KiB
- **THEN** the response status is 413
