package at.htl.service;

import at.htl.service.PdfBudgetExceededException.Reason;
import at.htl.service.PdfImportService.BelegplanParseResult;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.HashSet;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.logging.Handler;
import java.util.logging.Level;
import java.util.logging.LogRecord;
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
        return new PdfParseLimits(d.maxBytes(), d.maxPages(), maxPageChars, maxTotalChars, budget, grace, scratch, threads, queue,
                d.maxDecodedPageBytes(), d.maxDecodedTotalBytes());
    }

    private static Set<String> scratchFiles() throws IOException {
        Set<String> names = new HashSet<>();
        try (DirectoryStream<Path> ds = Files.newDirectoryStream(Path.of(System.getProperty("java.io.tmpdir")), "PDFBox*")) {
            ds.forEach(p -> names.add(p.getFileName().toString()));
        }
        return names;
    }

    /** A large but legitimate decoded stream below the decoded-size cap is still parsed (and leaves no scratch file). */
    @Test
    void largeStreamWithinTheDecodedCapIsParsed() throws Exception {
        byte[] pdf = PdfBombFixtures.inflateBomb(20);
        assertTrue(pdf.length < 1024 * 1024, "must be small on disk");
        Set<String> before = scratchFiles();

        BelegplanParseResult result = new PdfImportService().parseDetailed(pdf);

        assertEquals(0, result.report().textLines());
        Set<String> after = scratchFiles();
        after.removeAll(before);
        assertTrue(after.isEmpty(), "scratch files left behind: " + after);
    }

    /**
     * Real deflate bombs (200 MiB decoded, a few hundred KB on disk) through the real parse path with the default
     * limits. PDFBox 3.0.1 would hold the decoded page content in the heap; the decoded-size guard rejects it first.
     */
    @Test
    void repeatedOperatorBombIsRejectedAsMemory() throws Exception {
        byte[] bomb = PdfBombFixtures.operatorBomb(200, "q Q ");
        assertTrue(bomb.length < 2 * 1024 * 1024, "bomb must be small on disk: " + bomb.length);

        PdfBudgetExceededException e = assertThrows(PdfBudgetExceededException.class,
                () -> new PdfImportService().parseDetailed(bomb));

        assertEquals(Reason.MEMORY, e.reason());
    }

    @Test
    void textOperatorBombWithoutFontIsRejectedAsMemory() throws Exception {
        byte[] bomb = PdfBombFixtures.operatorBomb(200, "BT (A) Tj ET ");

        PdfBudgetExceededException e = assertThrows(PdfBudgetExceededException.class,
                () -> new PdfImportService().parseDetailed(bomb));

        assertEquals(Reason.MEMORY, e.reason());
    }

    /** Far below the decoded-size cap, but every unbalanced "q" clones the graphics state: OOM at 256 MiB heap without the depth guard. */
    @Test
    void unbalancedGraphicsStateSaveBombIsRejectedAsMemory() throws Exception {
        byte[] bomb = PdfBombFixtures.operatorBomb(2, "q ");

        PdfBudgetExceededException e = assertThrows(PdfBudgetExceededException.class,
                () -> new PdfImportService().parseDetailed(bomb));

        assertEquals(Reason.MEMORY, e.reason());
    }

    /** Millions of tiny Tj: PDFBox keeps a TextPosition per glyph until the page ends, so the text cap counts per glyph. */
    @Test
    void manyTinyTextOperatorsHitTheTextCapEarly() throws Exception {
        byte[] bomb = PdfBombFixtures.operatorBomb(2, "BT /F1 1 Tf (A) Tj ET ");
        PdfImportService svc = new PdfImportService(limits(5000, 2_000_000, Duration.ofSeconds(20), Duration.ofSeconds(2),
                256L << 20, 2, 4), System::nanoTime);

        assertEquals(Reason.TEXT, assertThrows(PdfBudgetExceededException.class, () -> svc.parseDetailed(bomb)).reason());
    }

    @Test
    void legacyImportRejectsTheBombToo() throws Exception {
        byte[] bomb = PdfBombFixtures.operatorBomb(200, "q Q ");

        assertEquals(Reason.MEMORY, assertThrows(PdfBudgetExceededException.class,
                () -> new PdfImportService().importFromPdf(bomb)).reason());
    }

    @Test
    void formXObjectBombIsRejectedAsMemory() throws Exception {
        byte[] bomb = PdfBombFixtures.formXObjectBomb(200, "q Q ");

        PdfBudgetExceededException e = assertThrows(PdfBudgetExceededException.class,
                () -> new PdfImportService().parseDetailed(bomb));

        assertEquals(Reason.MEMORY, e.reason());
    }

    /** 5 MiB decoded (far below the cap), but PDFBox would decode and buffer the form again at every nesting level. */
    @Test
    void selfReferencingFormIsRejectedAsMemory() throws Exception {
        byte[] bomb = PdfBombFixtures.selfReferencingForm(5, "/F Do ");
        assertTrue(bomb.length < 100 * 1024, "small on disk: " + bomb.length);

        assertEquals(Reason.MEMORY, assertThrows(PdfBudgetExceededException.class,
                () -> new PdfImportService().parseDetailed(bomb)).reason());
    }

    @Test
    void deepChainOfDistinctFormsIsBoundedBySizeTimesDepth() throws Exception {
        byte[] bomb = PdfBombFixtures.formChain(16, 3, "q Q ");

        assertEquals(Reason.MEMORY, assertThrows(PdfBudgetExceededException.class,
                () -> new PdfImportService().parseDetailed(bomb)).reason());
    }

    @Test
    void modestFormNestingIsStillParsed() throws Exception {
        new PdfImportService().parseDetailed(PdfBombFixtures.formChain(4, 0, "q Q "));
    }

    @Test
    void totalDecodedCapAcrossPagesIsEnforced() throws Exception {
        byte[] pdf = PdfBombFixtures.manyBigPages(4, 2, "q Q ");
        PdfParseLimits d = PdfParseLimits.DEFAULT;
        // each page 2 MiB (below the page cap of 3 MiB), together 8 MiB over the total cap of 5 MiB
        PdfImportService svc = new PdfImportService(new PdfParseLimits(d.maxBytes(), d.maxPages(), d.maxPageChars(),
                d.maxTotalChars(), d.budget(), d.hardGrace(), d.maxScratchBytes(), 2, 4, 3L << 20, 5L << 20), System::nanoTime);

        assertEquals(Reason.MEMORY, assertThrows(PdfBudgetExceededException.class, () -> svc.parseDetailed(pdf)).reason());
    }

    @Test
    void decodedCapHasAnObservedExactBoundary() throws Exception {
        byte[] pdf = PdfBombFixtures.operatorBomb(2, "q Q ");
        PdfParseLimits d = PdfParseLimits.DEFAULT;
        PdfImportService within = new PdfImportService(new PdfParseLimits(d.maxBytes(), d.maxPages(), d.maxPageChars(),
                d.maxTotalChars(), d.budget(), d.hardGrace(), d.maxScratchBytes(), 2, 4, 2L << 20, 2L << 20), System::nanoTime);
        PdfImportService over = new PdfImportService(new PdfParseLimits(d.maxBytes(), d.maxPages(), d.maxPageChars(),
                d.maxTotalChars(), d.budget(), d.hardGrace(), d.maxScratchBytes(), 2, 4, (2L << 20) - 1, 2L << 20), System::nanoTime);

        within.parseDetailed(pdf);
        assertEquals(Reason.MEMORY, assertThrows(PdfBudgetExceededException.class, () -> over.parseDetailed(pdf)).reason());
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

    /** The body ignores the interrupt: the call times out, the thread stays busy, the next call is answered BUSY. */
    @Test
    void interruptIgnoringBodyTimesOutAndNextCallIsBusy() throws Exception {
        PdfImportService svc = new PdfImportService(limits(1000, 1000, Duration.ofMillis(50), Duration.ofMillis(50),
                1 << 20, 1, 0), System::nanoTime);
        CountDownLatch started = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        CountDownLatch finished = new CountDownLatch(1);
        try {
            PdfBudgetExceededException first = assertThrows(PdfBudgetExceededException.class, () -> svc.runBounded(() -> {
                started.countDown();
                boolean done = false;
                while (!done) {
                    try {
                        done = release.await(10, TimeUnit.MINUTES);
                    } catch (InterruptedException ignored) {
                        // swallow, like a parser that does not react to interrupts
                    }
                }
                finished.countDown();
                return "late";
            }, svc.limits()));
            assertEquals(Reason.TIME, first.reason());
            assertTrue(started.await(5, TimeUnit.SECONDS));

            PdfBudgetExceededException second = assertThrows(PdfBudgetExceededException.class,
                    () -> svc.runBounded(() -> "next", svc.limits()));

            assertEquals(Reason.BUSY, second.reason());
        } finally {
            release.countDown();
            assertTrue(finished.await(5, TimeUnit.SECONDS));
        }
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

    // ---- extend-pdf-decoded-size-guard-to-patterns-and-type3 ----

    private static PdfBudgetExceededException rejected(byte[] pdf) {
        return assertThrows(PdfBudgetExceededException.class, () -> new PdfImportService().parseDetailed(pdf));
    }

    @Test
    void type3GlyphProcedureBombIsRejectedAsMemory() throws Exception {
        byte[] bomb = PdfBombFixtures.type3GlyphBomb(200, "q Q ");
        assertTrue(bomb.length < 2 * 1024 * 1024, "bomb must be small on disk: " + bomb.length);

        assertEquals(Reason.MEMORY, rejected(bomb).reason());
        assertEquals(Reason.MEMORY, assertThrows(PdfBudgetExceededException.class,
                () -> new PdfImportService().importFromPdf(bomb)).reason());
    }

    @Test
    void fontFileBombIsRejectedAsMemory() throws Exception {
        byte[] bomb = PdfBombFixtures.fontFileBomb(200);
        assertTrue(bomb.length < 2 * 1024 * 1024, "bomb must be small on disk: " + bomb.length);

        assertEquals(Reason.MEMORY, rejected(bomb).reason());
    }

    @Test
    void type0DescendantFontBombIsRejectedAsMemory() throws Exception {
        assertEquals(Reason.MEMORY, rejected(PdfBombFixtures.type0FontFileBomb(200)).reason());
    }

    @Test
    void fontInsideFormBombIsRejectedAsMemory() throws Exception {
        assertEquals(Reason.MEMORY, rejected(PdfBombFixtures.fontInFormBomb(200)).reason());
    }

    @Test
    void formCycleWithFontIsRejectedAsMemory() throws Exception {
        assertEquals(Reason.MEMORY, rejected(PdfBombFixtures.formCycleWithFont()).reason());
    }

    @Test
    void fontChainOver16IsRejectedAsMemory() throws Exception {
        assertEquals(Reason.MEMORY, rejected(PdfBombFixtures.fontChain(17)).reason());
    }

    @Test
    void fontChainWithinTheDepthCapIsParsed() throws Exception {
        new PdfImportService().parseDetailed(PdfBombFixtures.fontChain(5));
    }

    @Test
    void sharedFontOnFiftyPagesIsCountedOnce() throws Exception {
        // 50 x 3 MiB would be 150 MiB if every use counted; once per document it is 3 MiB.
        byte[] pdf = PdfBombFixtures.sharedFontManyPages(50, 3);
        new PdfImportService().parseDetailed(pdf);
    }

    @Test
    void sharedFontAndType3On50PagesAreCountedOnceAtAboutThreeMiB() throws Exception {
        byte[] pdf = PdfBombFixtures.sharedFontAndType3ManyPages(50, 3);
        PdfParseLimits d = PdfParseLimits.DEFAULT;
        long font = 3L << 20;
        // total cap 3 MiB + 256 KiB (page cap alike): the font once plus the page contents and the Type 3 procedure fit
        PdfImportService above = new PdfImportService(limitsWithDecodedCaps(d, font + (256L << 10), font + (256L << 10)),
                System::nanoTime);
        // total cap one byte below the font: the font is really counted (not skipped)
        PdfImportService below = new PdfImportService(limitsWithDecodedCaps(d, font + (256L << 10), font - 1),
                System::nanoTime);

        assertEquals(50, above.parseDetailed(pdf).report().pages());
        assertEquals(Reason.MEMORY, assertThrows(PdfBudgetExceededException.class, () -> below.parseDetailed(pdf)).reason());
        // with the default limits (128 MiB total) the same document is parsed too
        new PdfImportService().parseDetailed(pdf);
    }

    private static PdfParseLimits limitsWithDecodedCaps(PdfParseLimits d, long page, long total) {
        return new PdfParseLimits(d.maxBytes(), d.maxPages(), d.maxPageChars(), d.maxTotalChars(), d.budget(),
                d.hardGrace(), d.maxScratchBytes(), 2, 4, page, total);
    }

    @Test
    void legitimateType3FontIsParsed() throws Exception {
        new PdfImportService().parseDetailed(PdfBombFixtures.type3Small());
    }

    @Test
    void distinctFontsSumOverTheTotalCap() throws Exception {
        // each page is under the 32 MiB page cap (25 MiB); six distinct programs are 150 MiB > 128 MiB
        assertEquals(Reason.MEMORY, rejected(PdfBombFixtures.distinctFontsOnPages(6, 25)).reason());
    }

    @Test
    void patternAndImageStreamsAreNotDecoded() throws Exception {
        new PdfImportService().parseDetailed(PdfBombFixtures.patternBomb(200));
        new PdfImportService().parseDetailed(PdfBombFixtures.imageBomb(200));
    }

    @Test
    void type3ProcedureWithWidthsIsNotDecoded() throws Exception {
        // Pin: PDFBox 3.0.1 does not read the procedure while extracting text if /Widths has the code (a 20 MiB
        // procedure parses). The guard still counts every /CharProcs stream (design decision 4), so a 200 MiB one is
        // rejected although the stripper alone would survive it: deviation from the last scenario of the spec.
        new PdfImportService().parseDetailed(PdfBombFixtures.type3GlyphWithWidths(20));
        assertEquals(Reason.MEMORY, rejected(PdfBombFixtures.type3GlyphWithWidths(200)).reason());
    }

    /** The Belegplan PDFs in the repository (real fonts, a JPEG2000 image) must parse: the guard must not decode images. */
    @Test
    void repositoryBelegplanPdfsAreParsed() throws Exception {
        for (String name : new String[]{"Demo_Belegplan.pdf", "Belegplan_ocr.pdf"}) {
            Path file = Path.of(name);
            assertTrue(Files.exists(file), name + " missing");
            new PdfImportService().parseDetailed(Files.readAllBytes(file));
        }
    }

    // ---- make-runaway-pdf-parse-threads-visible ----

    private final List<LogRecord> pdfLogs = new CopyOnWriteArrayList<>();
    private volatile CountDownLatch endedLogged = new CountDownLatch(1);
    private final Handler logHandler = new Handler() {
        @Override
        public void publish(LogRecord record) {
            String m = record.getMessage();
            if (m != null && m.startsWith("pdf parse")) {
                pdfLogs.add(record);
                if (m.startsWith("pdf parse abandoned body ended")) endedLogged.countDown();
            }
        }

        @Override
        public void flush() {
        }

        @Override
        public void close() {
        }
    };
    private final java.util.logging.Logger rootLogger = java.util.logging.Logger.getLogger("");
    private Level previousLevel;

    @BeforeEach
    void captureLogs() {
        previousLevel = rootLogger.getLevel();
        rootLogger.setLevel(Level.ALL);
        rootLogger.addHandler(logHandler);
    }

    @AfterEach
    void releaseLogs() {
        rootLogger.removeHandler(logHandler);
        rootLogger.setLevel(previousLevel);
    }

    private long logCount(Level level, String prefix) {
        return pdfLogs.stream().filter(r -> r.getLevel().equals(level) && r.getMessage().startsWith(prefix)).count();
    }

    private static PdfImportService quickTimeoutService(int threads, int queue, SimpleMeterRegistry registry) {
        PdfImportService svc = new PdfImportService(limits(1000, 1000, Duration.ofMillis(50), Duration.ofMillis(50),
                1 << 20, threads, queue), System::nanoTime);
        if (registry != null) {
            svc.meterRegistry = registry;
            svc.registerMeters();
        }
        return svc;
    }

    /** A body that swallows interrupts until {@code release} is counted down, like PDFBox. */
    private static Callable<String> interruptIgnoring(CountDownLatch started, CountDownLatch release) {
        return () -> {
            started.countDown();
            boolean done = false;
            while (!done) {
                try {
                    done = release.await(10, TimeUnit.MINUTES);
                } catch (InterruptedException ignored) {
                    // swallow
                }
            }
            return "late";
        };
    }

    private static double count(SimpleMeterRegistry registry, String name) {
        return registry.get(name).counter().count();
    }

    private static double gauge(SimpleMeterRegistry registry) {
        return registry.get("indooro.pdf.parse.abandoned.running").gauge().value();
    }

    private static void abandonOne(PdfImportService svc, CountDownLatch started, CountDownLatch release) {
        PdfBudgetExceededException e = assertThrows(PdfBudgetExceededException.class,
                () -> svc.runBounded(interruptIgnoring(started, release), svc.limits()));
        assertEquals(Reason.TIME, e.reason());
    }

    @Test
    void abandonedParseIsCountedUntilItEnds() throws Exception {
        SimpleMeterRegistry registry = new SimpleMeterRegistry();
        PdfImportService svc = quickTimeoutService(1, 0, registry);
        CountDownLatch started = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        try {
            abandonOne(svc, started, release);
            assertEquals(1, count(registry, "indooro.pdf.parse.abandoned"));
            assertEquals(1, gauge(registry));
            assertEquals(1, logCount(Level.WARNING, "pdf parse abandoned thread=pdf-parse-"));
        } finally {
            release.countDown();
        }
        assertTrue(endedLogged.await(5, TimeUnit.SECONDS));
        assertEquals(0, gauge(registry));
        assertEquals(1, count(registry, "indooro.pdf.parse.abandoned"));
        assertEquals(1, logCount(Level.INFO, "pdf parse abandoned body ended thread=pdf-parse-"));
    }

    @Test
    void rejectionsAreCountedAndLoggedOncePerEpisode() throws Exception {
        SimpleMeterRegistry registry = new SimpleMeterRegistry();
        PdfImportService svc = quickTimeoutService(1, 0, registry);
        CountDownLatch started = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        try {
            abandonOne(svc, started, release);
            for (int i = 0; i < 3; i++) {
                assertEquals(Reason.BUSY, assertThrows(PdfBudgetExceededException.class,
                        () -> svc.runBounded(() -> "x", svc.limits())).reason());
            }
            assertEquals(3, count(registry, "indooro.pdf.parse.rejected"));
            assertEquals(1, logCount(Level.WARNING, "pdf parse pool saturated"));
        } finally {
            release.countDown();
        }
        assertTrue(endedLogged.await(5, TimeUnit.SECONDS));
        // the end log is written inside the body, the pool thread is free a moment later: retry on BUSY, bounded
        long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5);
        String accepted = null;
        while (accepted == null) {
            try {
                accepted = svc.runBounded(() -> "ok", svc.limits());
            } catch (PdfBudgetExceededException busy) {
                if (busy.reason() != Reason.BUSY || System.nanoTime() > deadline) throw busy;
                Thread.onSpinWait();
            }
        }
        assertEquals("ok", accepted);
        double rejectedSoFar = count(registry, "indooro.pdf.parse.rejected");

        CountDownLatch started2 = new CountDownLatch(1);
        CountDownLatch release2 = new CountDownLatch(1);
        try {
            abandonOne(svc, started2, release2);
            assertThrows(PdfBudgetExceededException.class, () -> svc.runBounded(() -> "x", svc.limits()));
            assertEquals(rejectedSoFar + 1, count(registry, "indooro.pdf.parse.rejected"));
            assertEquals(2, logCount(Level.WARNING, "pdf parse pool saturated"));
        } finally {
            release2.countDown();
        }
    }

    @Test
    void parseThatFinishesInTimeChangesNothing() throws Exception {
        SimpleMeterRegistry registry = new SimpleMeterRegistry();
        PdfImportService svc = quickTimeoutService(1, 0, registry);

        assertEquals("done", svc.runBounded(() -> "done", svc.limits()));

        assertEquals(0, count(registry, "indooro.pdf.parse.abandoned"));
        assertEquals(0, count(registry, "indooro.pdf.parse.rejected"));
        assertEquals(0, gauge(registry));
        assertTrue(pdfLogs.isEmpty(), "unexpected log lines: " + pdfLogs.size());
    }

    @Test
    void queuedParseThatTimesOutIsNotAbandoned() throws Exception {
        SimpleMeterRegistry registry = new SimpleMeterRegistry();
        PdfImportService svc = quickTimeoutService(1, 1, registry);
        CountDownLatch started = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        AtomicBoolean secondStarted = new AtomicBoolean();
        try {
            abandonOne(svc, started, release);
            PdfBudgetExceededException second = assertThrows(PdfBudgetExceededException.class, () -> svc.runBounded(() -> {
                secondStarted.set(true);
                return "second";
            }, svc.limits()));
            assertEquals(Reason.TIME, second.reason());
            assertEquals(1, count(registry, "indooro.pdf.parse.abandoned"));
            assertEquals(1, gauge(registry));
        } finally {
            release.countDown();
        }
        assertTrue(endedLogged.await(5, TimeUnit.SECONDS));
        assertFalse(secondStarted.get(), "the queued body must never run");
        assertEquals(1, count(registry, "indooro.pdf.parse.abandoned"));
        assertEquals(0, gauge(registry));
    }

    @Test
    void serviceWithoutRegistryStillWorks() throws Exception {
        PdfImportService svc = quickTimeoutService(1, 0, null);
        CountDownLatch started = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        try {
            abandonOne(svc, started, release);
            assertThrows(PdfBudgetExceededException.class, () -> svc.runBounded(() -> "x", svc.limits()));
        } finally {
            release.countDown();
        }
        assertTrue(endedLogged.await(5, TimeUnit.SECONDS));
        assertEquals(1, logCount(Level.WARNING, "pdf parse abandoned thread="));
        assertEquals(1, logCount(Level.INFO, "pdf parse abandoned body ended"));
        assertEquals(1, logCount(Level.WARNING, "pdf parse pool saturated"));
    }
}
