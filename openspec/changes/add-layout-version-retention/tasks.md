## 0. Preconditions

- [x] 0.1 Check the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='RetentionPolicyTest,DataRetentionJobTest,DataRetentionServiceTest,RetentionResourceTest,DataInventoryCoverageTest'` passes.
- [x] 0.2 Check that EP-20, EP-52 and EP-47 are on the base branch: `grep -n "restoreLayoutVersion" backend/indooro_server/src/main/java/at/htl/admin/service/StoreLayoutAdminService.java`, `ls backend/indooro_server/src/main/resources/db/migration | grep layout_publications`, `grep -n "layout-versions\|legacy-layout-versions" backend/indooro_server/src/main/java/at/htl/admin/service/RetentionPolicy.java`.
- [x] 0.3 Check for a conflicting retention change: `git log --oneline origin/eng/integration -- backend/indooro_server/src/main/java/at/htl/admin/service/RetentionPolicy.java`. Rebase on it and keep the registry order (new step after `legacy-layout-versions`).
- [ ] 0.4 (Mensch: Team-Entscheid) TD-21: value of `indooro.retention.layout-versions-per-store`. Does not block the implementation; the step ships off.

## 1. Tests first

- [x] 1.1 In `backend/indooro_server/src/test/java/at/htl/admin/service/RetentionPolicyTest.java`: add expectations for nine ids with `layout-versions` after `legacy-layout-versions`, default value 0 and `enabled` false, enabled when 5, property list contains `indooro.retention.layout-versions-per-store`, `validate()` rejects -1 with the property name, accepts 0. Extend the all-ints test constructor calls.
- [x] 1.2 In `.../DataRetentionJobTest.java`: with value 0 the purge is not called and nothing is recorded for `layout-versions`; with value 7 `LayoutVersionRetention.purgeAll(7)` is called once; a throwing purge records `layout-versions` as `FAILED` and `disabled-access` or `audit-actors` (when enabled) still run.
- [x] 1.3 New `.../LayoutVersionRetentionTest.java` (mocked `EntityManager` and `LayoutVersionPurger`): only stores returned by the group-by query are purged, the sum of deleted rows is returned, a `WebApplicationException` (409) for one store lets the others run and ends with an `IllegalStateException` that names the number of skipped stores, an empty result returns 0.
- [x] 1.4 New `backend/indooro_server/src/test/java/at/htl/admin/service/LayoutVersionPurgerPostgresTest.java` (`@RequiresPostgres`, `@QuarkusTest`, `@TestProfile(PostgresMigrateProfile.class)`, pattern of `.../admin/repository/LayoutVersionStoreScopePostgresTest.java`): one test per scenario of `specs/store-layout-management/spec.md` (surplus deleted, ACTIVE outside newest N kept, published version kept with its publication row, restore copy kept, two stores, next version number 13 via `LayoutVersionRepository.nextVersionNo`, second run 0 rows).
- [x] 1.5 In `backend/indooro_server/src/test/java/at/htl/resource/admin/RetentionResourceTest.java`: nine steps in order, `legacy-layout-versions` target not `layout_versions`, `layout-versions` target `layout_versions`, `kind` `COUNT`. Run the new tests and see them fail.

## 2. Registry and configuration

- [x] 2.1 `backend/indooro_server/src/main/java/at/htl/admin/service/RetentionPolicy.java`: constant `P_LAYOUT_VERSIONS = "indooro.retention.layout-versions-per-store"`, field with `@ConfigProperty(defaultValue = "0")`, constructor argument, `defaults()`, step after `legacy-layout-versions`, `require(P_LAYOUT_VERSIONS, ..., 0)`, and the legacy step target `Layout-Index (OpenSearch)`.
- [x] 2.2 `backend/indooro_server/src/main/resources/application.properties`: add `indooro.retention.layout-versions-per-store=0` with a comment "0 = aus; Wert ist eine Team-Entscheidung (TD-21)" in the retention block next to the legacy line.
- [x] 2.3 Check `RetentionStartupValidator` needs no change (it calls `RetentionPolicy.validate()`); if it lists properties, add the new one.

## 3. Purge

- [x] 3.1 New `backend/indooro_server/src/main/java/at/htl/admin/service/LayoutVersionPurger.java` (`@ApplicationScoped`, `@Transactional(TxType.REQUIRES_NEW) long purgeStore(UUID storeId, int keep)`): `storeAdminService.lockStore(storeId)`, then the native delete of design decision 3; return `executeUpdate()`.
- [x] 3.2 New `.../LayoutVersionRetention.java` (`@ApplicationScoped`, `long purgeAll(int keep)`, no transaction): group-by query, loop with per-store catch, exception after the loop when stores were skipped; log counts with `Logger.infof`, no layout content.
- [x] 3.3 `.../DataRetentionJob.java`: inject `LayoutVersionRetention` and `@ConfigProperty(name = "indooro.retention.layout-versions-per-store", defaultValue = "0") int layoutVersionsPerStore`; after the legacy step add `if (layoutVersionsPerStore > 0) { runStep("layout-versions", () -> layoutVersionRetention.purgeAll(layoutVersionsPerStore)); }`; update the class comment.
- [x] 3.4 Make 1.1 to 1.5 green: `cd backend/indooro_server && ./mvnw -B test -Dtest='RetentionPolicyTest,DataRetentionJobTest,LayoutVersionRetentionTest,RetentionResourceTest'`, and the Postgres test with `DB_HOST` and `DB_PORT` set as in CI (`LayoutVersionPurgerPostgresTest`).

## 4. Documentation

- [x] 4.1 `docs/privacy/DATA_INVENTORY.md`, row `layout_versions`: Aufbewahrung `indooro.retention.layout-versions-per-store` (0 = aus, Wert offen, TD-21; behalten werden aktive, veröffentlichte und die neuesten N Versionen), Löschweg `DataRetentionJob` Schritt `layout-versions`; keep the legacy text for the search index; keep the `TEAM-ENTSCHEIDUNG` marker columns. Run `DataInventoryCoverageTest`.
- [x] 4.2 Add a short German paragraph to `docs/pilot-readiness/operations/BACKUP_RESTORE.md` or the retention section of the operations docs (find the place with `grep -rn "retention" docs/pilot-readiness/operations`): what is kept, that purged versions cannot be opened, how to switch on, that a backup is advisable before the first run.

## 5. Neighbouring change files

- [x] 5.1 Do NOT edit `openspec/changes/add-privacy-and-retention-controls/` (change of EP-47, not ours; CLOUD-ROUTINE 2b). The "eight" to "nine" change is carried by the MODIFIED requirements "Retention policy registry" and "Admin retention endpoint" in this change's `specs/data-retention/spec.md` (full text copied from EP-47's delta and changed). Before archiving, compare that copied text with EP-47's current delta; note differences in the PR under "Deviations". EP-47 must be archived before this change is (human step).
- [ ] 5.2 (Mensch: offen beim Abschluss) Replace "Open question 3" remarks: add one line "Retention: see `add-layout-version-retention` (EP-90)" to `openspec/changes/add-layout-save-concurrency-and-history/design.md` and `.../add-layout-publish-workflow/design.md` only if those changes are not archived.

## 6. Verification and hand-over

- [x] 6.1 Run `cd backend/indooro_server && ./mvnw -B verify` (PostgreSQL and OpenSearch reachable as in CI).
- [ ] 6.2 (Mensch) Measure on the pilot database to inform TD-21: `select store_id, count(*), pg_size_pretty(sum(pg_column_size(layout_json))) from layout_versions group by store_id order by 2 desc;`. Record the result in the PR; do not write it into the default.
- [x] 6.3 Run `npx -y @fission-ai/openspec@1.3.1 validate add-layout-version-retention --strict` and `validate --all --strict`.
- [x] 6.4 Run `npm run contract:check` at the repository root and confirm it reports no change (no OpenAPI edit).
- [x] 6.5 Tick completed boxes; write the status note in the PR (property default, TD-21 open) and push on branch `eng/add-layout-version-retention`.
