## Why

`PdfImportService.runBounded` (`backend/indooro_server/src/main/java/at/htl/service/PdfImportService.java`, lines 108-127) waits for the parse at most `budget + hardGrace` (20 s + 2 s, `PdfParseLimits.DEFAULT`) and then calls `future.cancel(true)`. Verified by reading the code and by the existing test `PdfImportServiceBudgetTest.interruptIgnoringBodyTimesOutAndNextCallIsBusy`: a body that ignores the interrupt (PDFBox does) keeps its pool thread after the caller got `PDF_TOO_COMPLEX`. The pool has 2 threads and a queue of 4 (`PdfParseLimits.DEFAULT`), so a few such files make every later import answer 422 BUSY until the threads end.

Nothing tells an operator that this happens:

- `PdfImportService` has no logger and no meter. The BUSY answer is the same message as a real "too complex" file (`PDF_TOO_COMPLEX`, the message deliberately names no limit).
- The thread of a timed-out parse is not counted anywhere, so "pool saturated by runaway threads" cannot be told from "two admins imported at once".
- `/q/metrics` exists (EP-51, `config/MetricsConfig`, `MobileRateLimitFilter` is the pattern for a counter), but has no PDF meter.

The bound itself is already there (fixed pool, bounded queue, `AbortPolicy`, daemon threads, EP-108). Source: "Found, not fixed" of PR #477 (EP-108). This change adds only the signal.

## What Changes

- In `PdfImportService.runBounded`, track every submitted body with a small state (not started, running, finished, abandoned). When the caller gives up (timeout or interrupt) while the body is running, mark it abandoned: increment a counter, log one WARN line with the pool thread name and the waited time, and keep it counted as "still running" until the body really returns; then log one INFO line with the total run time.
- On BUSY (`RejectedExecutionException`) increment a counter and log one WARN line with the pool state (active threads, queued tasks, abandoned threads still running). The BUSY line is written when the pool turns saturated, not on every rejected request, so a flood does not flood the log.
- Three meters, no tags (names in `MetricsConfig`): `indooro.pdf.parse.abandoned` (counter), `indooro.pdf.parse.rejected` (counter), `indooro.pdf.parse.abandoned.running` (gauge). A nonzero gauge for longer than the longest honest parse is the signal that PDFBox threads run on.
- No change of the limits, the pool size, the HTTP answers or the API.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `pdf-catalog-import`: ADDED requirement "Abandoned and rejected parses are visible to the operator".

## Impact

- Backend files: `service/PdfImportService.java` (`runBounded`, one logger, meter registration), `config/MetricsConfig.java` (three name constants). Tests: additions to `service/PdfImportServiceBudgetTest.java`. Docs: one sentence in `docs/pilot-readiness/operations/CATALOG_REIMPORT.md` (section "PDF zu aufwendig") that names the meters.
- API, migrations, dependencies, `application.properties`, `pom.xml`: none (`quarkus-micrometer-registry-prometheus` and `org.jboss.logging.Logger` are already used by other services).
- Depends on EP-108 `bound-pdf-parsing-time-and-memory` (merged, human tasks open). Soft EP-118 `extend-pdf-decoded-size-guard-to-patterns-and-type3` (PR #508, open).
- Conflict and order with PR #508: #508 does not touch `PdfImportService.java` (its own tasks say so), so there is no line conflict in the service. It does edit `PdfImportServiceBudgetTest.java`, `PdfBombFixtures.java`, `docs/pilot-readiness/operations/CATALOG_REIMPORT.md` and the `pdf-catalog-import` capability (a different ADDED requirement, so the deltas do not collide). The shared files are the test class and the doc paragraph. **This change starts after #508 has merged**, then merges `eng/integration` before the first edit.
- Cloud class 1 (Linux, `./mvnw -B test`).
- Not in this change: process isolation or a sub-process parser (separate team decision), killing the thread (`Thread.stop` does not exist any more), a second pool or a configurable pool size, rejecting new parses by a rule other than the existing `AbortPolicy`, a health check or readiness group, alert rules or dashboards, any change to PDFBox.
