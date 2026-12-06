## 0. Preconditions

- [ ] 0.1 Confirm `add-staged-store-readiness` (EP-16) is merged: `grep -n "reachedStage" backend/indooro_server/src/main/java/at/htl/admin/readiness/ReadinessDtos.java` finds the field and the report has `stage`, `blockingCount`, `warningCount`, `infoCount`. If not, stop.
- [ ] 0.2 Starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='StoreAdminServiceTest,StoreReadinessResourceTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm test` pass; `ls backend/indooro_server/src/main/resources/db/migration | sort -V | tail -3` for the next free Flyway number.
- [ ] 0.3 Check whether `add-store-staff-roles` (EP-49) is merged; if yes, the new resource uses the same role list as `StoreReadinessResource` after that change (task 2.4).
- [ ] 0.4 Create branch `eng/add-store-list-readiness-overview`; rebase on merged EP-16/EP-49 changes touching `ReadinessDtos.java`, `StoreDtos.java`, `openapi.yaml` and the migration folder.

## 1. Tests first (backend, lane layout)

- [ ] 1.1 `backend/indooro_server/src/test/java/at/htl/admin/readiness/SnapshotStalenessTest.java` (pure): age below, at and above the limit; layout id differs, equal, both null; release flag differs; several reasons together; fresh gives empty reasons.
- [ ] 1.2 `ReadinessSnapshotServiceTest`: mapping of a report (stage, reachedStage, status, counts, layout id, released), replace on second record, a repository failure is swallowed and logged.
- [ ] 1.3 Enum guard test: every `ReadinessStage` value (from EP-16) is accepted by the table check constraint list and by the `readinessStage` filter parser; the admin-ui label map (task 3.1) has the same keys.
- [ ] 1.4 Extend `StoreAdminServiceTest`: filters `readinessStage` (each value, `UNKNOWN`, invalid -> 400), `readinessBlocking` true and false, combination with `hasActiveLayout` and `regionId`, role scope for region-manager and store-manager (store B never appears), constant statement count for a page of 1 and of 20 stores.
- [ ] 1.5 `StoreReadinessOverviewResourceTest`: literal path wins over `/{storeId}`, 400 for 0 ids, 11 ids, duplicate ids, results `refreshed`, `skipped` (snapshot 2 min old), `forbidden` (store-manager, other store), `not_found`, `failed` (catalogue unreachable, status stays 200, other stores continue).
- [ ] 1.6 Extend `StoreReadinessResourceTest`: default radius records the snapshot, `?radius=20` does not, failed report (503) keeps the old snapshot.

## 2. Backend

- [ ] 2.1 Migration `backend/indooro_server/src/main/resources/db/migration/V<next>__store_readiness_snapshot.sql` (design decision 2), `StoreReadinessSnapshotEntity`, `StoreReadinessSnapshotRepository` with `listByStoreIds(Collection<UUID>)` and upsert.
- [ ] 2.2 `ReadinessSnapshotService` (`record`, `refresh`, staleness) and pure `SnapshotStaleness`; config key `indooro.readiness.snapshot.max-age` (default `PT24H`) in `application.properties`.
- [ ] 2.3 `StoreReadinessService.evaluate`: call `record` when `requestedRadius == null`, after the report is built, never failing the report. `LayoutVersionRepository.listActiveVersionIds(Collection<UUID>)`.
- [ ] 2.4 `StoreAdminService.listStores`: parse and apply the two filters (`exists`/`not exists` subqueries), one `listByStoreIds`, one `listActiveVersionIds`, `readiness` in `toSummaryResponse`; `StoreDtos.StoreSummaryResponse` gets `readiness` (new nested record). `StoreAdminResource.listStores` gets the two `@QueryParam`s.
- [ ] 2.5 `StoreReadinessOverviewResource` (`@Path("/api/stores/readiness-overview")`, POST `/refresh`, `@Operation(operationId = "refreshStoreReadiness")`), request and result records, role list as `StoreReadinessResource`.
- [ ] 2.6 Run `cd backend/indooro_server && ./mvnw -B test -Dtest='SnapshotStalenessTest,ReadinessSnapshotServiceTest,StoreAdminServiceTest,StoreReadinessOverviewResourceTest,StoreReadinessResourceTest'`.

## 3. Admin UI (lane admin-ui, `StoresPage.tsx` only)

- [ ] 3.1 Tests first: `admin-ui/src/storeReadinessOverview.test.ts` (stage labels, age text "vor 5 Min.", "vor 3 Std.", "vor 2 Tg.", future time, stale and null handling) and additions to `admin-ui/src/StoresPage.test.ts` (`readStoreQuery`/`storeQueryString`/`storeApiPath` round trip for `stage` and `blocking`, invalid values dropped).
- [ ] 3.2 `admin-ui/src/storeReadinessOverview.ts` (label map, `describeSnapshotAge(computedAt, now)`), `StoresPage.tsx`: `StoreSummary.readiness`, column "Bereitschaft", two filters in the form, refresh button with result line and disabled state, link to the store's readiness page.
- [ ] 3.3 Playwright (existing config): one functional test with a mocked list containing a fresh, a stale and a `null` readiness row and the refresh call (`admin-ui/tests/browser/`, follow the neighbouring stores test); a11y project passes (button has a label, status not by color alone).

## 4. Contract and docs

- [ ] 4.1 `openspec/specs/shared-api/openapi.yaml`: `readiness` object on `StoreSummary`, the two query parameters (description: "Stand der letzten Berechnung"), the refresh path and schemas; then `npm run contract:types` and `npm run contract:check` at the repo root.
- [ ] 4.2 Add a short note to `docs/RUNBOOK.md` (no store setup runbook exists; no readiness text there yet, add a short section): "Bereitschaft in der Storeliste ist ein gespeicherter Stand; Beacon- und Produktänderungen erscheinen erst nach Aktualisierung."

## 5. Verification

- [ ] 5.1 `cd backend/indooro_server && ./mvnw -B verify`; `cd admin-ui && npm test && npm run typecheck && npm run lint && npm run test:browser`; `npm run contract:check`; `npx -y @fission-ai/openspec@1.3.1 validate add-store-list-readiness-overview --strict`.
- [ ] 5.2 (Mensch: Team-Entscheid) Answer the open questions of `design.md` (nightly refresh, viewer refresh, sorting, max age); non-blocking, defaults are implemented.
