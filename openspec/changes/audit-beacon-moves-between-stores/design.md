## Context

Basis of this plan: EP-48 is still the open pull request #371 (branch `eng/add-admin-audit-log`, not merged into `eng/integration`). `AuditScope`, `scopeOf(...)`, the scope columns and `AuditScopeWritersTest` exist only on that branch; this plan names them as read there (commit `06e694e5`). Names may change before EP-48 merges: task 0.1 and 0.2 re-check them.

Verified code (base `eng/integration` at planning time, plus the EP-48 branch `eng/add-admin-audit-log`, not merged yet):

- `BeaconAdminResource.assignBeacon` (`@POST /api/beacons/{beaconId}/assign`, request `BeaconDtos.BeaconAssignRequest(storeId)`) calls `BeaconAdminService.assignBeacon(UUID beaconId, UUID storeId)`; `DemoStoreSeeder.ensureBeacons` calls the same method for free beacons.
- `assignBeacon` (`@Transactional`; on `eng/integration` starting with `requireWrite()`, which the EP-48 branch does not have yet, it predates EP-49): `requireWrite()`, `requireActiveBeacon`, `requireActiveStore`, `requireStoreAccess(store.id)`, loads `currentAssignment = beaconAssignmentRepository.findActiveByBeaconId`, `requireBeaconAccess(currentAssignment, true)` (which calls `requireStoreAccess(currentAssignment.store.id)` for an assigned beacon, so a move needs access to the old **and** the new store). Same store: returns the current assignment, no audit row. Otherwise: old assignment `isActive=false`, `releasedAt=now`; new `BeaconAssignmentEntity` persisted; `auditLogService.log("BEACON", beacon.id, "ASSIGN", "Beacon einer Filiale zugeordnet", null, response)`.
- `releaseBeacon` logs `RELEASE` with `before = toAssignmentResponse(assignment)` (built after `isActive` was set to false, so the snapshot shows `isActive=false`) and `after = {"released": true}`. `archiveBeacon` logs `ARCHIVE` after ending the assignment.
- Audit entry: table `audit_logs`, `AuditLogEntity` (entity type, entity id, `action` varchar(40), actor role/label/subject, `summary` text, `before_json`/`after_json` jsonb, `created_at`). After EP-48: `store_id`, `region_id`, `AuditScope(storeId, regionId)`, `AuditLogService.log(AuditScope, entityType, entityId, action, summary, before, after)`, and in `BeaconAdminService` the helper `scopeOf(assignment)` (store of the assignment, or `NONE`). `ASSIGN` is written with `AuditScope.of(store)` (store B).
- Database: partial unique index `uk_beacon_active_assignment` on `beacon_assignments(beacon_id) WHERE is_active = TRUE` (V1). Persisting the new assignment before the old one is flushed as inactive can violate it, depending on Hibernate's flush order. The current code relies on the flush order of the persistence context; this change must not make that worse and proves the whole move against PostgreSQL (task 4.1).
- Existing tests near this code: `BeaconAdminServiceListTest` (list queries, scope), `StoreStaffRoleServiceTest` (a `STORE_VIEWER` cannot call `assignBeacon`; no test covers a store manager moving a beacon out of a foreign store), `StoreStaffRoleMatrixTest`, `AuditLogServiceTest`, `MobileStoreBeaconResolutionTest`, and on the EP-48 branch `AuditScopeWritersTest` (`beaconAssignCarriesTheTargetStore`, `beaconReleaseCarriesTheStoreOfTheReleasedAssignment`). No test covers the move from one store to another.

## Goals / Non-Goals

Goals: every change of the beacon-to-store assignment that ends an assignment appears in the audit history of the store that lost the beacon; actor, time and both stores can be read from the two rows; no change of API, permissions or the `ASSIGN` row.

Non-goals: see proposal "NOT in this change".

## Decisions

### D1 Action name `UNASSIGN`, not a second `RELEASE`

Write the new row with action `UNASSIGN`; keep `RELEASE` for the explicit release endpoint. Alternatives: (a) reuse `RELEASE`: one name for "beacon leaves a store", no new value, and `V23` of EP-48 already knows `RELEASE` for its backfill; but then a reader cannot tell a release from a move, and the idea text and the EP-48 review ask for `UNASSIGN`. (b) A single new action `MOVE` on both stores: rejected, the store A history would show an entry that is not "the removal" and filters by action would need to know both stores. Default is `UNASSIGN`; open question 1 lets the team pick (a).

### D2 Entry shape

`entityType = "BEACON"`, `entityId = beacon.id`, `action = "UNASSIGN"`, summary `"Beacon aus Filiale entfernt (verschoben)"` (German, as all summaries), `before = toAssignmentResponse(currentAssignment)` built **before** `isActive` is set to false (so it shows the real state: store A, `isActive: true`, `assignedAt`), `after = Map.of("unassigned", true, "movedToStoreId", storeId)`. Scope `scopeOf(currentAssignment)` = `AuditScope.of(storeA)`: store id of A and the region of A at write time. The `ASSIGN` row keeps `AuditScope.of(storeB)`; its shape is unchanged (`before` null) because readers and the EP-48 backfill rule (`after_json->>'storeId'`) depend on it. Consequence: a move across regions is visible to the region manager of A (UNASSIGN) and of B (ASSIGN); each sees their own side.

### D3 Order and transaction

Both rows are written inside the existing `@Transactional` method, `UNASSIGN` first, then `ASSIGN`, so the stored order of `created_at` follows the cause. `AuditLogService.log` is `@Transactional` (joins the caller). A failure of either audit write propagates and rolls back the whole move (assignments and both rows); this is the behaviour of all PostgreSQL writers ("fail with the mutation", EP-48 design context). Same-microsecond ties are resolved by the id tie-break of the history queries (`created_at desc, id desc`), which is random for UUIDs; the unit test asserts call order, and open question 4 asks whether the pair needs a stable order in the UI.

### D4 What counts as a move

Only the branch `currentAssignment != null && !currentAssignment.store.id.equals(storeId)`. Not touched: free beacon (no UNASSIGN, no old store), same store (early return), `releaseBeacon` (already `RELEASE`), `archiveBeacon` (already `ARCHIVE` with the old store scope after EP-48). The implementation computes `AuditScope oldScope = scopeOf(currentAssignment)` and `BeaconAssignmentResponse oldSnapshot` before the first mutation, so no lazy-loading of the old store happens after the deactivation.

### D5 No guard entry needed

`AdminMutationAuditCoverageTest` (EP-48) maps `BeaconAdminResource#assignBeacon=BEACON` per method, not per action; no new entry. The test of this change asserts the action values directly.

### D6 Historic moves are not reconstructed

Moves before this change have no `UNASSIGN`. `beacon_assignments` (`released_at`, `store_id`) could reconstruct them, but audit rows are append-only after EP-48 and a back-dated row would claim an actor that is unknown. Open question 2.

## Data shape (example, store A id `a…`, store B id `b…`)

```json
{"entityType":"BEACON","entityId":"<beacon>","action":"UNASSIGN","storeId":"a…","regionId":"<region of A>",
 "summary":"Beacon aus Filiale entfernt (verschoben)",
 "before":{"id":"<assignment A>","beaconId":"<beacon>","beaconCode":"B-1","storeId":"a…","storeCode":"A-1","isActive":true},
 "after":{"unassigned":true,"movedToStoreId":"b…"}}
```

## Error cases

- Caller lacks access to the old store: `requireBeaconAccess` throws before any write; no row (scenario in the spec, existing test `StoreStaffRoleServiceTest` is extended).
- Archived target store or archived beacon: rejected before any write, unchanged.
- Audit write fails: transaction rolls back, old assignment stays active (task 4.1 proves it on PostgreSQL).

## Risks

- Flush order against `uk_beacon_active_assignment` is outside this change but the PostgreSQL test exercises a real move for the first time; if it fails on the existing code, that is a separate bug to report under "Found, not fixed" (the fix would be one `flush()` after deactivating, which belongs to its own change).
- EP-48 is `blocked` (bundle budget, baseline check) although its backend part is on its branch: this change cannot start before EP-48 is merged into `eng/integration`.

## Migration

None. No Flyway file, no data change.

## Open questions for the team

1. Action name for the move row: `UNASSIGN` (default here, as in the idea text) or reuse `RELEASE` so that "beacon left store" has one name (see D1).
2. Should the moves of the past be reconstructed from `beacon_assignments` as marked system rows (actor `SYSTEM`, summary says "rekonstruiert")? Default: no.
3. Store archive ends all active assignments with one `STORE`/`ARCHIVE` row only; should each beacon get its own `RELEASE` row in the store history? Default: no, separate idea if wanted.
4. Both rows of a move are written in the same transaction a few microseconds apart. Is the random id tie-break acceptable for the history list, or should the UI show them as one grouped event?
