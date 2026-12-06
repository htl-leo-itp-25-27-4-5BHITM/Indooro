package at.htl.service;

import at.htl.service.PdfBudgetExceededException.Reason;
import at.htl.service.PdfImportService.BelegplanParseResult;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.HashSet;
import java.util.Set;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.atomic.AtomicReference;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTimeoutPreemptively;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PdfImportServiceBudgetTest {

    private static PdfParseLimits limits(int maxPageChars, int maxTotalChars, Duration budget, Duration grace,
                                         long scratch, int threads, int queue) {
        PdfParseLimits d = PdfParseLimits.DEFAULT;
        return new PdfParseLimits(d.maxBytes(), d.maxPages(), maxPageChars, maxTotalChars, budget, grace, scratch, threads, queue);
    }

    private static Set<String> scratchFiles() throws IOException {
        Set<String> names = new HashSet<>();
        try (DirectoryStream<Path> ds = Files.newDirectoryStream(Path.of(System.getProperty("java.io.tmpdir")), "PDFBox*")) {
            ds.forEach(p -> names.add(p.getFileName().toString()));
        }
        return names;
    }

    /**
     * Observed with PDFBox 3.0.1 (see PR): page content streams are decoded as a stream and never touch the stream
     * cache, so a 20 MiB inflate bomb does not reach an 8 MiB scratch cap. The parse ends without exception, with
     * bounded heap, and leaves no scratch file.
     */
    @Test
    void inflateBombIsParsedWithoutTouchingTheScratchCap() throws Exception {
        byte[] bomb = PdfBombFixtures.inflateBomb(20);
        assertTrue(bomb.length < 1024 * 1024, "bomb must be small on disk");
        PdfImportService svc = new PdfImportService(limits(200_000, 2_000_000, Duration.ofSeconds(20), Duration.ofSeconds(2),
                8L << 20, 2, 4), System::nanoTime);
        Set<String> before = scratchFiles();

        BelegplanParseResult result = svc.parseDetailed(bomb);

        assertEquals(0, result.report().textLines());
        Set<String> after = scratchFiles();
        after.removeAll(before);
        assertTrue(after.isEmpty(), "scratch files left behind: " + after);
    }

    @Test
    void scratchCapIOExceptionMapsToMemory() {
        IOException wrapped = new IOException("outer", new IOException("Maximum allowed scratch file memory exceeded."));
        assertTrue(PdfImportService.isScratchExceeded(wrapped));
        assertFalse(PdfImportService.isScratchExceeded(new IOException("other")));
    }

    @Test
    void pageLimitIsCheckedBeforeExtraction() throws Exception {
        byte[] pdf = PdfBombFixtures.manyGlyphs(51, 10);
        assertThrows(PdfInputException.class, () -> new PdfImportService().parseDetailed(pdf));
    }

    @Test
    void textOverThePageCapIsRejected() throws Exception {
        byte[] pdf = PdfBombFixtures.manyGlyphs(1, 3000);
        PdfImportService svc = new PdfImportService(limits(1000, 2_000_000, Duration.ofSeconds(20), Duration.ofSeconds(2),
                256L << 20, 2, 4), System::nanoTime);

        PdfBudgetExceededException e = assertThrows(PdfBudgetExceededException.class, () -> svc.parseDetailed(pdf));

        assertEquals(Reason.TEXT, e.reason());
    }

    @Test
    void textOverTheTotalCapIsRejected() throws Exception {
        byte[] pdf = PdfBombFixtures.manyGlyphs(5, 800);
        PdfImportService svc = new PdfImportService(limits(1000, 2500, Duration.ofSeconds(20), Duration.ofSeconds(2),
                256L << 20, 2, 4), System::nanoTime);

        assertEquals(Reason.TEXT, assertThrows(PdfBudgetExceededException.class, () -> svc.parseDetailed(pdf)).reason());
    }

    @Test
    void textBudgetViolationIsNotReportedAsUnreadable() throws Exception {
        byte[] pdf = PdfBombFixtures.manyGlyphs(1, 3000);
        PdfImportService svc = new PdfImportService(limits(1000, 2_000_000, Duration.ofSeconds(20), Duration.ofSeconds(2),
                256L << 20, 2, 4), System::nanoTime);

        RuntimeException e = assertThrows(RuntimeException.class, () -> svc.parseDetailed(pdf));

        assertFalse(e instanceof PdfImportService.PdfUnreadableException);
        assertTrue(e instanceof PdfBudgetExceededException);
    }

    @Test
    void cooperativeTimeBudgetWithFakeClock() throws Exception {
        byte[] pdf = PdfBombFixtures.manyGlyphs(5, 200);
        Duration budget = Duration.ofSeconds(20);
        AtomicLong now = new AtomicLong();
        PdfImportService svc = new PdfImportService(limits(200_000, 2_000_000, budget, Duration.ofSeconds(30),
                256L << 20, 2, 4), () -> now.addAndGet(budget.toNanos()));

        PdfBudgetExceededException e = assertThrows(PdfBudgetExceededException.class, () -> svc.parseDetailed(pdf));

        assertEquals(Reason.TIME, e.reason());
    }

    @Test
    void hardBoundWhenTheBodyDoesNotReturn() throws Exception {
        PdfImportService svc = new PdfImportService(limits(1000, 1000, Duration.ofMillis(50), Duration.ofMillis(50),
                1 << 20, 1, 0), System::nanoTime);
        CountDownLatch never = new CountDownLatch(1);
        CountDownLatch interrupted = new CountDownLatch(1);

        PdfBudgetExceededException e = assertThrows(PdfBudgetExceededException.class, () -> svc.runBounded(() -> {
            try {
                never.await();
            } catch (InterruptedException ie) {
                interrupted.countDown();
            }
            return "late";
        }, svc.limits()));

        assertEquals(Reason.TIME, e.reason());
        assertTrue(interrupted.await(5, TimeUnit.SECONDS), "blocked task was not cancelled");
    }

    @Test
    void poolExhaustedAnswersBusy() throws Exception {
        PdfImportService svc = new PdfImportService(limits(1000, 1000, Duration.ofSeconds(20), Duration.ofSeconds(2),
                1 << 20, 1, 0), System::nanoTime);
        CountDownLatch started = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        AtomicReference<Throwable> first = new AtomicReference<>();
        Thread t = new Thread(() -> {
            try {
                svc.runBounded(() -> {
                    started.countDown();
                    release.await();
                    return "ok";
                }, svc.limits());
            } catch (Throwable ex) {
                first.set(ex);
            }
        });
        t.start();
        try {
            assertTrue(started.await(5, TimeUnit.SECONDS));
            PdfBudgetExceededException e = assertThrows(PdfBudgetExceededException.class,
                    () -> svc.runBounded(() -> "second", svc.limits()));
            assertEquals(Reason.BUSY, e.reason());
        } finally {
            release.countDown();
            t.join(5000);
        }
        assertEquals(null, first.get());
    }

    @Test
    void runBoundedRethrowsTheBodyExceptionUnchanged() {
        PdfImportService svc = new PdfImportService();
        assertThrows(PdfInputException.class, () -> svc.runBounded(() -> {
            throw new PdfInputException("x");
        }, PdfParseLimits.DEFAULT));
        assertThrows(IOException.class, () -> svc.runBounded(() -> {
            throw new IOException("io");
        }, PdfParseLimits.DEFAULT));
    }

    @Test
    void damagedFileReturnsWithinTheBound() {
        byte[] damaged = PdfBombFixtures.damaged(10 * 1024 * 1024);
        PdfImportService svc = new PdfImportService();
        assertTimeoutPreemptively(Duration.ofSeconds(30), () -> {
            try {
                svc.parseDetailed(damaged);
            } catch (PdfImportService.PdfUnreadableException | PdfBudgetExceededException expected) {
                // both are bounded, safe outcomes
            }
        });
    }

    @Test
    void normalBelegplanIsUnaffected() throws Exception {
        BelegplanParseResult result = new PdfImportService().parseDetailed(BelegplanFixtures.synthetic(400));

        assertEquals(400, result.items().size());
        assertEquals(400, result.report().itemLines());
    }

    @Test
    void legacyImportUsesTheSameBudget() throws Exception {
        byte[] pdf = PdfBombFixtures.manyGlyphs(1, 3000);
        PdfImportService svc = new PdfImportService(limits(1000, 2_000_000, Duration.ofSeconds(20), Duration.ofSeconds(2),
                256L << 20, 2, 4), System::nanoTime);

        assertEquals(Reason.TEXT, assertThrows(PdfBudgetExceededException.class, () -> svc.importFromPdf(pdf)).reason());
    }
}
