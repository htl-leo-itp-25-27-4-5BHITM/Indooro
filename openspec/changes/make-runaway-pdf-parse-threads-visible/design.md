## Context

`runBounded` is the only place where a parse is submitted. Facts verified in the code (2026-12-07): fixed `ThreadPoolExecutor` (`limits.poolThreads()` = 2, queue `limits.poolQueue()` = 4, `AbortPolicy`), daemon threads `pdf-parse-N`, `allowCoreThreadTimeOut(true)` with 30 s. A timeout calls `future.cancel(true)`; the interrupt reaches the thread, but PDFBox does not check it. After the cooperative checks of EP-108 (budget in `writeString`, decoded-size guard of EP-118) most runaway parses stop themselves; the rest is exactly what this change makes visible.

## Goals / Non-Goals

Goals: tell an operator (a) that a parse thread outlived its caller, (b) for how long, (c) that new parses were refused because of it.

Non-goals: stopping the thread, changing limits, process isolation, alerting rules.

## Decisions

1. **Signal only; the bound already exists.** A "bounded executor so runaway parses cannot pile up" is already the current design: 2 threads, queue 4, `AbortPolicy`. A second bound or a new rejection rule would be new behaviour without a measured need. Alternative rejected: a separate watchdog thread that scans `Thread.getAllStackTraces()`; it adds a thread and races with the pool.
2. **State per submitted body.** One `AtomicInteger` per call: `NEW` (queued), `RUNNING`, `FINISHED`, `ABANDONED`. The wrapper around the body does `NEW -> RUNNING` at start and `RUNNING -> FINISHED` in `finally`. The timeout path does `RUNNING -> ABANDONED`; if the CAS fails because the state is `NEW` or `FINISHED`, it does nothing. If the wrapper's `finally` finds `ABANDONED`, it knows the abandoned thread has now ended and decrements the gauge. If the caller times out while the task is still `NEW` (it waited in the queue), `cancel(true)` marks the future cancelled so the wrapper never starts (the cancelled entry leaves the queue when a thread polls it, as today), nothing ran, nothing is abandoned (the counter is not incremented). The compare-and-set makes the race between "caller gives up" and "body returns" safe: exactly one of them wins.
3. **Meters without tags.** `MetricsConfig` keeps tag values fixed and never from request data. A tag-free counter cannot violate that. Names follow `indooro.ratelimit.rejected`: `indooro.pdf.parse.abandoned`, `indooro.pdf.parse.rejected`, `indooro.pdf.parse.abandoned.running`. Alternative: one meter with an `outcome` tag, as `indooro.openai.ranking`; rejected because the gauge has a different kind.
4. **Registry is optional.** `PdfImportService` is built with `new` in tests (package-private constructor) and by CDI in production. The registry is a package-private `@Inject MeterRegistry meterRegistry` field that may be null; the counts live in `AtomicLong`s of the service and the gauge reads them, so behaviour and logs do not depend on the registry (same null-guard as `MobileRateLimitFilter`). `@PostConstruct void registerMeters()` registers the gauge and counters; tests call it with a `SimpleMeterRegistry`.
5. **Log lines.** Logger `org.jboss.logging.Logger` (as the other services). Abandon: `WARN pdf parse abandoned thread=<pdf-parse-N> waitedMs=<n> abandonedRunning=<n>`. End of an abandoned body: `INFO pdf parse abandoned body ended thread=<name> totalMs=<n>`. Saturation: `WARN pdf parse pool saturated active=<n> queued=<n> abandonedRunning=<n>`, written when a rejection follows a successful submit (an `AtomicBoolean saturated`), reset by the next accepted submit, so a flood of BUSY requests writes one line per saturation episode. No file name, no user, no PDF content in any line.
6. **Time source.** Durations use the injected `clock` (`LongSupplier`, `System::nanoTime` in production) so tests need no sleeps beyond the existing ones.

## Data shapes

No persisted data. Meters: counter `indooro.pdf.parse.abandoned`, counter `indooro.pdf.parse.rejected`, gauge `indooro.pdf.parse.abandoned.running` (long, 0 to the pool size at most, since only a running body can be abandoned and the pool has `poolThreads` threads).

## Error cases

- Registry null (unit tests): no meters, logs and internal counts still work.
- Body throws after abandon: the wrapper's `finally` still decrements the gauge; the exception goes to the cancelled future and is dropped as today.
- Pool shut down (`@PreDestroy`): `shutdownNow` interrupts; bodies that end are counted as ended; no new submits.

## Risks

- The gauge reads 0 while a thread is stuck in `NEW` queue wait: correct, nothing runs.
- A body that never ends keeps the gauge at 1 until restart: that is the signal, not a bug.

## Migration

None. Meters appear after deploy; no existing dashboard changes.

## Open questions for the team

1. Does the team want an alert on `indooro.pdf.parse.abandoned.running > 0` for a duration, or a readiness check? No duration is proposed here; there is no measured honest parse time of a real Belegplan on the pilot hardware.
2. Is process isolation (parser in a child process that can be killed) wanted if the counter shows runaway threads in the pilot? Separate decision and separate change; this change only supplies the evidence.
3. Is a pool of 2 threads and a queue of 4 right for the pilot? Unchanged here (`PdfParseLimits.DEFAULT`, EP-108); the rejected counter will show whether it matters.
