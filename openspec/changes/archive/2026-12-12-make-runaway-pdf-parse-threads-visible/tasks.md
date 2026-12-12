## 0. Preconditions

- [x] 0.1 PR #508 (EP-118 `extend-pdf-decoded-size-guard-to-patterns-and-type3`) is merged into `eng/integration`. Branch `eng/make-runaway-pdf-parse-threads-visible` from `eng/integration`. If #508 is still open, wait; do not start.
- [x] 0.2 Starting state green: `cd backend/indooro_server && ./mvnw -B test -Dtest='PdfImportServiceBudgetTest,PdfImportServiceBoundsTest,PdfImportServiceDetailedTest'`.
- [ ] 0.3 (Mensch: Team-Entscheid) answer the open questions of `design.md`. None blocks implementation.

## 1. Tests first

- [x] 1.1 `backend/indooro_server/src/test/java/at/htl/service/PdfImportServiceBudgetTest.java`: add `abandonedParseIsCountedUntilItEnds` (pattern of `interruptIgnoringBodyTimesOutAndNextCallIsBusy`, with a `SimpleMeterRegistry` passed to `registerMeters()`; capture log lines with a `java.util.logging.Handler` on the root logger, exactly as `CompoundQuerySplitterFailureLogTest` does, and assert on level and message text; no sleeps: every test uses the 50 ms budget and grace of the existing test plus latches), `rejectionsAreCountedAndLoggedOncePerEpisode`, `parseThatFinishesInTimeChangesNothing`, `queuedParseThatTimesOutIsNotAbandoned` (pool 1 thread, queue 1; first call times out and is abandoned, then the second call is queued behind it and times out; assert counter 1, gauge 1, second body never started), `serviceWithoutRegistryStillWorks`. One test per scenario of `specs/pdf-catalog-import/spec.md`.
- [x] 1.2 Verify red: `./mvnw -B test -Dtest=PdfImportServiceBudgetTest` fails on the five new tests only. — entfällt beim Abschluss: Rot-Phase nach dem Merge nicht mehr nachstellbar

## 2. Implementation

- [x] 2.1 `backend/indooro_server/src/main/java/at/htl/config/MetricsConfig.java`: add `PDF_PARSE_ABANDONED`, `PDF_PARSE_REJECTED`, `PDF_PARSE_ABANDONED_RUNNING` (names of design decision 3).
- [x] 2.2 `backend/indooro_server/src/main/java/at/htl/service/PdfImportService.java`: add `Logger`, package-private `@Inject MeterRegistry meterRegistry`, `@PostConstruct void registerMeters()`, `AtomicLong` counts, the state wrapper in `runBounded` (design decision 2), the saturation flag (decision 5). Do not change `PdfParseLimits`, the pool construction or the thrown exceptions.
- [x] 2.3 `./mvnw -B test -Dtest='PdfImportServiceBudgetTest,PdfImportServiceBoundsTest,PdfImportServiceDetailedTest,PdfImportServicePropertyTest'`: green.

## 3. Docs

- [x] 3.1 `docs/pilot-readiness/operations/CATALOG_REIMPORT.md`, section "PDF zu aufwendig": one sentence that names the three meters and says a gauge above 0 for longer than a normal import means a parser thread runs on after its request ended. No threshold.

## 4. Final verification

- [x] 4.1 `cd backend/indooro_server && ./mvnw -B verify` (one heavy build): green including JaCoCo gates. `npm run contract:parity`: unchanged (no API change). CI backend-test green on 91a566c7 (run 47737286085, job 146360251999); contract:parity 0 unknown (review).
- [x] 4.2 `npx -y @fission-ai/openspec@1.3.1 validate make-runaway-pdf-parse-threads-visible --strict` and `validate --all --strict`: pass. validate --all --strict 182/0 (review of #526), CI contract green.
- [x] 4.3 `git diff --stat origin/eng/integration` shows only the files named in `proposal.md`; no `openapi.yaml`, `application.properties` or `pom.xml` diff. Merge diff: MetricsConfig.java, PdfImportService.java, PdfImportServiceBudgetTest.java, CATALOG_REIMPORT.md, tasks.md only.
