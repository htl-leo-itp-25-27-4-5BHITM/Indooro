# backend-performance-benchmarks Specification

## Purpose
Defines the backend performance benchmarks that gate deterministic work counts (routing substrate, search request structure, index token and Lucene work, route order) against committed budgets and never against wall-clock time. Implemented in `backend/indooro_server/src/test/java/at/htl/perf` and `src/test/resources/perf`.
## Requirements
### Requirement: Performance gates use deterministic work counts and never wall-clock time
Every assertion of a backend performance benchmark SHALL compare an integer work metric (counter value, structure size of a produced artefact, or a count reported by a deterministic engine for a fixed corpus) with a committed budget. Benchmark test code SHALL NOT assert on elapsed time and SHALL NOT use a clock or a timeout outside the class `Informational`. A source-scan test SHALL fail when a benchmark source file other than `Informational.java` contains one of the tokens `nanoTime`, `currentTimeMillis`, `Instant.now`, `LocalDateTime.now`, `assertTimeout`, `@Timeout` or `.took()`. Elapsed time MAY be written to the report under `informational` and SHALL NOT be read by any gate.

#### Scenario: Slow runner does not fail the gate
- **GIVEN** the same commit run on a runner that is ten times slower
- **WHEN** the benchmark tests run
- **THEN** every work metric has the same value as on the fast runner and the gates pass

#### Scenario: Time assertion is rejected
- **GIVEN** a benchmark test class that calls `System.nanoTime()` outside `Informational.java`
- **WHEN** the source-scan test runs
- **THEN** it fails and names the file and the token

#### Scenario: Informational timing
- **WHEN** a scenario runs
- **THEN** the report contains `informational.<scenario>.wallMillis` with the note "not a gate" and no gate reads it

### Requirement: Budgets are a committed file with revision, reason and bounded headroom
The budgets SHALL be stored in `backend/indooro_server/src/test/resources/perf/budgets.json` with `format` `indooro-perf-budgets/1`, an integer `revision` of at least 1, a non-blank `changeReason`, `provenance` `synthetic`, per scenario and metric a `recorded` and a `max`, and a list of relative rules. A pure test SHALL fail when a `max` is below `recorded` or above `ceil(recorded * (1 + 2 * headroomPercent / 100))`, when a relative rule names an unknown scenario or metric, or when `changeReason` is blank. A benchmark SHALL fail when it measures a metric that has no budget entry and when a budget entry has no measured metric. A measured value above `max` SHALL fail with the scenario, metric, measured value, recorded value and max in one message. A test SHALL NOT rewrite the committed budget file; with the system property `perf.proposeBudgets=true` it SHALL write a proposal to `target/perf-budgets.proposed.json` instead.

#### Scenario: Measured value within the budget
- **GIVEN** a metric with `recorded` 1000 and `max` 1100
- **WHEN** the benchmark measures 1080
- **THEN** the gate passes

#### Scenario: Regression above the budget
- **GIVEN** the same metric
- **WHEN** the benchmark measures 1101
- **THEN** the test fails and the message contains the scenario id, the metric name, 1101, 1000 and 1100

#### Scenario: Unbudgeted metric
- **GIVEN** a scenario that returns a metric `tokens.compound` with no entry in the budget file
- **WHEN** the benchmark runs
- **THEN** the test fails with the text "no budget for tokens.compound"

#### Scenario: Inflated headroom
- **GIVEN** a budget entry with `recorded` 1000 and `max` 5000 at `headroomPercent` 10
- **WHEN** the budget-file test runs
- **THEN** it fails because `max` exceeds 1200

#### Scenario: Proposal does not touch the committed file
- **WHEN** a benchmark runs with `-Dperf.proposeBudgets=true`
- **THEN** `target/perf-budgets.proposed.json` exists and `src/test/resources/perf/budgets.json` is unchanged

### Requirement: Relative budgets bound the growth of work with input size
The budget file SHALL contain relative rules of the form numerator scenario, denominator scenario, metric, `expectedRatio` and `maxRatio`. The benchmark SHALL compute the ratio of the two measured values of the same run and SHALL fail when it exceeds `maxRatio`. A rule SHALL have `maxRatio` not below `expectedRatio`. A denominator of 0 SHALL fail the rule with a message instead of dividing.

#### Scenario: Linear growth passes
- **GIVEN** a rule for `floodPops` from the 100 x 100 to the 1000 x 1000 scenario with `expectedRatio` 100 and `maxRatio` 110
- **WHEN** the measured values are 8 000 and 800 000
- **THEN** the rule passes with ratio 100

#### Scenario: Super-linear growth fails
- **GIVEN** the same rule
- **WHEN** the measured values are 8 000 and 1 600 000 (ratio 200)
- **THEN** the rule fails and the message names both scenarios and the ratio

### Requirement: Routing substrate work is counted by an optional counter without behaviour change
`SpatialModel` SHALL offer `derive(layout, counter)` which fills a package-private `WorkCounter` with `footprintCells`, `polygonTests`, `floodPops`, `neighbourChecks` and `ringCells`; `derive(layout)` SHALL behave as before and SHALL NOT require a counter. The model derived with and without a counter SHALL be identical (blocked mask, walkable mask, components, entrance cells). Benchmark scenarios SHALL run on seeded synthetic layouts of 100 x 100, 300 x 300 and 1000 x 1000 cells and SHALL budget every counter plus `cells`, `components` and `elements`, and SHALL have a relative rule that `floodPops` and `footprintCells` grow at most linearly with the number of cells.

#### Scenario: Counter does not change the model
- **GIVEN** every vector layout of `spatial/vectors/*.json`
- **WHEN** the model is derived with and without a counter
- **THEN** the blocked mask, walkable mask, component numbers and entrance cells are equal

#### Scenario: Flood fill visits each walkable cell once
- **GIVEN** a synthetic layout with W walkable cells
- **WHEN** it is derived with a counter
- **THEN** `floodPops` equals W and `neighbourChecks` equals 4 times W

#### Scenario: Same seed, same counts
- **GIVEN** the generator seed 20261205 and size 300 x 300
- **WHEN** the layout is generated and derived twice in separate JVM runs
- **THEN** all counter values are identical

#### Scenario: Accidental quadratic step
- **GIVEN** a change that adds a scan over all cells for every component
- **WHEN** the routing benchmark runs
- **THEN** the linear-growth rule or an absolute budget fails

### Requirement: Search request structure is budgeted independent of the query length
The benchmark SHALL capture the `SearchRequest` that `OpenSearchService.searchProducts` builds for queries of 1, 4 and 12 words with a mocked client, SHALL serialise its query, and SHALL budget `clauses`, `maxDepth`, `fuzzyExpansions` and `jsonBytes`. The values of `clauses` and `maxDepth` SHALL be equal for all three query lengths. This scenario SHALL NOT need OpenSearch.

#### Scenario: Clause count does not depend on the number of words
- **WHEN** the 1-word and the 12-word query are built
- **THEN** `clauses` and `maxDepth` are equal and within budget

#### Scenario: New clause is visible
- **GIVEN** a change that adds one `should` clause
- **WHEN** the benchmark runs
- **THEN** it fails on `clauses` until the budget file is revised with a reason

### Requirement: Index token amplification and search work are budgeted on a real OpenSearch
Against a real OpenSearch the benchmark SHALL use only the index `products_perf_test` (never `products`), created from `ProductIndexDefinition`, with one shard and no replica. It SHALL budget the token counts that the index analyzers of `name`, `name.parts` and `name.prefix` produce for the 153 product names of the demo catalogue, and for synthetic catalogues of 153, 2 000 and 10 000 products SHALL, only if the determinism check of the profile counters passed (three fresh indices and a restarted container give identical values), budget `luceneWork` (the sum of the profile counters `next_doc_count`, `advance_count`, `score_count` and `match_count` over a fixed list of 12 queries, after `refresh` and `forcemerge` to one segment) and `hitsTotal`. A relative rule SHALL bound `luceneWork` of 10 000 over 2 000 products (or, in the fallback below, `hitsTotal` of 10 000 over 2 000 products). When the determinism check fails, `luceneWork` SHALL NOT be a gate, the scenario SHALL budget `hitsTotal` and the matching-document count per query only, and the README and report SHALL state that Lucene work is not measured. A scenario whose `hitsTotal` falls more than 10 percent below the recorded value SHALL fail, so reduced work by lost results cannot pass. When OpenSearch is unreachable the scenarios SHALL be skipped with a message locally and SHALL fail when the environment variable `CI` is `true`.

#### Scenario: Extra n-gram subfield
- **GIVEN** a change that adds a subfield with 3 to 15 character n-grams
- **WHEN** the token scenario runs
- **THEN** the new field has no budget and the test fails until the budget file is revised with a reason

#### Scenario: Work grows faster than the catalogue
- **GIVEN** a query change that makes scoring quadratic in the document count
- **WHEN** the work scenario runs
- **THEN** the relative rule between 2 000 and 10 000 products fails

#### Scenario: Profile counters not deterministic
- **GIVEN** the spike shows that a profile counter differs between two runs on identical input
- **WHEN** the work scenario is implemented
- **THEN** `luceneWork` is not budgeted, `hitsTotal` and matching-document counts are, and the README says Lucene work is not measured

#### Scenario: Faster because nothing is found
- **GIVEN** a query change that returns no hits for several of the 12 queries
- **WHEN** the work scenario runs
- **THEN** `luceneWork` drops but `hitsTotal` falls below the allowed minimum and the test fails

#### Scenario: OpenSearch missing in CI
- **GIVEN** `CI=true` and no OpenSearch on the configured port
- **WHEN** the OpenSearch scenarios run
- **THEN** they fail with a message naming the port

#### Scenario: OpenSearch missing on a developer machine
- **GIVEN** `CI` unset and no OpenSearch
- **WHEN** the scenarios run
- **THEN** they are skipped with a message and the pure scenarios still run

### Requirement: Route order work is counted by the planner result and budgeted
`ShoppingRouteOrderPlanner.Result` SHALL carry `moveEvaluations` (2-opt moves evaluated, 0 in list order and in the unmeasured fallbacks) and `cellVisits` (cells taken from the queues of all breadth-first searches); both are work counts that do not change the planned order, the lengths or any other field. Benchmark scenarios `routing.routeOrder.60stops` (no checkout candidate) and `routing.routeOrder.60stops8checkouts` (8 candidates) SHALL plan 60 stops on a seeded synthetic layout of 200 x 200 cells and SHALL budget `moveEvaluations`, `cellVisits`, `visits`, `totalMeters` and `budgetExhausted`. The planner performance test SHALL NOT assert elapsed time.

#### Scenario: Counts are deterministic
- **WHEN** the same input is planned twice
- **THEN** `moveEvaluations`, `cellVisits` and `totalMeters` are equal

#### Scenario: 2-opt budget is visible
- **GIVEN** a rule with `maxMoveEvaluations` 100
- **WHEN** 60 stops with 8 checkout candidates are planned
- **THEN** `moveEvaluations` is 100 and `budgetExhausted` is true

#### Scenario: Fallback does no search
- **GIVEN** a grid that exceeds the routing limit or has no walkable mask
- **WHEN** the planner runs
- **THEN** `cellVisits` and `moveEvaluations` are 0

#### Scenario: Route order regression
- **GIVEN** a change that doubles the searches or the 2-opt evaluations
- **WHEN** the route order scenarios run
- **THEN** `cellVisits` or `moveEvaluations` exceeds its budget and the test fails

### Requirement: Benchmark inputs are synthetic, seeded and labelled
Benchmark layouts and catalogues SHALL be generated in memory from a fixed seed with `java.util.Random`, SHALL use only axis-aligned elements (`rotation` 0) so footprints use integer arithmetic, SHALL NOT contain real catalogue rows, store data or measurements, and SHALL NOT be written to the repository as data files. The report `target/perf-report.json` SHALL carry `origin` `synthetic`, `measure` `work-count` and the text "no production numbers", and the README of the budget file SHALL state that budgets are gates against change and not targets or capacity claims.

#### Scenario: Report labels
- **WHEN** the benchmarks finish
- **THEN** `target/perf-report.json` has `origin` `synthetic`, `measure` `work-count`, the budget revision and a status per scenario

#### Scenario: No production claim in text
- **WHEN** the README and the report are read
- **THEN** neither contains a latency, throughput or capacity statement for production

