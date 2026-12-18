## 0. Preconditions

- [x] 0.1 Check the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='BeaconAdminServiceListTest,BeaconRepositoryAssignmentQueryTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm test` pass.
- [x] 0.2 Read `BeaconAdminService.createBeacon`, `bulkCreate`, `validateAndNormalizeIdentity`, `BeaconIdentityUtil`, `BeaconDtos`, `BeaconAdminResource`, `admin-ui/src/catalogCsv.ts` and `BeaconsPage.tsx` (`parseBulkBeacons`, `assignBeaconsToStore`); check whether EP-14 (`unify-beacon-registry-identity`) is merged (`git log --oneline origin/eng/integration -- backend/indooro_server/src/main/java/at/htl/admin/entity/BeaconEntity.java`); if yes, do group 6 too, otherwise skip it.
- [x] 0.3 Create branch `eng/add-beacon-inventory-import` from `eng/integration`.
- [ ] 0.4 (Mensch: Team) Ask the team for a sample vendor export to align the column aliases (design open question 3). Does not block.

## 1. Tests first (backend)

- [x] 1.1 `backend/indooro_server/src/test/java/at/htl/admin/service/BeaconInventoryPlannerTest.java` (plain JUnit, no Quarkus): one test per code of the spec (`CODE_MISSING`, `CODE_TOO_LONG`, `CODE_DUPLICATE_IN_FILE`, `CODE_TAKEN`, `UUID_INVALID`, `IDENTITY_INCOMPLETE`, `NUMBER_OUT_OF_RANGE`, `IDENTITY_DUPLICATE_IN_FILE`, `IDENTITY_TAKEN`, `NOTES_TOO_LONG`, `RADIO_OUT_OF_RANGE`), `UNCHANGED` against an active and an archived existing beacon, code-only and identity-only matches rejected, case-insensitive codes, hyphenated and upper-case UUID, UUID-only identity, warnings `RADIO_NOT_STORED` and `UUID_ALL_ZERO`, a rejected row not reserving its code, row order permutation gives the same classes. Tests fail (class missing).
- [x] 1.2 Parity test in the same file: for 20 generated valid and invalid rows the planner's accept/reject decision equals what `BeaconAdminService.validateAndNormalizeIdentity` plus the two uniqueness checks decide (call `createBeacon` in a `@QuarkusTest` `BeaconInventoryImportTest`, see 1.3, or compare with `BeaconIdentityUtil` results directly in the plain test).
- [x] 1.3 `backend/indooro_server/src/test/java/at/htl/admin/service/BeaconInventoryImportTest.java` (`@QuarkusTest`, pattern of `BeaconAdminServiceListTest`): dry run writes nothing; apply creates beacons with different UUIDs and majors; one rejected row creates nothing; re-import is all `UNCHANGED` and adds no `audit_logs` row; 1000 rows apply works and 1001 rows give 400; roles: `admin` 200, `region-manager` and `store-manager` 403 for dry run and apply, anonymous 401; created beacons appear in `GET /api/beacons`.

## 2. Backend

- [x] 2.1 `BeaconDtos.java`: add records `BeaconInventoryRow`, `BeaconInventoryImportRequest`, `BeaconInventoryResultRow`, `BeaconInventoryImportResponse` per design "Data shapes" (Bean Validation only for structure and size: `@NotEmpty`, `@Size(max = 1000)`, `@NotNull @Min(1)` line).
- [x] 2.2 New `admin/service/BeaconInventoryPlanner.java`: final class with static `plan(List<BeaconInventoryRow>, List<ExistingBeacon>)`; uses `BeaconIdentityUtil`; no CDI, no database. Make 1.1 green.
- [x] 2.3 `BeaconRepository.java`: `listAllForInventory()` returning id, code, identity key, status for all beacons in one query (no entity graph, no assignments).
- [x] 2.4 `BeaconAdminService.importInventory(request)`: `adminAccessService.requireAdmin()` first; plan; return the report for `dryRun` or when any row is `REJECTED`; otherwise create entities for `NEW` rows (same field assignment as `createBeacon`, `status ACTIVE`, trimmed notes) and log `BEACON/CREATE` per beacon through `auditLogService.log`; do not call `createBeacon` (it re-runs two lookups per row). `@Transactional`. Make 1.2 and 1.3 green.
- [x] 2.5 `BeaconAdminResource.java`: `@Operation(operationId = "importBeaconInventory") @POST @Path("/inventory-import") @RolesAllowed("admin")`; message for more than 1000 rows in German via the existing exception mapper (400).
- [x] 2.6 Run `cd backend/indooro_server && ./mvnw -B test -Dtest='BeaconInventory*Test,BeaconAdminServiceListTest'`.

## 3. Contract

- [x] 3.1 `openspec/specs/shared-api/openapi.yaml`: path `/api/beacons/inventory-import` (`x-indooro-access: role:admin`, `x-indooro-consumers: [admin-ui]`, responses 200, 400, 403) and schemas of 2.1 next to `BeaconBulkCreateRequest`.
- [x] 3.2 `npm run contract:types` then `npm run contract:check` at the repository root; commit the regenerated `admin-ui/src/api/generated/schema.d.ts` and the two `META-INF/resources/*/types/api.d.ts`.

## 4. Admin UI logic, tests first

- [x] 4.1 `admin-ui/src/beaconInventoryCsv.test.ts` (flat in `src/`, matched by `npm test`): header aliases, separators `;` `,` tab, BOM, quoted fields, empty lines skipped, line numbers from the file (header is line 1), unknown columns listed, missing `beaconCode` or `uuid` column stops with a German message, numbers parsed (`""` to null, `"12a"` kept as invalid so the server reports `NUMBER_OUT_OF_RANGE`), more than 1000 rows refused before the call, template text round-trips through the parser. Fails first.
- [x] 4.2 `admin-ui/src/beaconInventoryCsv.ts`: pure functions `parseInventoryCsv(text)`, `inventoryTemplate()`, `summariseResult(response)`, `reasonText(code)` (German texts for every code of the spec); reuses `parseCsv` and `decodeCsvBytes` from `catalogCsv.ts`. Make 4.1 green.

## 5. Admin UI component

- [x] 5.1 `admin-ui/src/BeaconInventoryImport.tsx`: file input (`.csv`) plus paste area, "Vorlage herunterladen", button "Prüfen" (dry run), result table with filter Neu, Unverändert, Abgelehnt, line number, code, message and warnings, button "Anlegen" enabled only when the last dry run had no rejected row and the input is unchanged, optional target store (reuse the store select of `BeaconsPage` and `assignBeaconsToStore`), success notice; keyboard operable, labels, `role="status"` for results; German texts.
- [x] 5.2 `BeaconsPage.tsx` (lazy route since EP-100): mount the component next to the existing bulk panel for `admin` only; keep `parseBulkBeacons` and its tests untouched. Add a component-free logic test for the enable rule in `beaconInventoryCsv.test.ts`.
- [x] 5.3 Browser test (`admin-ui/tests/browser/beacon-inventory-import.spec.ts`) (pattern of `admin-ui/tests/browser/beacons.spec.ts`, mocked API): upload a CSV with one rejected row, see the row message, fix, apply. Run `cd admin-ui && npm test && npm run build`; browser suite per `admin-ui/package.json` if Playwright is installed, otherwise tag `(Lokal: Playwright-Browser)`.
- [x] 5.4 Docs: add the CSV format, template and the "alles oder nichts" rule to `docs/pilot-readiness/operations/STORE_DATA_ENTRY.md` (and a pointer in `docs/pilot-readiness/hardware/ADMIN_BEACONS_EINTRAGEN.md`).

## 6. Radio persistence (only after EP-14 is merged; otherwise leave unticked and note it in the PR)

- [ ] (Mensch: offen beim Abschluss, wartet auf EP-14) 6.1 Re-check the ranges against EP-14's migration and `BeaconDtos`; add a planner test and map `txPowerDbm`, `advIntervalMs` onto the new `BeaconEntity` fields in `importInventory`; remove the `RADIO_NOT_STORED` warning; update scenario "Radio value is echoed as not stored" of the delta spec to storing.
- [ ] (Mensch: offen beim Abschluss, wartet auf EP-14) 6.2 Test: imported beacons return the radio values in `BeaconResponse`; an `UNCHANGED` row does not overwrite stored radio values.

## 7. Final verification

- [x] 7.1 `cd backend/indooro_server && ./mvnw -B test`, `cd admin-ui && npm test && npm run build`, root `npm run contract:check`.
- [x] 7.2 `npx -y @fission-ai/openspec@1.3.1 validate add-beacon-inventory-import --strict`.
- [x] 7.3 PR against `eng/integration` with "Deviations" (EP-14 state, group 6 done or skipped, overlap with EP-49 annotations). — erledigt durch Merge (Abschluss 2026-12-07)
