## 0. Preconditions

- [ ] 0.1 Check the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='MobileRateLimitFilterTest,RateLimiterTest,ResourceAnnotationCoverageTest'` passes; at the repo root `npm ci --no-audit --no-fund && npm run contract:check` passes (if `contract:parity` cannot run locally, record it and rely on CI).
- [ ] 0.1a Check `docs/engineering/backlog.yaml`: team decision `TD-14` is answered (this change is not `blocked-team`) and the answer on scope text (`project-overview`, TSD NFR-07) is recorded. If the answer is no, stop and do not implement.
- [ ] 0.2 Confirm the files named in `design.md` still exist with these members: `config/RateLimiter.java` (`Policy`, `tryAcquire`), `config/MobileRateLimitFilter.java` (`clientKey` logic to copy), `admin/service/MobileStoreService.java` (`getCurrentLayoutWithEtag`), `admin/service/AdminAccessService.java` (`requireStoreAccess`), `admin/entity/StoreEntity.java` (`@Table(name = "stores")`), `resource/admin/StoreLayoutUnderlayResource.java` (annotation pattern), `src/main/resources/db/migration` (find the next free `V` number), `docs/pilot-readiness/operations/`.
- [ ] 0.3 Confirm the lane: `docs/engineering/backlog.yaml` defines lane `backend-platform` (if no other change defined it yet, add the line given in task 6.1); no other `backend-platform` change is in progress; no contract change is in progress (`api/openapi` rule). Create branch `eng/add-anonymous-path-analytics` from `eng/integration`.

## 1. Tests first (pure)

- [ ] 1.1 Create `backend/indooro_server/src/test/java/at/htl/analytics/IsoWeekTest.java`: Monday start in UTC for Sunday 23:59:59Z, Monday 00:00:00Z, year boundary (2026-12-31, 2027-01-01), last closed week at a Monday and at a Sunday.
- [ ] 1.2 Create `PathWalkValidatorTest.java`: dedupe, 3 minimum, 2000 maximum, bounds against fractional grids (width 40.7 gives cols 40), negative, non-integer, null, empty.
- [ ] 1.3 Create `PathAggregationPolicyTest.java`: k floor 5, per-week suppression, cell omitted below k, range sum of passed weeks only (spec scenario "Range cannot be subtracted" with the numbers 12 and 4), suppressed week has no numbers, max 26 weeks, current week excluded, deterministic ordering (week, y, x).
- [ ] 1.4 Create `PathAnalyticsRateLimitFilterTest.java` (pattern of `config/MobileRateLimitFilterTest`): limit reached gives 429, other path and GET not limited, no address is stored (assert via `RateLimiter.trackedKeys` only).

## 2. Domain code

- [ ] 2.1 Create package `backend/indooro_server/src/main/java/at/htl/analytics/` with `IsoWeek`, `PathWalkValidator`, `PathAggregationPolicy`, `PathAnalyticsConfig` (`@ConfigProperty` keys `indooro.analytics.path.k-threshold` default 10, `indooro.analytics.path.retention-weeks` default 26, `indooro.analytics.path.rate-limit.max-requests` default 30, `indooro.analytics.path.rate-limit.window-seconds` default 600; floor and range checks with a startup warning); make 1.1 to 1.3 green.
- [ ] 2.2 Create `PathAnalyticsRateLimitFilter` (D6) with a 32 KiB `Content-Length` check (413); make 1.4 green. Add the keys to `backend/indooro_server/src/main/resources/application.properties` and relaxed `%test.` values like the existing `%test.indooro.ratelimit.*` lines.

## 3. Persistence (tests first)

- [ ] 3.1 Create `backend/indooro_server/src/test/java/at/htl/analytics/PathCounterRepositoryTest.java` (`@QuarkusTest`, pattern of an existing repository test): two walks sum, duplicate cell counts once, week rollover creates a new row, delete of the store cascades, purge deletes only old weeks, no column other than the five named ones (query `information_schema.columns`).
- [ ] 3.2 Create `backend/indooro_server/src/main/resources/db/migration/V<next free>__path_analytics.sql` with the two tables of `design.md` D2 (write the number as found in task 0.2, do not guess).
- [ ] 3.3 Implement `PathCounterRepository` (native SQL via `EntityManager`: `addWalk(storeId, weekStart, cells)` in one transaction with a multi-row upsert, `readWeeks(storeId, fromWeek, toWeek)`, `purgeBefore(weekStart)`); make 3.1 green.

## 4. Services and resources (tests first)

- [ ] 4.1 Create `MobilePathAnalyticsResourceTest.java` (`@QuarkusTest`, mocks as in `MobileLayoutEtagTest`): the five ingest scenarios of the spec (202, outside grid 400, short and long 400, extra property 400, unknown store 404), anonymous access works, GET returns 405, no request or response header or body field carries an identifier.
- [ ] 4.2 Create `AdminPathAnalyticsResourceTest.java`: scenarios "Cell below k", "Week below k", "Range cannot be subtracted", "Open week is not served", invalid range 400, 403 for a store manager of another store (pattern `AdminAccessServiceStoreScopeTest`).
- [ ] 4.3 Implement `PathAnalyticsService` (layout grid through `MobileStoreService.getCurrentLayoutWithEtag`, `Clock` injected), `MobilePathAnalyticsResource` (`@PermitAll`, `@Path("/api/mobile/path-analytics/stores/{storeId}/walks")`, `@JsonIgnoreProperties(ignoreUnknown = false)` request record, operation id `postPathWalk`, 202) and `AdminPathAnalyticsResource` (`@RolesAllowed({"admin","region-manager","store-manager"})`, `@Path("/api/stores/{storeId}/path-analytics/heatmap")`, `requireStoreAccess`, `Cache-Control: private, no-store`, operation id `getPathAnalyticsHeatmap`); make 4.1 and 4.2 green.
- [ ] 4.4 Create `PathAnalyticsPurgeJobTest.java` and `PathAnalyticsPurgeJob` (`@Scheduled(cron = "0 45 3 * * ?", concurrentExecution = SKIP)`, calls `purgeBefore`, logs only a row count).
- [ ] 4.5 Run `cd backend/indooro_server && ./mvnw -B test -Dtest='at.htl.analytics.*Test,ResourceAnnotationCoverageTest,MobileRateLimitResourceTest'`.

## 5. Contract

- [ ] 5.1 Add both operations to `openspec/specs/shared-api/openapi.yaml`: walks route with `x-indooro-access: public`, `x-indooro-consumers: [none]`, 202/400/404/413/429; heat map route with `x-indooro-access: role:admin` (copy the exact value style of neighbouring admin routes), 200/400/403; schemas `PathWalkRequest`, `PathHeatmapResponse`, `PathHeatmapWeek`, `PathHeatmapCell`.
- [ ] 5.2 Run at the repo root `npm run contract:types`, then `npm run contract:check` and `npm run contract:test`; commit regenerated files. `npm run contract:mobile:check` must show no change to the Swift `openapi.yaml` (consumer `none`).

## 6. Documentation

- [ ] 6.1 If lane `backend-platform` is missing, add to `docs/engineering/backlog.yaml` under `lanes`: `backend-platform: "backend/indooro_server/src/main/java/at/htl/analytics/**, at/htl/config/** and cross-cutting backend work (auth, roles, errors, observability, retention, audit): one writing change at a time; shares application.properties and Flyway numbering"`.
- [ ] 6.2 Create `docs/pilot-readiness/operations/PATH_ANALYTICS.md` (German, technical only): fields received, what is stored, what is never stored, k and retention defaults, the forged-walks limit (design D4), how to read the figure ("Läufe durch diese Zelle"). No legal wording; mark the paragraph "Rechtliche Bewertung und Hinweistext: Aufgabe des Teams".

## 7. Verification and hand-over

- [ ] 7.1 Run `cd backend/indooro_server && ./mvnw -B verify`.
- [ ] 7.2 Run at the repo root `npm run contract:check` and `npx -y @fission-ai/openspec@1.3.1 validate add-anonymous-path-analytics --strict`.
- [ ] 7.3 Search that no identifier leaked: `grep -rn -i "deviceId\|sessionId\|userAgent\|getRemoteAddr" backend/indooro_server/src/main/java/at/htl/analytics` finds nothing outside the rate limit filter.
- [ ] 7.4 Check that no file outside the Impact section changed: `git diff --stat origin/eng/integration...HEAD`.
- [ ] 7.5 (Mensch: Team) Answer open questions 1 to 7 of `design.md` and write the privacy notice before any client sends data. (Lokal: macOS/Xcode) The app-side collector is a separate `swift` change, to be queued.
