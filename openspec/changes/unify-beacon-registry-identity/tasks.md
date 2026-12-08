## 0. Preconditions

- [ ] 0.1 (Mensch: Team-Entscheid) BLOCKER for merge: backend owner approves the migration and the binder run (AD-8). Record the approval and the target environments in the PR description. Coding and review may start without it.
- [ ] 0.2 Check the starting state: `ls backend/indooro_server/src/main/resources/db/migration | sort -V | tail -3` (take the next free number; `V27__store_staff_roles.sql` was the latest on `eng/integration` at 2026-12-07; V22, V25, V26 are taken; V23 is reserved by EP-48 (`add-admin-audit-log`, not merged); V24 is unused), `cd backend/indooro_server && ./mvnw -B test -Dtest='StoreReadinessEvaluatorTest,MobileLayoutEtagServiceTest,BeaconAdminServiceListTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm test` pass.
- [ ] 0.3 Check which of EP-12, EP-13, EP-15, EP-16 merged (`git log --oneline origin/main -- backend/indooro_server/src/main/resources/db/migration`); use the next free Flyway version and rebase on changes to `StoreReadinessEvaluator.java`, `ReadinessDtos.java`, `LayoutEditor.tsx`, `openapi.yaml`.
- [ ] 0.4 Create branch `eng/unify-beacon-registry-identity` from `main`; commit small, push often.

## 1. Tests and fixtures first

- [ ] 1.1 Add `backend/indooro_server/src/test/resources/layouts/beacon-legacy-copy.json` (beacons with only `beaconUUID/beaconMajor/beaconMinor`), `beacon-editor-copy.json` (with `uuid/major/minor/identityKey/beaconDbId`) and `beacon-unbound-plan.json` (positions with `planMinor` only).
- [ ] 1.2 Add `swift/indooro-EinkaeuferFinal/Fixtures/store-layout-enriched.json` (mobile response with both spellings and radio keys) and a decode test in `Packages/IndooroKit/Tests/IndooroModelsTests` (create the file next to existing decode tests; check `ls` first). (Lokal: macOS/Xcode)
- [ ] 1.3 Write failing JUnit tests for `LayoutBeaconResolver` (order: `beaconDbId`, identity, code; ambiguous; placeholder UUID unmatched; spelling variants; UUID case and dashes).

## 2. Registry columns and API

- [ ] 2.1 Flyway `V<next>__beacon_radio_configuration.sql` with the six nullable columns and CHECK constraints of design decision 1; `BeaconEntity` fields with `@Column` names.
- [ ] 2.2 `BeaconDtos`: add optional fields to `BeaconCreateRequest`, `BeaconBulkCreateRequest`, `BeaconResponse`; new `BeaconRadioRequest`; Bean Validation for ranges, `batteryDate` check in the service.
- [ ] 2.3 `BeaconAdminService.createBeacon`/`bulkCreate`/`toResponse` use the fields; new `updateRadio(UUID, BeaconRadioRequest)` with `requireBeaconAccess`, audit `BEACON/RADIO_UPDATE`; `updateBeacon` untouched (test that radio values survive a `PUT`).
- [ ] 2.4 `BeaconAdminResource`: `PATCH /{beaconId}/radio` with `@Operation(operationId = "updateBeaconRadio")`; tests for 200, 400 range, 403 other store, audit entry.
- [ ] 2.5 Update `openspec/specs/shared-api/openapi.yaml` (beacon schemas, new endpoint) and run `npm run contract:types`, `npm run contract:check`.

## 3. Resolver, canonical save, enrichment

- [ ] 3.1 Implement `admin/service/LayoutBeaconResolver.java` (pure; input assignments, output per element `Bound(beacon)|Unbound(reason)`), make 1.3 pass.
- [ ] 3.2 `StoreLayoutAdminService.normalizeLayout`/`saveLayoutVersion`: apply the resolver, set `beaconDbId`/`beaconId`, refresh identity copies in both spellings; activation check for invalid `beaconDbId` extends `validateAssignedBeacons`. Tests in a new `StoreLayoutBeaconBindingTest` (the three scenarios of the spec, draft keeps invalid reference, activation rejects it, `activateLayoutVersion` does not rewrite JSON).
- [ ] 3.3 `MobileStoreService`: lazy enrichment (only for 200), registry identity in both spellings plus radio keys including `measuredPowerDbm`, no mutation of stored JSON (assert by comparing the entity JSON before and after); `LayoutEtag.ofActiveLayoutWithBeacons(...)` per design decision 4 and tests in `MobileLayoutEtagServiceTest` (unbound store keeps old ETag value; registry edit changes it; release of a bound beacon changes it).
- [ ] 3.4 Resource-level test in `MobileLayoutEtagTest` style: 304 with current ETag does not call the enrichment path (verify with a counting stub).
- [ ] 3.5 Measure and note the added cost: run the layout endpoint test with a 5000-element layout and 100 bound beacons, record time per request in the PR description (no absolute target; report if the added time exceeds 5 ms median on the CI runner).

## 4. Readiness

- [ ] 4.1 `StoreReadinessEvaluator.parseElement` reads `beaconDbId`; bound elements use registry identity; add `BEACON_REFERENCE_INVALID` (BLOCKING) and `BEACON_UNBOUND_LEGACY` (WARNING); adjust the `BEACON_WITHOUT_IDENTITY` message; `ReadinessCounts.beaconsWithMeasuredPower` via a secondary constructor so existing call sites compile; `AssignedBeacon` gets the radio fields through a secondary constructor.
- [ ] 4.2 `StoreReadinessService.toAssignedBeacon` passes the radio fields; extend `StoreReadinessEvaluatorTest` with the three scenarios and regression tests that the 20 existing codes behave as before for unbound legacy layouts.
- [ ] 4.3 `admin-ui/src/api/readiness.ts`, `readiness.ts` (`BEACON_CONSISTENCY_CODES` gets the new codes), `ReadinessPage.tsx` texts; unit tests in `readiness.test.ts`.

## 5. Binder

- [ ] 5.1 `admin/service/LayoutBeaconBinder.java` and `resource/admin/LayoutBeaconBindingResource.java` (`POST /api/admin/layout-beacon-binding`, role `admin`), report records, 50-version batches, audit `LAYOUT/BIND_BEACONS`, dry run default, STRIP guarded by `confirmWindow=true`.
- [ ] 5.2 Tests `LayoutBeaconBinderTest`: dry run changes nothing, BIND adds only `beaconDbId` (compare JSON diff keys), idempotent second run, statuses filter, ambiguous and unassigned reasons, 403 for non-admin, STRIP refused without `confirmWindow`.
- [ ] 5.3 Dry-run the binder logic over every beacon-bearing layout in the repository (test resource copies) and commit the summary as `src/test/resources/layouts/binder-expected.json`.
- [ ] 5.4 OpenAPI entry for the binder; `npm run contract:check`.

## 6. Admin UI

- [ ] 6.1 `BeaconsPage.tsx`: columns, edit dialog for radio fields (calls the new PATCH), optional shared fields in the bulk form; update `api` types; unit tests in `BeaconsPage.test.ts`; Playwright `beacons.spec.ts` cases (view, edit, validation error).
- [ ] 6.2 `LayoutEditor.tsx`: retain the existing `beaconDbId` writes in `createAtWorld` and the inspector select, and show registry radio data read-only; keep writing identity copies during the window.
- [ ] 6.3 `planImport.ts`: remove `PLACEHOLDER_BEACON_UUID` usage, emit unbound positions with `planMinor`; update `planImport.test.ts`.
- [ ] 6.4 "Plan-Positionen binden" dialog with suggestions (exactly one unused assigned beacon with equal minor) and one-command apply; unit test for the suggestion function; Playwright `editor-plan-import.spec.ts` extended (import, suggestions, confirm, undo).
- [ ] 6.5 `validation.ts`: unbound positions give a warning `beacon-unbound` with a link to the dialog; publish prompt lists them.
- [ ] 6.6 `npm test`, `npm run lint`, `npm run typecheck`, `npm run test:browser`, `npm run build`.

## 7. Compatibility checks

- [ ] 7.1 `npm run test:swift-layout` (and `test:swift-routing`) pass with the enriched fixture; (Lokal: macOS/Xcode) run the Swift decode test of 1.2 and `swift test` in `Packages/IndooroKit`.
- [ ] 7.2 `scripts/field/fetch_layout.py` against a mock of the enriched response: add a case to `scripts/field/test_fetch_layout.py` (both spellings present, same identity) and run `python3 -I -m unittest discover scripts/field`.
- [ ] 7.3 Update `StoreOnboardingFullRunIT` payload to place a bound beacon and keep a legacy-copy beacon; run `scripts/ops/full_run/run_full_local.sh` (Lokal: Docker, JDK 21) and note the result; this also exercises the Flyway migration against Postgres.

## 8. Phases 2 and 3 (only after the team fixes the compatibility window)

- [ ] 8.1 (Mensch: Team-Entscheid) Decide window length and minimum app build; record it in `design.md`.
- [ ] 8.2 Editor stops writing identity copies; validator warns on contradicting copies. Tests and Playwright update.
- [ ] 8.3 (Mensch) Backup, then run the binder in `STRIP` mode per store after a dry run; record counts in the rollout note.

## 9. Documentation

- [ ] 9.1 Update `docs/pilot-readiness/hardware/BEACON_STANDARD.md`, `ADMIN_BEACONS_EINTRAGEN.md` and `operations/STORE_DATA_ENTRY.md` (German): fields in the admin page replace the paper columns; measured power versus TX power.
- [ ] 9.2 Add the rollout runbook (backup, binder dry run, BIND, check readiness) to `docs/pilot-readiness/operations/RELEASE_RUNBOOK.md` or a new section in `MARKT_EINRICHTEN.md`.
- [ ] 9.3 Correct the stale statement in `STORE_DATA_ENTRY.md` that `BEACON_STANDARD.md` does not exist (audit 03 section 6.1).

## 10. Verification and hand-over

- [ ] 10.1 Run `cd backend/indooro_server && ./mvnw -B verify` and `cd admin-ui && npm test && npm run test:browser`.
- [ ] 10.2 Run `npm run contract:check` and `npx -y @fission-ai/openspec@1.3.1 validate unify-beacon-registry-identity --strict`, then `validate --all --strict`.
- [ ] 10.3 Tick completed checkboxes; leave (Lokal) and (Mensch) items open with a note.
- [ ] 10.4 Write the status note in the PR description (migration number used, binder report of the repository layouts, open decisions) and push on branch `eng/unify-beacon-registry-identity`.
