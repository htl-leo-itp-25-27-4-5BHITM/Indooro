## Context

Verified starting points:

- Public mobile routes are permitted by `quarkus.http.auth.permission.public-static.paths=.../api/mobile/*` in `application.properties`; admin routes under `/api/stores/*` are `authenticated` and annotated with `@RolesAllowed({"admin","region-manager","store-manager"})` (pattern `StoreLayoutUnderlayResource`), store scope through `AdminAccessService.requireStoreAccess(storeId)`.
- `MobileStoreService.getCurrentLayoutWithEtag(storeId)` returns the active or default layout JSON and throws 404 for unknown or inactive stores; `layout.gridSize.width/height` are positive, at most 1000, possibly fractional (`LayoutDocumentValidator`). The spatial model (AD-4, EP-02) uses `cols = floor(width)`, `rows = floor(height)`, cell `(i, j)` covers `[i, i+1) x [j, j+1)`, origin top left, y down.
- Persistence is PostgreSQL with Flyway (`V1` to `V20`); entities extend `AuditableEntity` (UUID id, created and updated). Counter tables below are not entities with ids; they use native SQL upserts.
- `RateLimiter(maxKeys, clock)` with `Policy` is reusable; `MobileRateLimitFilter` is in the `backend-shopper` lane, so this change adds its own filter class.
- The app has no position upload today; GDPR and similar legal assessment, privacy notice and consent wording are a team task and are not written here.

## Goals / Non-Goals

Goals: a heat map of how many walks touched each 1 m cell of a store per week, such that neither the stored data nor the published data can single out a device or a person; no per-walk, per-device or per-session record at rest; bounded lifetime.

Non-goals: identifying or counting unique people across days; dwell time, speed, direction, order of cells, entry or exit times; per-product or per-promotion attribution; the app-side collector; the admin page; a legal conclusion that the data is anonymous in the legal sense (open question 1).

## Decisions

### D1 What the client may send (data minimisation)

Body `PathWalkRequest { cells: [[x, y], ...] }`: integer cell indices, each `0 <= x < cols`, `0 <= y < rows` of the current layout grid, `3 <= length <= 2000`. The order carries no meaning and is discarded; duplicates are collapsed. There is deliberately no field for session, device, install, user, time, accuracy, floor or app version, and unknown JSON properties are rejected (400) through `@JsonIgnoreProperties(ignoreUnknown = false)` on the request record (Quarkus does not fail on unknown properties by default, and the global limit `quarkus.http.limits.max-body-size=14M` is far too large for this route) so a later client cannot smuggle one in. Walks with fewer than 3 distinct cells are rejected (400), because a one-cell "walk" is a presence ping.

Alternatives: sending raw positions with timestamps (rejected: a track by itself); sending a hashed session (rejected: pseudonymous, linkable, see `upsell_events.session_hash`); sending per-cell increments one by one (rejected: lets the server link requests by arrival time and address, and costs many requests).

### D2 Server stores counters, never walks

One transaction per accepted walk, within the request:

1. `UPDATE`-or-insert `path_walk_counts(store_id, week_start)` +1.
2. For the distinct cells: one multi-row upsert `INSERT INTO path_cell_counts (...) VALUES ... ON CONFLICT (store_id, week_start, cell_x, cell_y) DO UPDATE SET walk_count = path_cell_counts.walk_count + 1`.

`week_start` is the Monday of the ISO week of the server clock in UTC (`java.time.Clock` injected). The server writes no access log line with cell data, the request body is not logged (no `quarkus.http.access-log` pattern includes the body), and the client address is only used in memory by the rate limiter (D6). The handler answers `202` with no body for every accepted walk, so the response carries no count.

Data shape (Flyway, number assigned at merge time):

```sql
CREATE TABLE path_walk_counts (
    store_id   UUID   NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    week_start DATE   NOT NULL,
    walk_count BIGINT NOT NULL CHECK (walk_count >= 0),
    PRIMARY KEY (store_id, week_start)
);
CREATE TABLE path_cell_counts (
    store_id   UUID     NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    week_start DATE     NOT NULL,
    cell_x     SMALLINT NOT NULL CHECK (cell_x BETWEEN 0 AND 999),
    cell_y     SMALLINT NOT NULL CHECK (cell_y BETWEEN 0 AND 999),
    walk_count BIGINT   NOT NULL CHECK (walk_count >= 1),
    PRIMARY KEY (store_id, week_start, cell_x, cell_y)
);
CREATE INDEX path_cell_counts_week_idx ON path_cell_counts (week_start);
```

The store table is `stores` (`StoreEntity`). No `created_at` per row: row timestamps would add a second time dimension.

### D3 k-anonymity at read time, per week, closed weeks only

`k = indooro.analytics.path.k-threshold` (default 10), values below 5 are raised to 5 at startup with a warning. The read route:

- accepts `from` and `to` as ISO dates, snapped to week starts; at most 26 weeks per request; `to` is clamped to the last closed week (`week_start + 7 days <= today UTC`). The current open week is never served, so a visitor cannot watch a counter move after their own visit.
- for each week returns `walks` (the store total) only if `walks >= k`, and cells only with `walk_count >= k`; weeks below k are listed as `suppressed: true` without numbers. Cells with count below k are omitted, not zero.
- sums over the range only the weekly values that passed k. The result carries both the per-week arrays and the summed cells (`rangeCells`), so a caller can never obtain a number below k by subtracting.
- never returns a count that is not an integer sum of published values, no noise, no rounding.

A cell count is the number of walks that touched it, not the number of different people: one device can send several walks. Therefore the figure is "walks through this cell", and the admin text must say so (open question 2).

Alternatives: threshold at write (cannot, counters start at 1); differential privacy noise (rejected for now: needs an epsilon decision, hides small stores completely, harder to test; listed as open question 3); daily buckets (rejected: fewer walks per bucket, more suppression, finer time resolution); hourly buckets (rejected: re-identification by time).

### D4 Known limit: forged or repeated walks

Without any identifier the server cannot detect that one device sent ten walks, so an attacker could push a cell to k and, together with a real single visitor, learn that the visitor passed that cell in that week. Mitigations in this change: rate limit per client address (D6), weekly buckets, closed weeks only, cell counts only, walks need at least 3 cells. The remaining risk is stated in the PATH_ANALYTICS document and as open question 4. No device attestation is added, because that would require an identifier.

### D5 Retention

`PathAnalyticsPurgeJob` (`@Scheduled`, daily, `SKIP` concurrent execution) deletes rows with `week_start < today - indooro.analytics.path.retention-weeks` weeks (default 26, allowed 4 to 104). Deleting a store cascades. The job is independent of `DataRetentionJob` so this change does not edit that file; EP-47 may move it.

### D6 Abuse control

New `PathAnalyticsRateLimitFilter` (`@ServerRequestFilter`, only for `POST /api/mobile/path-analytics/**`) with its own `RateLimiter` instance, policy `path-walk` default 30 requests per 600 s per client key (same `X-Forwarded-For` first hop or remote address logic as `MobileRateLimitFilter.clientKey`, copied, not shared, to stay out of the `backend-shopper` lane), 429 with the German message of the existing filter. Request body size is limited by `quarkus.http.limits.max-body-size` for this path through a check on `Content-Length` (reject above 32 KiB, 413). Keys live in memory only.

### D7 Cells and layout changes

Validation uses the active (or default) layout grid at request time. After a layout edit, old counters keep their meters but may no longer match shelves; the admin response carries no layout reference. Open question 5: should counters be keyed by layout id (heat map follows layout versions) or reset on activation.

### D8 Layering and testability

`PathWalkValidator` (pure: bounds, count, dedupe), `IsoWeek` (pure: week start from an `Instant`), `PathAggregationPolicy` (pure: k, suppression, per-week summing), `PathCounterRepository` (native SQL), `PathAnalyticsService`, `MobilePathAnalyticsResource`, `AdminPathAnalyticsResource`, `PathAnalyticsRateLimitFilter`, `PathAnalyticsPurgeJob`, `PathAnalyticsConfig`. Privacy rules live in the pure classes so unit tests prove them without a database.

## Error cases

- Unknown or inactive store: 404 (from `MobileStoreService`). Store not `released` is accepted (pilot stores are tested before release); open question 6.
- Cell outside the grid, fewer than 3 or more than 2000 cells, wrong types, extra JSON property: 400 with the existing validation error shape.
- Rate limit: 429. Body above 32 KiB: 413.
- Database failure: 500; the walk is lost, nothing is retried or buffered by the server.
- Admin: range wrong (`from > to`, more than 26 weeks): 400; no access to store: 403 (`requireStoreAccess`).

## Risks

- Low-traffic stores show almost nothing for a long time. By design; the response says `suppressed` per week, not the true number.
- A small store with few visitors per week is still at risk even above k when the set of visitors is known to an attacker (all k walks from the same group). Residual risk, open question 1.
- Postgres upsert contention on a busy cell row. Counters are tiny; if it matters a later change can batch in memory. Not measured; do not claim a number.

## Migration

Additive tables only. No change to existing tables or APIs. Rollback: drop both tables and remove the package; no other code depends on them.

## Open questions for the team

1. Is a weekly per-cell walk count with k = 10 acceptable as anonymous data (legal assessment, data protection officer)? Wording of any notice is a team task.
2. Admin text for the figure ("walks through this cell", not people).
3. Add noise (differential privacy) or keep exact counts above k?
4. Accept the forged-walks limit (D4) or require an additional control.
5. Key counters by layout version, or reset on layout activation.
6. Accept walks for stores that are not `released`.
7. Retention default (26 weeks) and k default (10); coordinate with EP-47.
