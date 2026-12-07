## 0. Preconditions

- [ ] 0.1 EP-48 (`add-admin-audit-log`) is merged into `eng/integration`: `git grep -l "class AuditScope\|record AuditScope" backend/indooro_server/src/main` finds `AuditScope.java`, and `BeaconAdminService.assignBeacon` calls `auditLogService.log(AuditScope.of(store), "BEACON", ...)`. If not: stop and report; the change cannot be implemented before.
- [ ] 0.2 `grep -n "scopeOf" backend/indooro_server/src/main/java/at/htl/admin/service/BeaconAdminService.java` shows the private helper `scopeOf(BeaconAssignmentEntity)`. If EP-48 named it differently, use its name and note it in the PR.
- [ ] 0.3 Baseline: `cd backend/indooro_server && ./mvnw -B test -Dtest='AuditScopeWritersTest,BeaconAdminServiceListTest,StoreStaffRoleServiceTest,AuditLogServiceTest'` is green before any edit.
- [ ] 0.4 `docs/engineering/backlog.yaml`: lane `backend-platform` has no change `in-progress` (shared file `BeaconAdminService.java`).

## 1. Tests first (backend, Mockito)

- [ ] 1.1 New `backend/indooro_server/src/test/java/at/htl/admin/service/BeaconMoveAuditTest.java` (setup pattern of `AuditScopeWritersTest.beaconService`: mocked `BeaconRepository`, `BeaconAssignmentRepository`, `StoreRepository`, `AuditLogService`, `AdminAccessService` with an `ADMIN` `CurrentAdminUser`; two stores in two regions). Tests, each red before 2.1:
  - `moveWritesUnassignForOldStoreThenAssignForNewStore`: `InOrder` verifies `audit.log(eq(scopeOfA), eq("BEACON"), eq(beacon.id), eq("UNASSIGN"), anyString(), any(), any())` before `audit.log(eq(scopeOfB), ..., eq("ASSIGN"), ...)`; `scopeOfA` and `scopeOfB` differ in store id and region id.
  - `unassignSnapshotsNameOldAssignmentAndTargetStore`: capture `before` (`BeaconDtos.BeaconAssignmentResponse` with `storeId` of A, `isActive` true) and `after` (`Map` with `unassigned=true`, `movedToStoreId=B`).
  - `firstAssignmentOfFreeBeaconWritesOnlyAssign`: `verify(audit, never()).log(any(AuditScope.class), any(), any(), eq("UNASSIGN"), ...)`, one `ASSIGN`.
  - `assignToCurrentStoreWritesNothing`: `verifyNoInteractions(audit)`.
  - `auditFailureOfUnassignPropagates`: `audit.log(... "UNASSIGN" ...)` throws `IllegalStateException`; `assertThrows`; `ASSIGN` is never written.
  - `moveStillEndsOldAssignmentAndCreatesNewOne`: old entity `isActive` false and `releasedAt` set, new assignment persisted for B (guards the existing behaviour).
- [ ] 1.2 Extend `backend/indooro_server/src/test/java/at/htl/admin/service/StoreStaffRoleServiceTest.java` (existing test around line 108 `assertThrows(ForbiddenException.class, () -> service.assignBeacon(beaconId, storeId))`): a store manager of B moving a beacon that is assigned to A throws `ForbiddenException`, `verifyNoInteractions(auditLogService)` (scenario "without access to the old store").
- [ ] 1.3 `(Lokal: PostgreSQL)` New `backend/indooro_server/src/test/java/at/htl/db/BeaconMoveAuditPostgresIT.java` (pattern of `at.htl.resource.admin.UnderlayPostgresIT`: `@RequiresPostgres @QuarkusTest @TestProfile(PostgresMigrateProfile.class)`, `@Inject BeaconAdminService`, `@InjectMock AdminAccessService` returning an `ADMIN` `CurrentAdminUser`, rows inserted through `DataSource`; `AuditLogGuardPostgresIT` is plain JDBC and does not call services. `@AfterEach` removes its rows, `audit_logs` needs `SET LOCAL indooro.audit_purge = 'on'` inside one transaction, as in `UnderlayPostgresIT`): create two stores in two regions and a beacon, assign to A, move to B through `BeaconAdminService.assignBeacon`; assert (a) `audit_logs` has `ASSIGN`(A), `UNASSIGN`(A), `ASSIGN`(B) with the right `store_id`/`region_id`, (b) `AuditLogRepository.listForStore(A, 200)` shows `UNASSIGN` newest, `listForStore(B, 200)` has no `UNASSIGN`, and `listPage` filtered by the region of A contains the `UNASSIGN` (scenario of the cross-region manager), (c) exactly one active assignment (B), the unique index `uk_beacon_active_assignment` is not violated, (d) a forced failure of the audit insert (for example a `before` snapshot that cannot be serialised, or the trigger of EP-48 via a second test connection) leaves the assignment at A.

## 2. Implementation

- [ ] 2.1 `backend/indooro_server/src/main/java/at/htl/admin/service/BeaconAdminService.java`, method `assignBeacon`: after the same-store early return and before the old assignment is deactivated, compute `AuditScope oldScope = scopeOf(currentAssignment)` and `BeaconDtos.BeaconAssignmentResponse oldSnapshot = toAssignmentResponse(currentAssignment)` when `currentAssignment != null`; after the new assignment is persisted, write `auditLogService.log(oldScope, "BEACON", beacon.id, "UNASSIGN", "Beacon aus Filiale entfernt (verschoben)", oldSnapshot, Map.of("unassigned", true, "movedToStoreId", storeId))` and then the existing `ASSIGN` call. Do not change `ASSIGN`, `RELEASE` or any signature. Make 1.1 and 1.2 green.
- [ ] 2.2 If 1.3 shows a violation of `uk_beacon_active_assignment` on the existing flush order, do not fix it here: record it in the PR under "Found, not fixed" with the stack trace and propose a follow-up idea (one `beaconAssignmentRepository.flush()` after deactivating).

## 3. Documentation

- [ ] 3.1 `docs/engineering/FACTS.md` or the admin audit note named by EP-48 tasks (look up with `grep -rn "ASSIGN" docs/` first): where the list of audit actions is documented, add `UNASSIGN`. If no such list exists, skip and say so in the PR.
- [ ] 3.2 `docs/engineering/backlog.yaml` status of EP-114 is set to `review` when the PR is ready (guide section 7).

## 4. Verification

- [ ] 4.1 `(Lokal: PostgreSQL)` Run `BeaconMoveAuditPostgresIT` explicitly against an isolated database and quote the output in the PR (leave open; in the cloud the command may run, then append "in der Cloud ausgeführt, PR #n" and leave the box open).
- [ ] 4.2 `cd backend/indooro_server && ./mvnw -B test -Dtest='BeaconMoveAuditTest,StoreStaffRoleServiceTest,AuditScopeWritersTest,BeaconAdminServiceListTest,AdminMutationAuditCoverageTest'` green; CI run number in the PR (workflow "Build and Push Backend").
- [ ] 4.3 `cd backend/indooro_server && ./mvnw -B verify` green in CI on the last head (or output quoted).
- [ ] 4.4 `npm run contract:parity` unchanged and green (no API change).
- [ ] 4.5 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` passes.
- [ ] 4.6 Every scenario of `specs/admin-platform-management/spec.md` maps to a test: move/order and snapshots to 1.1 (first two), store A history and region scope to 1.3 (b) and (a), free beacon and same store to 1.1, rollback to 1.1 (unit) and 1.3 (d), forbidden to 1.2. Add the rows to `docs/engineering/routine/SCENARIO-MATRIX.md` in the bookkeeping commit.
- [ ] 4.7 `(Mensch: Team entscheidet die offenen Fragen 1 bis 4 des Designs, vor allem den Namen UNASSIGN gegen RELEASE.)`
