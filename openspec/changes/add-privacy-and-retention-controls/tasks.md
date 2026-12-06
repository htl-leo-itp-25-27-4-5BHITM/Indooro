## 0. Preconditions

- [x] 0.1 Check the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='DataRetentionJobTest,DataRetentionServiceTest,ErrorLogServiceTest,AuditLogServiceTest,AccessAssignmentServiceTest,ResourceAnnotationCoverageTest'` passes.
- [x] 0.2 Confirm the members named in `design.md` exist: `admin/service/DataRetentionJob.java` (`purge`, `runStep`), `DataRetentionService.java` (`executeDelete`), `ErrorLogRetentionJob.java` (`purge`), `ErrorLogService.java` (`purgeRetained`, `RetentionResult(expiredDeleted, overflowDeleted)`), `admin/entity/AuditLogEntity.java` (`actorLabel`, `actorSubject`, `beforeJson`, `afterJson`, `summary`), `admin/entity/UserAccessAssignmentEntity.java` (`username`, `email`, `keycloakSubject`, `status`), `resource/admin/AdminApiSupport.java`.
- [x] 0.3 Confirm the lane: `docs/engineering/backlog.yaml` defines `backend-platform` once (defined by EP-46; do not define it again); no other `backend-platform` change is in progress; no contract change is in progress (`api/openapi`, `openspec/specs/shared-api/openapi.yaml`, `admin-ui/src/api/generated`). If one is, do groups 1 to 3 and 5, and wait with group 4.
- [x] 0.4 Check that no environment value below 1 is configured for a retention property: `grep -rn "indooro.retention\|indooro.error-logs\|INDOORO_RETENTION" --include=*.properties --include=*.yaml --include=*.yml --include=*.md . | grep -v node_modules`; also confirm the single replica statement in `docs/pilot-readiness/operations/BACKUP_RESTORE.md`. Anything else found goes into the PR.

## 1. Tests first (backend, no Quarkus where possible)

- [x] 1.1 Create `backend/indooro_server/src/test/java/at/htl/admin/service/RetentionPolicyTest.java`: defaults give the seven ids in the order of the spec scenario "All steps are registered" with values 30/50000, 1, 180, 30, 50, 0, 0 and `enabled` false for the last two; value 0 for `upsell-events`, negative for `error-logs` days, 0 for max rows and for `legacy-layout-versions` each throw `IllegalStateException` whose message contains the property name; -5 for `audit-actor-days` throws; 0 for both opt-in steps passes.
- [x] 1.2 Create `RetentionRunLogTest.java`: no run gives null; `record` then read returns time, count, result; a second record for the same id replaces the first; records for different ids are independent; concurrent records from 8 threads do not lose an id.
- [x] 1.3 Extend `DataRetentionJobTest.java` (keep the four existing tests unchanged): set the new fields of the job (`auditActorDays`, `disabledAccessDays`) and `runLog`; the opt-in steps are not called at 0 and called with the value otherwise; a throwing `purgeUpsellEvents` is recorded `FAILED` and the other steps `OK`; the changed counts are recorded.
- [x] 1.4 Create `ErrorLogRetentionJobTest.java` (pure Mockito): `purge` records `error-logs` with `expiredDeleted + overflowDeleted`, a throwing `purgeRetained` records `FAILED` and does not throw.
- [x] 1.5 Extend `DataRetentionServiceTest.java` (existing pattern with mocked `EntityManager` and `Query`; keep existing tests): `anonymiseAuditActors` issues two statements, the first contains `AuditLogEntity`, `actorSubject = null`, `actorRole <> 'SYSTEM'` and the cutoff parameter, the second contains `USER_ACCESS`, `beforeJson = null`, `afterJson = null`; the return value is the sum of both counts; `anonymiseDisabledAccess` statement contains `UserAccessAssignmentEntity`, the `disabled` parameter bound to `UserAccessStatus.DISABLED`, `email = null`, `anon-`, `not like` and the cutoff.
- [x] 1.6 Create `backend/indooro_server/src/test/java/at/htl/admin/service/RetentionAnonymisationPostgresIT.java` in the pattern of `src/test/java/at/htl/resource/admin/UnderlayPostgresIT.java` (real PostgreSQL through dev services; skip rule as that test): rows for the scenarios "Old human audit entry is anonymised", "User access entry loses personal content", "System and recent rows stay", "Idempotent", "Disabled assignment is anonymised", "Active assignment is never touched" of the spec, asserted by reading the rows back.
- [x] 1.7 Create `backend/indooro_server/src/test/java/at/htl/resource/admin/RetentionResourceTest.java` (`@QuarkusTest`, pattern of `AccessAssignmentResourceTest`): 401 anonymous, 403 for `store-manager` and `region-manager`, 200 for `admin` with seven steps, defaults, `lastRun` null before a run and filled after calling `RetentionRunLog.record` through an injected bean; the body contains no key other than those of the spec.
- [ ] 1.8 Create `backend/indooro_server/src/test/java/at/htl/admin/service/DataInventoryCoverageTest.java` as described in `design.md` D7, including the failure messages (a negative case with a temporary directory that contains a migration with an unlisted table and an inventory without it, driven through a package-private static method taking two paths).

## 2. Domain code

- [x] 2.1 Create `backend/indooro_server/src/main/java/at/htl/admin/service/RetentionPolicy.java` (`@ApplicationScoped`, `@ConfigProperty` for the eight values with the existing names and defaults, `steps()`, `validate()`, constant `ANONYMISED`), record `RetentionStep`, enum `RetentionKind` (`DAYS`, `COUNT`, `MAX_ROWS`); make 1.1 green.
- [x] 2.2 Add `anonymiseAuditActors(Instant now, int days)` and `anonymiseDisabledAccess(Instant now, int days)` to `DataRetentionService.java` (`@Transactional`, same style as `executeDelete`, German Javadoc like the neighbours). If Hibernate rejects the HQL for the UUID cast or enum comparison, use `createNativeQuery` and tag the method comment "PostgreSQL"; make 1.5 and, with Docker, 1.6 green.
- [x] 2.3 Create `RetentionRunLog.java` (`@ApplicationScoped`, `ConcurrentHashMap`, `record`, `last`); make 1.2 green.
- [x] 2.4 Edit `DataRetentionJob.java`: keep the existing `@ConfigProperty` fields and add `auditActorDays` (`indooro.retention.audit-actor-days`, default 0) and `disabledAccessDays` (`indooro.retention.disabled-access-days`, default 0) and `RetentionRunLog runLog`; `runStep(id, step)` records result and count; add the two steps guarded by `> 0`. Edit `ErrorLogRetentionJob.java` to record `error-logs`. Make 1.3 and 1.4 green.
- [x] 2.5 Create `RetentionStartupValidator.java` (`@ApplicationScoped`, `void onStart(@Observes StartupEvent)` calling `RetentionPolicy.validate()`); add a `@QuarkusTest` case in `RetentionResourceTest` or a profile test only if the existing test set-up allows a failing start cheaply, otherwise rely on 1.1 and state it in the PR.
- [x] 2.6 Edit `backend/indooro_server/src/main/resources/application.properties`: add the two properties with German comments next to the existing retention block, value 0, comment that 0 means off.

## 3. Resource

- [x] 3.1 Create `backend/indooro_server/src/main/java/at/htl/admin/dto/RetentionDtos.java` and `backend/indooro_server/src/main/java/at/htl/resource/admin/RetentionResource.java` (`@Path("/api/admin/retention")`, `@RolesAllowed("admin")`, `@Tag(name = "admin-retention")`, `@Operation(operationId = "getRetentionPolicy")`, `GET`); make 1.7 green.
- [x] 3.2 Run `cd backend/indooro_server && ./mvnw -B test -Dtest='RetentionPolicyTest,RetentionRunLogTest,DataRetentionJobTest,ErrorLogRetentionJobTest,DataRetentionServiceTest,RetentionResourceTest,ResourceAnnotationCoverageTest'`.

## 4. Contract

- [x] 4.1 Add `/api/admin/retention` and the schemas `RetentionResponse`, `RetentionStep`, `RetentionLastRun` to `openspec/specs/shared-api/openapi.yaml` next to `/api/admin/error-logs`: `x-indooro-access: role:admin`, `x-indooro-consumers: [api-tests]`, `401` and `403` responses, description of the in-memory `lastRun`.
- [ ] 4.2 At the repo root run `npm ci --no-audit --no-fund && npm run contract:types`, then `npm run contract:check` and `npm run contract:test`; commit the regenerated `admin-ui/src/api/generated` files. `npm run contract:mobile:check` must report no change.

## 5. Documentation

- [ ] 5.1 Create `docs/privacy/DATA_INVENTORY.md` (German, table columns of `design.md` D7): one row per Flyway table (all tables of `V1` to `V20`: list them with `grep -il "create table" backend/indooro_server/src/main/resources/db/migration/*.sql` and read each file), the OpenSearch product index (`opensearch.index`), `error_logs`, device recordings, field recordings (`scripts/field/*`, `NavigationFixtures/recordings/`), lab browser storage, backups (`BACKUP_RESTORE.md`), application logs. Facts only, with file references; legal columns `TEAM-ENTSCHEIDUNG`; short intro stating that it is an engineering inventory and not legal advice; a section "Neuen Speicher eintragen" with the rule that a new table or registry step needs a row (the test enforces it).
- [ ] 5.2 Add one link line to `docs/pilot-readiness/operations/README.md` pointing to the inventory and to `GET /api/admin/retention`.
- [ ] 5.3 Make 1.8 green: `cd backend/indooro_server && ./mvnw -B test -Dtest=DataInventoryCoverageTest`.
- [ ] 5.4 (Mensch: Team) Review the rows for device, field, lab and backup stores (not machine-checked) and fill the legal columns after TD-15.

## 6. Verification and hand-over

- [ ] 6.1 Run `cd backend/indooro_server && ./mvnw -B verify` (Docker for dev services; integration test 1.6 needs it).
- [ ] 6.2 Run at the repo root `npm run contract:check` and `npx -y @fission-ai/openspec@1.3.1 validate add-privacy-and-retention-controls --strict`.
- [ ] 6.3 Check that no file outside the paths of the Impact section changed: `git diff --stat origin/eng/integration...HEAD`.
- [ ] 6.4 (Mensch: Team) Decide TD-15 (legal wording, periods of the opt-in steps) before any opt-in step is enabled in a real environment; the code ships with both off.
