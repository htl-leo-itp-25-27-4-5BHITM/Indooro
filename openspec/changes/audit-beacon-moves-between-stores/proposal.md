## Why

Moving a beacon from store A to store B is one call, `POST /api/beacons/{beaconId}/assign` with the body `{storeId: B}` (`BeaconAdminResource.assignBeacon`, operation id `assignBeacon`, `BeaconAdminService.assignBeacon`). The method ends the active assignment of store A (`isActive = false`, `releasedAt = now`), persists a new assignment for store B and then writes **one** audit row: `BEACON` / beacon id / `ASSIGN` / "Beacon einer Filiale zugeordnet", `before = null`, `after` = the assignment response of store B. Nothing records that the beacon left store A.

Consequences, verified in the code:

- With the store scope of EP-48 (`add-admin-audit-log`, `AuditScope`, `audit_logs.store_id`), the `ASSIGN` row carries only store B. The audit history of store A (`GET /api/stores/{storeId}/audit`, and the scoped list `GET /api/admin/audit-events?storeId=A`) shows the earlier `ASSIGN` of the beacon and never its removal. A store manager of A sees a beacon that was assigned and then silently vanished from the store.
- The dedicated removal path `releaseBeacon` (`POST /api/beacons/{beaconId}/release`) does log `RELEASE` with the old assignment, so the same logical event ("beacon leaves store A") is audited when done through release and unaudited when done through a move. A region manager of A's region is blind to a move into another region.
- The gap was found by the independent review of EP-48 and recorded as "not fixed" (orchestrator rework report of 2026-12-06 afternoon); EP-48 is a pure scope change and deliberately did not add entries.

## What Changes

- `BeaconAdminService.assignBeacon`: when a beacon with an active assignment in another store is assigned to store B, write an additional audit row `BEACON` / beacon id / `UNASSIGN` scoped to the **old** store (and its region), in the same `@Transactional` method, before the `ASSIGN` row of store B. First assignment of a free beacon and assignment to the same store (no-op) write exactly what they write today.
- Entry shape of `UNASSIGN`: summary "Beacon aus Filiale entfernt (verschoben)", `before` = assignment response of store A as it was before the move (`isActive = true`), `after` = `{"unassigned": true, "movedToStoreId": <B>}`. The `ASSIGN` row is unchanged.
- Tests (Mockito, same pattern as `AuditScopeWritersTest` of EP-48) and one explicit PostgreSQL test that proves the history of both stores and the rollback.
- Spec: one ADDED requirement in `admin-platform-management`.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-platform-management`: ADDED requirement "Beacon moves are audited in both stores". It is an ADDED (not MODIFIED) requirement on purpose: EP-48 also modifies the audit requirements of this capability and has not been archived, so a copy of its text would drift.

## Impact

- Backend, one production file: `backend/indooro_server/src/main/java/at/htl/admin/service/BeaconAdminService.java` (method `assignBeacon`, uses the private helper `scopeOf(BeaconAssignmentEntity)` that EP-48 adds). Tests: new `backend/indooro_server/src/test/java/at/htl/admin/service/BeaconMoveAuditTest.java`, new `backend/indooro_server/src/test/java/at/htl/db/BeaconMoveAuditPostgresIT.java`.
- API: none. No new endpoint, no changed request or response; `openspec/specs/shared-api/openapi.yaml` and `npm run contract:parity` are unchanged. The audit entry list gains one more possible value of the free-text `action` column (`UNASSIGN`); `audit_logs.action` is `varchar(40)` without enum or check constraint.
- Migration: none. `UNASSIGN` rows are written with `store_id`/`region_id` by the EP-48 code, so no backfill rule is needed for them.
- Dependencies by EP id: hard EP-48 (`AuditScope`, scope columns, store history read by `store_id`; as long as EP-48 is `blocked` this change cannot be implemented, only specified). No other change touches `BeaconAdminService.assignBeacon`; EP-49 (`add-store-staff-roles`) changed its permission calls and is merged.
- Shared files that can conflict: `BeaconAdminService.java` (EP-48 edits the audit calls in the same method, so merge EP-48 first).
- Cloud class 1 (Mockito, no database). The PostgreSQL test is tagged `(Lokal: PostgreSQL)`, as `UnderlayPostgresIT` and `AuditLogGuardPostgresIT`.
- NOT in this change: backfilling `UNASSIGN` rows for moves that happened before this change (see design open question 2); changing the `ASSIGN` row (`before` stays null); changing `RELEASE`; per-beacon entries when a whole store is archived (`StoreAdminService.archiveStore` ends all assignments and writes one `STORE`/`ARCHIVE` row; open question 3); the admin UI (the action is a plain string in the existing history lists); permission rules of `assignBeacon`.
