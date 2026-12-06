# Performance benchmarks of the backend (work counts, not times)

These tests answer one question in CI: **did this commit make the code do more work for the same input?**
They do not answer "how fast is production". Every number is an integer count on **synthetic** input
(`origin: synthetic`, `measure: work-count`). The budgets in `budgets.json` are gates against change, not
targets, not capacity claims and not latency or throughput statements for any store or server. No production
numbers exist; none are claimed here.

## What is measured

| Scenario | Test class | Needs | Metrics |
| --- | --- | --- | --- |
| `routing.derive.{100x100,300x300,1000x1000}` | `SpatialModelWorkBenchmarkTest` | nothing | `footprintCells`, `polygonTests`, `floodPops`, `neighbourChecks`, `ringCells`, `cells`, `components`, `elements` |
| `routing.access.{100x100,300x300}` | same | nothing | `ringCells`, `shelves`, `reachableShelves`, `ringCellsPer100Shelves` |
| `search.queryShape.{1,4,12}words` | `SearchQueryShapeBenchmarkTest` | nothing (mocked client) | `clauses`, `maxDepth`, `fuzzyExpansions`, `jsonBytes`, `size` |
| `search.analyze.demo` | `SearchIndexWorkBenchmarkTest` | OpenSearch 2.9.0 | tokens per subfield for the 153 demo names |
| `search.work.{153,2000,10000}` | same | OpenSearch 2.9.0 | `hitsTotal`, `matches.qNN` of 12 fixed queries |

**Lucene work is not measured.** The plan was to sum the profile counters (`next_doc_count`, `advance_count`,
`score_count`, `match_count`). The determinism check failed: on identical input the counter `advance_count`
differed between freshly created indices (spike of 2026-12-06, OpenSearch 2.9.0, 2 000 synthetic products; the
other three counters were identical). A tolerance would make the gate depend on noise, so `luceneWork` is not a
gate. The search work scenarios budget the result counts instead: they guard against lost results and growth of
result sets, not against scoring cost.

Wall-clock time is never asserted. `NoWallClockInGatesTest` fails when a benchmark source (other than
`Informational.java`) contains `nanoTime`, `currentTimeMillis`, `Instant.now`, `LocalDateTime.now`,
`assertTimeout`, `@Timeout` or `.took()`. The elapsed time of a scenario is written to the report under
`informational` and no gate reads it.

## Run

```
cd backend/indooro_server
# pure part, no OpenSearch (routing, query shape, budget rules):
./mvnw -B test -Dquarkus.http.test-port=0 -Dtest='PerfBudgetsTest,PerfReportTest,NoWallClockInGatesTest,SpatialModelWorkBenchmarkTest,SearchQueryShapeBenchmarkTest'
# with OpenSearch 2.9.0 on a free port (see the OpenSearch port rule of TestPorts):
STORE_ISOLATION_OPENSEARCH_PORT=19200 ./mvnw -B test -Dquarkus.http.test-port=0 -Dtest='*Benchmark*Test,PerfBudgetsTest,NoWallClockInGatesTest'
```

Without a reachable OpenSearch the real-OpenSearch scenarios are skipped locally and **fail when `CI=true`**.
They only use the index `products_perf_test`, never `products`. The report is `target/perf-report.json`.

## Read a failure

The message names the scenario, the metric, the measured value, the recorded value and the `max`. The
relative rules (`relative` in the budget file) bound the ratio of a larger to a smaller input, so growth that is
faster than the input fails even when every absolute value is below its `max`. A metric without a budget entry
fails ("no budget for ...") and so does a budget entry that is no longer measured ("stale budget"): file and code
cannot drift apart. A measured value below `recorded` passes and is marked `improved` in the report.

## Update the budgets

Only in a normal commit that raises `revision` and states the reason in `changeReason` (for example "EP-42 adds
name.compound: tokens per name rise"). `-Dperf.proposeBudgets=true` makes a benchmark class write
`target/perf-budgets.proposed.json` with the measured values and the headroom applied; copy the numbers over by
hand. A test never rewrites the committed file. `max` may exceed `recorded` by at most twice `headroomPercent`
(checked by `PerfBudgetsTest`); structure counts (clauses, depth, fuzzy expansions) are recorded with `max` equal
to `recorded`, so a new clause is always visible.

## Add a scenario

Return a `Map<String, Long>` of integer metrics, call `PerfBudgets.committed().check(id, metrics)` and add the
numbers (from the proposal file) and, if the scenario scales with input, a relative rule to `budgets.json`.
Inputs come from `SyntheticLayouts` and `SyntheticCatalogue` (seeded `java.util.Random`, axis-aligned elements,
generated in memory, never stored as data files). The EP-38 route-order scenarios
(`routing.routeOrder.60stops`, `...60stops8checkouts`, 200 x 200 cells, work counts `moveEvaluations` and `cellVisits`)
are in `ShoppingRouteOrderWorkBenchmarkTest`.

## What the numbers do not mean

The first budgets (revision 1) were measured on 2026-12-06 on a shared 4-core cloud build machine with
`./mvnw -B test -Dperf.proposeBudgets=true -Dtest='*Benchmark*Test'` (OpenSearch 2.9.0 in Docker for the search
scenarios) and repeated until identical; revision 2 (route order) was measured the same way on the same day; the work counts do not depend on the machine, the choice of 10 percent headroom and of the
sizes 100, 300 and 1000 cells per side is a guess without production data. Work counts do not show memory,
cache or allocation effects: a regression that keeps the counts equal is invisible here.
