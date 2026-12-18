## Context

Verified in this branch (base `origin/eng/integration`):

- `SpatialModel.derive(JsonNode layout)` (`at.htl.admin.readiness`, package-private, pure): footprint marking through `forEachFootprintCell` (axis-aligned elements: exact integer arithmetic; rotated elements use the rotated-rectangle test), polygon test `inPolygon` per cell when `boundary` exists, component labelling by BFS (`queue` array, four `STEPS`), entrance snapping `nearestWalkable`. `access(element, preferredComponents)` builds the ring of walkable 4-neighbours with `TreeSet`s. Callers: `LayoutReachabilityAnalyzer`, `StoreReadinessEvaluator`; vector tests `SpatialModelVectorTest`, `LayoutReachabilityVectorTest`.
- `OpenSearchService.searchProducts(query, size, storeId, storeCode)`: one `SearchRequest`, `bool` with 8 `should` clauses when the mapping has `name.prefix` and `name.parts` (6 otherwise), `minimumShouldMatch 1`, store scope filter. `OpenSearchSearchQueryTest` already captures the request with a mocked `OpenSearchClient` and asserts 8 and 6 clauses. `ProductIndexDefinition.createIndexRequest(name)` builds the real index (1 shard, 0 replicas, `de_ngram` 3 to 12, `edge_ngram` 2 to 15, `max_ngram_diff` 13).
- CI: job `backend-test` runs `mvn -B verify` with an OpenSearch 2.9.0 service on 9200 and `STORE_ISOLATION_OPENSEARCH_PORT=9200`; `timeout-minutes` of the job guards hangs. `StoreIsolationOpenSearchIntegrationTest` fails instead of skipping when `CI=true` and the service is missing.
- Existing wall-clock gates: `LayoutReachabilityAnalyzerTest` (`millis < 2000` for 1000 x 1000 with 5000 elements, `< 500` for the oversized grid) and, planned, EP-38's 2 s bound. Swift has `TourPlanningPerformanceTests` with recorded time budgets (iOS, not touched).
- No production measurement of any of these paths exists (FACTS.md). Nothing in this change claims one.

## Goals / Non-Goals

Goals: a CI gate that fails when code does measurably more work for the same input, that gives the same answer on every machine and run, that scales (relative budgets), and that is cheap (well under a minute locally for the pure part). Honest labelling: every number is a count on synthetic input.

Non-goals: latency or capacity statements, load tests, JMH, dashboards, SQL statement counting, relevance, runtime metrics, changing the behaviour of any production class.

## Decisions

### 1. Gate on work counts, never on time

A gate value must be a function of code and input only. Three kinds qualify:

1. Counters incremented by the code under test (routing): integers, same on every JVM and machine because the loops are the same.
2. Structure of a produced artefact (search request: clause count, depth, bytes of the JSON serialised by the opensearch-java mapper).
3. Counts reported by a deterministic engine for a fixed corpus (OpenSearch `_analyze` token counts; Lucene profile counters `next_doc_count`, `advance_count`, `score_count`, `match_count`), expected to be reproducible with one shard, zero replicas, a fixed document set, `refresh` and `forcemerge max_num_segments=1` before measuring. Honesty note: only the first two kinds are known to be deterministic from reading the code. That the Lucene profile counters of the third kind are identical across runs, containers and segment layouts is an assumption that nobody has tested; the profile API of OpenSearch 2.9.0 is documented for timing, and the `*_count` breakdown entries may be absent, may vary with merge or caching behaviour (query cache, request cache) or may differ between runs. Task 0.3 is a blocking spike that decides; until it passes, `luceneWork` is not an accepted gate and the plan is not claimed to deliver it.

Wall-clock time (`System.nanoTime`, `Instant.now`, `took`, JUnit `assertTimeout`, `@Timeout`) is not a gate. Why it fails: runner load, JIT warm-up, GC and noisy neighbours change it by factors; a budget loose enough not to flake (the existing 2000 ms) hides a 10x regression on a dev machine. Alternatives: (a) repeat and take the minimum or median with a generous factor: still machine dependent and slow; (b) calibrate against a reference loop on the same runner (relative time): reduces but does not remove noise, adds a second thing to maintain; (c) JMH on a dedicated runner: needs infrastructure the program does not have. Recorded for the team in open question 3 if they later want trend charts.

Wall-clock is allowed in one place: `Informational`, which wraps a scenario run, stores `wallMillis` under `informational` in `target/perf-report.json` and has no assert method. A source-scan test (`NoWallClockInGatesTest`) reads every `.java` file under `src/test/java/at/htl/perf/` and the three benchmark test classes and fails on the tokens `nanoTime`, `currentTimeMillis`, `Instant.now`, `LocalDateTime.now`, `assertTimeout`, `@Timeout`, `.took()`, except inside `Informational.java`. The scan is the technical answer to "no wall-clock flakiness in CI gates": a later change cannot add a time assert to these classes without the scan failing.

### 2. Budget file

`backend/indooro_server/src/test/resources/perf/budgets.json`:

```
{ "format": "indooro-perf-budgets/1", "revision": 1, "changeReason": "initial budgets",
  "provenance": "synthetic", "headroomPercent": 10,
  "scenarios": {
    "routing.derive.300x300": { "floodVisits": { "recorded": 61234, "max": 67358 }, ... },
    "search.queryShape.12words": { "clauses": { "recorded": 8, "max": 9 }, ... } },
  "relative": [
    { "id": "routing.derive.floodVisits.linear", "metric": "floodVisits",
      "numerator": "routing.derive.1000x1000", "denominator": "routing.derive.100x100",
      "expectedRatio": 100.0, "maxRatio": 110.0 } ] }
```

Rules (checked by `PerfBudgetsTest`, pure, no OpenSearch): `revision >= 1`, non-blank `changeReason`; every metric has `recorded <= max <= ceil(recorded * (1 + 2 * headroomPercent / 100))` so slack cannot be inflated silently; every relative rule names two scenarios that exist and a metric both have; `maxRatio >= expectedRatio`. The numbers above are placeholders of the format; the real values are written by task 2.5 after the first run and are provisional.

Evaluation: a scenario returns `Map<String, Long>`; `PerfBudgets.check(scenarioId, metrics)` fails with one message that lists every violated metric, the measured value, the recorded value and the max, and tells the reader to read `README.md`. A measured metric without a budget entry fails ("add a budget"), a budget entry without a measured metric fails ("stale budget"): the file and the code cannot drift apart. A measured value below `recorded` passes and is listed as "improved" in the report (a later change may lower the numbers in the file, explicitly).

Relative budgets use the measured values of two scenarios of the same run. They catch what absolute limits miss: an algorithm that stays under the absolute limit at the sizes tested but grows super-linearly (a per-cell scan inside the flood fill).

Update rule: lower or raise a number only in a commit that raises `revision` and states `changeReason` (for example "EP-42 adds name.compound: tokens per name rise"). `-Dperf.proposeBudgets=true` makes each benchmark test write `target/perf-budgets.proposed.json` with the measured values and headroom applied and still run the normal check; the committed file is never rewritten by a test. Reviewers see the diff of the JSON. Same philosophy as the EP-09 baseline, without its CLI.

### 3. Routing scenarios (existing code only)

`WorkCounter` (package-private final class in `at.htl.admin.readiness`, plain `long` fields): `footprintCells` (calls of the consumer while marking blocked cells), `polygonTests`, `floodPops`, `neighbourChecks` (4 per pop), `ringCells` (in `access`, cells examined before dedupe). `SpatialModel.derive(layout)` becomes `derive(layout, null)`; the new overload accumulates into local `long` variables and writes them into the counter once at the end, so the hot loops get no branch, no field write and no behaviour change. `access` gets the same optional counter parameter via an overload.

Synthetic layouts (`SyntheticLayouts.supermarket(cols, rows, seed)`): rectangular `boundary` polygon (4 vertices, read by `SpatialModel.boundary(layout)`), perimeter walls, an entrance at the bottom edge, shelf rows of `8 x 2` blocks with 2 m aisles and a cross aisle every 10 rows, a seeded 5 % of shelves replaced by `wall` blocks, all elements axis-aligned (`rotation` 0 only: exact integer footprint, so no `Math.sin` platform differences can change a count). `java.util.Random(seed)` is specified by the JDK and identical on every JVM. Output is a Jackson `ObjectNode` like the layouts the analyzer tests build.

Scenarios: `routing.derive.100x100`, `.300x300`, `.1000x1000` (seed 20261205; derive only), `routing.access.300x300` (derive plus `access` for every `shelf` element, `ringCells`). Metrics per scenario: the five counters plus `cells`, `components`, `elements`. Absolute `max` from the first recorded run plus 10 %. Relative rules: `floodPops` and `footprintCells` from 100 x 100 to 1000 x 1000 (100 times the cells) must stay within 1.10 x 100 (linear); `ringCells` per shelf must not grow with grid size (ratio 300 x 300 over 100 x 100 per shelf within the density-adjusted expectation, set from the first run).

What this does not measure: the reachability aisle sub-raster (`narrowAisles`, 16 sub-cells per cell) and `LayoutReachabilityAnalyzer` as a whole. They are listed as a follow-up idea; adding a counter there is a second one-line-class edit in the layout lane and is not needed to establish the harness.

The EP-38 planner (not merged): it already defines `maxMoveEvaluations` and counts evaluated pairs. When EP-38 is merged, its `PlanResult` can expose `moveEvaluations` and `cellVisits`; scenario `routing.routeOrder.60stops` and the 8-checkout worst case then become two more entries (task 6.1). EP-38's own 2 s timing assertion should move into this harness then (open question 2). Nothing in this change depends on EP-38 code.

### 4. Search scenarios

Shared support: `SyntheticCatalogue.generate(count, seed)` builds products from small word lists in the class (invented product-type nouns, adjectives, weights; German-looking, some compounds, no brand names, no real catalogue rows), ids from 100 000, `layoutCode` `NNN/f/r/s` with `NNN` from the real category codes range, deterministic order. Labelled synthetic in the report; not committed as a data file (generated in memory).

Scenario `search.queryShape.{1,4,12}words` (no OpenSearch): construct `OpenSearchService` with a mocked client exactly like `OpenSearchSearchQueryTest.newService()` (copy the ten lines; do not edit that test, EP-42 changes it), call `searchProducts` with a fixed query of 1, 4 and 12 words, capture the `SearchRequest`, serialise `request.query()` with the `JacksonJsonpMapper`, walk the JSON: `clauses` (top-level `should` count), `maxDepth`, `fuzzyExpansions` (sum of `max_expansions`), `jsonBytes`, `size`. Relative rule: `clauses` and `maxDepth` identical for 1 and 12 words (ratio 1.0, maxRatio 1.0): the query structure must not grow with the number of words. `jsonBytes` for 12 words over 1 word is bounded by the number of clauses that repeat the query text (expected ratio computed from the first run, 10 % headroom).

Scenario `search.analyze.demo` (real OpenSearch): index `products_perf_test` (never `products`, assert as `SearchQualityTest` does) created with `ProductIndexDefinition.createIndexRequest`, then for every name of the demo catalogue (`../../demoproducts.ndjson`, 153 products; read-only, same file the quality test reads) call `_analyze` with the field-specific analyzer of `name` (index analyzer), `name.parts`, `name.prefix`. Metrics: `tokens.name`, `tokens.parts`, `tokens.prefix`, `maxTokensPerName.parts`. These numbers drive index size and the cost of the n-gram clause; an EP-42 compound subfield will show up here as a new field and must be added to the budget file deliberately (a measured field without a budget fails, decision 2).

Scenario `search.work.{153,2000,10000}` (real OpenSearch): synthetic catalogue of that size indexed into `products_perf_test` (bulk of 500), `refresh`, `forcemerge max_num_segments=1`, then for a fixed list of 12 queries (single word, plural, typo, prefix, word part of a compound, two words, three words, no-hit word, category word, brand-like uppercase token, numeric weight, 12-word sentence) run `_search` with `profile: true`, `size: 10`, no store scope (legacy documents without store code, the scope the demo catalogue has) and read every query node of the profile: sum of `next_doc_count`, `advance_count`, `score_count`, `match_count` into `luceneWork`, plus `hitsTotal` summed. The profile counters are counts of Lucene calls, not times (the `*_count` entries of the breakdown; the `time_in_nanos` fields are ignored and covered by the source scan because `took`/`time_in_nanos` never appear in code). Relative rule: `luceneWork(10000) / luceneWork(2000)` within 5 x 1.15 (linear in documents). `hitsTotal` per scenario is part of the budget as an equality-with-tolerance guard (`recorded` and `max` both set, and a separate `min` of 1 for hit queries) so a "faster" query that returns nothing cannot pass: measured `hitsTotal` below the recorded value minus 10 % fails.

Risk and fallback (spike in task 0.3): determinism of the profile counters is untested. The spike runs the 12 queries three times on three freshly created indices (and once after a container restart) with `request_cache=false` and compares every counter. Pass: identical in all runs, then `luceneWork` is a gate. Fail (counters missing in 2.9.0, or any difference): `luceneWork` is dropped as a gate; scenario `search.work` keeps `hitsTotal` and the exact `_count` of matching documents per query (deterministic for a fixed corpus, weaker: it guards result loss and index size, not scoring cost), the relative rule is applied to `_count` growth only, the spec requirement and the README are changed to say that Lucene work counts are not measured, and the number is not reported as work. A middle outcome (counters stable but only within a few percent) is not accepted as a gate: a tolerance would make the gate depend on noise, which this change exists to avoid; it is recorded as the fail case. The other scenarios (routing, query shape, `_analyze` tokens) are unaffected.

**Spike result (task 0.3, 2026-12-06, cloud build machine, OpenSearch 2.9.0 in Docker, 2 000 synthetic products, measured):** the four profile counters exist, but `advance_count` of one multi-term query differed between six freshly created indices (1421, 1425, 1429); `next_doc_count`, `score_count` and `match_count` were identical. Per this decision the fallback applies: `luceneWork` is not a gate. Open for the team: a gate on the three stable counters only would be possible but was not chosen, because the spec accepts no partial result.

Why not Lucene's own `explain`: output size and no aggregated count. Why not time per query in OpenSearch (`took`): wall-clock. Why not a Testcontainers OpenSearch: no new dependency; CI and local developers already provide a service on a port.

### 5. OpenSearch availability

`PerfOpenSearch` (test helper in `at.htl.perf`) builds an `OpenSearchClient` with `RestClient` on `localhost` and the port from `STORE_ISOLATION_OPENSEARCH_PORT` (default 9200), probes it with a socket connect (same method as `SearchQualityTest.isReachable`), and either returns the client, skips with a message (`Assumptions`, local) or fails the test when `CI=true`. The benchmark classes are plain JUnit (no `@QuarkusTest`, faster start, no application config). `@AfterAll` deletes `products_perf_test`.

### 6. Report

`target/perf-report.json`: `{ "format": "indooro-perf-report/1", "origin": "synthetic", "measure": "work-count", "claims": "none (no production numbers)", "budgetRevision": n, "scenarios": { id: { metrics, status: pass|improved|fail } }, "relative": [...], "informational": { id: { "wallMillis": n, "note": "not a gate" } } }`. Written by `PerfReport.append(...)` from each benchmark class (merged by scenario id, because JUnit classes run in one JVM but in unspecified order). The CI log prints a short table. Nothing parses the report in CI.

## Data shapes

Java: `PerfBudgets.Budget(long recorded, long max)`, `Relative(String id, String metric, String numerator, String denominator, double expectedRatio, double maxRatio)`, `Result(String scenario, Map<String, Long> metrics)`. Budget JSON as in decision 2; report JSON as in decision 6. `WorkCounter`: `long footprintCells, polygonTests, floodPops, neighbourChecks, ringCells`.

## Error cases

- Budget file missing or malformed: every benchmark test fails with the path and the parse error (never silently passes).
- OpenSearch unreachable: local skip, `CI=true` fail (decision 5). The pure scenarios always run.
- Index left over from an earlier aborted run: `@BeforeAll` deletes `products_perf_test` quietly before creating it.
- Port serves a different OpenSearch version: the report records the cluster version from `GET /`; budgets are recorded for 2.9.0 (the CI image); a different major version is a warning in the report, not a failure (open question 4).
- 10 000-document indexing exceeds the CI heap: the service has `-Xmx512m`; documents are tiny (three fields), bulk size 500; if the spike (task 0.3) shows pressure, the largest size drops to 5 000 and the relative rule is rewritten for 1 000 to 5 000.

## Risks / Trade-offs

- Counters add a small overload to a shared main class (`SpatialModel`). Mitigation: additive, locals summed once, vector tests must stay green; a second counter site is not added in this change.
- Work counts do not capture memory, cache effects or allocation (the `TreeSet` use in `access` is allocation heavy but the count is the same). A regression in constant factors that keeps the counts equal is invisible. Accepted: the claim is "same work", not "same speed".
- Budgets taken from a first run on synthetic layouts can be too tight or too loose for real stores; they are provisional gates against change, not targets (README says so).
- Profile counters are an OpenSearch implementation detail and can change with a version upgrade: handled by the revision rule and the version note in the report.
- Headroom of 10 % lets a series of small regressions pass one by one. Mitigation: relative rules and the rule that a new budget file revision lists the reason; a periodic ratchet (lower the numbers) is a manual commit.

- Possible ordering effect with EP-28 `extend-ci-test-coverage` (not merged): its test inventory may require every new `*Test.java` to be covered by a suite prefix. Backend tests are expected to fall under an existing `backend/indooro_server/src/test/java` prefix; task 5.3 checks this when EP-28 is merged and does not edit the inventory (lane `ci`).
- Layer boundary to `optimize-backend-data-access`: that change counts SQL statements and OpenSearch requests per endpoint (helper in its task 1.1, budgets in its open task 8.1); this change counts CPU-side work of routing and search structure and never counts requests or statements, never touches its helper, and adds no database access.

## Migration

None. Additive tests and one overload; no data, no Flyway, no configuration, no flag.

## Open questions for the team

1. Replace the wall-clock asserts in `LayoutReachabilityAnalyzerTest` (`millis < 2000`, `< 500`) with counter-based budgets? That test lives in the layout lane (readiness package); proposal: yes, in a separate small change after the layout lane is free, keeping only a functional assertion (`computed` true or false).
2. When EP-38 merges, move its 2 s timing assertion into this harness as `moveEvaluations` and `cellVisits` budgets? Proposal: yes (task 6.1), whoever merges second adapts.
3. Does the team want wall-clock trend data (informational field, nightly job on a fixed runner)? It would be a `ci` lane change and is not part of this change.
4. Headroom 10 % and the sizes 100, 300, 1000 cells per side: provisional, set without production data; confirm or change. Should the search scenarios be pinned to the OpenSearch image version of CI (2.9.0) and fail on any other?
5. Should `LayoutReachabilityAnalyzer` (aisle sub-raster, the largest cost per layout save) get its own counter in a follow-up? It needs a second edit in a layout-lane file.
