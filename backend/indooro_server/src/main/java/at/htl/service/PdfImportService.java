package at.htl.service;

import at.htl.model.Product;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import at.htl.config.MetricsConfig;
import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.Gauge;
import io.micrometer.core.instrument.MeterRegistry;
import jakarta.annotation.PostConstruct;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.jboss.logging.Logger;
import jakarta.annotation.PreDestroy;
import org.apache.pdfbox.Loader;
import org.apache.pdfbox.io.MemoryUsageSetting;
import org.eclipse.microprofile.openapi.annotations.media.Schema;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.text.PDFTextStripper;

import java.io.File;
import java.time.Duration;
import java.io.IOException;
import java.nio.file.Files;
import java.util.*;
import java.util.regex.Matcher;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Future;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.SynchronousQueue;
import java.util.concurrent.ThreadFactory;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.atomic.AtomicReference;
import java.util.function.LongSupplier;
import java.util.regex.Pattern;

@ApplicationScoped
public class PdfImportService {

    public record ImportItem(
            Integer id,
            String category,
            String meter,
            String pos,
            Integer level,
            Integer position,
            String name,
            String layoutCode
    ) {}

    static final long MAX_PDF_BYTES = 10L * 1024 * 1024;
    static final int MAX_PDF_PAGES = 50;
    static final int MAX_PAGE_CHARS = 200_000;
    static final int MAX_TEXT_CHARS = 2_000_000;
    static final long MAX_DECODED_PAGE_BYTES = 32L << 20;
    static final long MAX_DECODED_TOTAL_BYTES = 128L << 20;
    static final int MAX_GRAPHICS_STACK = 256;
    static final int MAX_FORM_NESTING = 16;
    static final Duration PARSE_BUDGET = Duration.ofSeconds(20);

    private static final String SCRATCH_EXCEEDED = "Maximum allowed scratch file memory exceeded";

    private final PdfParseLimits limits;
    private final LongSupplier clock;
    private final Object poolLock = new Object();
    private ThreadPoolExecutor pool;

    private static final Logger LOG = Logger.getLogger(PdfImportService.class);
    private static final int BODY_NEW = 0;
    private static final int BODY_RUNNING = 1;
    private static final int BODY_FINISHED = 2;
    private static final int BODY_ABANDONED = 3;

    /** Optional: null in unit tests; counts and logs do not depend on it. */
    @Inject
    MeterRegistry meterRegistry;

    private final AtomicLong abandonedRunning = new AtomicLong();
    private final AtomicBoolean saturated = new AtomicBoolean();
    private volatile Counter abandonedCounter;
    private volatile Counter rejectedCounter;

    public PdfImportService() {
        this(PdfParseLimits.DEFAULT, System::nanoTime);
    }

    PdfImportService(PdfParseLimits limits, LongSupplier clock) {
        this.limits = limits;
        this.clock = clock;
    }

    @PostConstruct
    void registerMeters() {
        if (meterRegistry == null) return;
        abandonedCounter = meterRegistry.counter(MetricsConfig.PDF_PARSE_ABANDONED);
        rejectedCounter = meterRegistry.counter(MetricsConfig.PDF_PARSE_REJECTED);
        Gauge.builder(MetricsConfig.PDF_PARSE_ABANDONED_RUNNING, abandonedRunning, v -> Math.max(0L, v.get()))
                .register(meterRegistry);
    }

    PdfParseLimits limits() {
        return limits;
    }

    @PreDestroy
    void shutdown() {
        synchronized (poolLock) {
            if (pool != null) {
                pool.shutdownNow();
                pool = null;
            }
        }
    }

    private ThreadPoolExecutor pool() {
        synchronized (poolLock) {
            if (pool == null) {
                BlockingQueue<Runnable> queue = limits.poolQueue() <= 0
                        ? new SynchronousQueue<>() : new ArrayBlockingQueue<>(limits.poolQueue());
                AtomicInteger n = new AtomicInteger();
                ThreadFactory tf = r -> {
                    Thread t = new Thread(r, "pdf-parse-" + n.incrementAndGet());
                    t.setDaemon(true);
                    return t;
                };
                pool = new ThreadPoolExecutor(limits.poolThreads(), limits.poolThreads(), 30, TimeUnit.SECONDS, queue, tf,
                        new ThreadPoolExecutor.AbortPolicy());
                pool.allowCoreThreadTimeOut(true);
            }
            return pool;
        }
    }

    /**
     * Runs {@code body} on the parse pool and waits at most budget + grace. The cooperative checks inside the body stop
     * normal work earlier; this is the hard bound for a body that does not return (PDFBox does not react to interrupts).
     */
    <T> T runBounded(Callable<T> body, PdfParseLimits lim) throws IOException {
        AtomicInteger state = new AtomicInteger(BODY_NEW);
        AtomicLong startedAt = new AtomicLong();
        AtomicReference<String> threadName = new AtomicReference<>("");
        Callable<T> tracked = () -> {
            state.set(BODY_RUNNING);
            startedAt.set(clock.getAsLong());
            threadName.set(Thread.currentThread().getName());
            try {
                return body.call();
            } finally {
                if (!state.compareAndSet(BODY_RUNNING, BODY_FINISHED)) {
                    abandonedRunning.decrementAndGet();
                    LOG.info("pdf parse abandoned body ended thread=" + threadName.get()
                            + " totalMs=" + (clock.getAsLong() - startedAt.get()) / 1_000_000L);
                }
            }
        };
        long submittedAt = clock.getAsLong();
        ThreadPoolExecutor executor = pool();
        Future<T> future;
        try {
            future = executor.submit(tracked);
            saturated.set(false);
        } catch (RejectedExecutionException busy) {
            if (rejectedCounter != null) rejectedCounter.increment();
            if (saturated.compareAndSet(false, true)) {
                LOG.warn("pdf parse pool saturated active=" + executor.getActiveCount()
                        + " queued=" + executor.getQueue().size() + " abandonedRunning=" + abandonedRunning.get());
            }
            throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.BUSY, busy);
        }
        try {
            return future.get(lim.budget().plus(lim.hardGrace()).toNanos(), TimeUnit.NANOSECONDS);
        } catch (TimeoutException timeout) {
            abandon(state, threadName, submittedAt);
            future.cancel(true);
            throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.TIME, timeout);
        } catch (InterruptedException interrupted) {
            abandon(state, threadName, submittedAt);
            future.cancel(true);
            Thread.currentThread().interrupt();
            throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.TIME, interrupted);
        } catch (ExecutionException failed) {
            Throwable cause = failed.getCause();
            if (cause instanceof IOException io) throw io;
            if (cause instanceof RuntimeException re) throw re;
            if (cause instanceof Error err) throw err;
            throw new IllegalStateException(cause);
        }
    }

    /**
     * Caller gives up: only a body that is running counts as abandoned (a queued one never starts after cancel).
     * Known, accepted windows: (1) a body that flips NEW to RUNNING in the microseconds after this check is not
     * counted, so the counter can undercount by one, never leak. (2) The body may end between the CAS and the
     * increment below; the gauge then dips to -1 for microseconds, so it publishes max(0, value) and self-heals.
     */
    private void abandon(AtomicInteger state, AtomicReference<String> threadName, long submittedAt) {
        if (!state.compareAndSet(BODY_RUNNING, BODY_ABANDONED)) return;
        long running = abandonedRunning.incrementAndGet();
        if (abandonedCounter != null) abandonedCounter.increment();
        LOG.warn("pdf parse abandoned thread=" + threadName.get()
                + " waitedMs=" + (clock.getAsLong() - submittedAt) / 1_000_000L + " abandonedRunning=" + running);
    }

    // Header (überall im Text), Zahlen begrenzt
    private static final Pattern HEADER_ANYWHERE =
            Pattern.compile("BELEGPLAN:\\s*KATEGORIE\\s+(\\d{1,9})\\s*-\\s*METER\\s+(\\d{1,9})", Pattern.CASE_INSENSITIVE);

    // Item-Zeile: POS + ID + Name + LayoutCode. Wird zeilenweise mit find() angewendet (ohne DOTALL);
    // die Zeile kann durch Shelf-Beschriftungen davor verunreinigt sein, daher kein ^-Anker.
    // ID bis zu 10 Stellen (= Integer.MAX_VALUE). Alle Zahlengruppen sind in der Laenge begrenzt, Name ist auf 200 Zeichen begrenzt.
    private static final Pattern ITEM_LINE =
            Pattern.compile("(B(\\d{1,3})-P(\\d{1,3}))\\s+(\\d{1,10})\\s+(.{1,200}?)\\s+((\\d{1,9})/(\\d{1,3})/(\\d{1,3})/(\\d{1,3}))\\s*$");

    public List<ImportItem> parsePdf(File pdfFile) throws IOException {
        if (pdfFile == null || !pdfFile.exists()) return List.of();
        if (pdfFile.length() > MAX_PDF_BYTES) {
            throw new PdfInputException("PDF-Datei ist zu gross (maximal 10 MB).");
        }
        byte[] pdfBytes = Files.readAllBytes(pdfFile.toPath());
        return importFromPdf(pdfBytes);
    }

    public List<ImportItem> importFromPdf(byte[] pdfBytes) throws IOException {
        if (pdfBytes != null && pdfBytes.length > MAX_PDF_BYTES) {
            throw new PdfInputException("PDF-Datei ist zu gross (maximal 10 MB).");
        }
        String text = extractText(pdfBytes);
        return parseExtractedText(text);
    }

    public String importFromPdfAsJson(byte[] pdfBytes) throws IOException {
        List<ImportItem> items = importFromPdf(pdfBytes);
        ObjectMapper om = new ObjectMapper().enable(SerializationFeature.INDENT_OUTPUT);
        return om.writeValueAsString(items);
    }

    /**
     * Wenn du direkt wieder Product-Objekte willst:
     * price bleibt null (steht nicht im PDF), aber id/name/layoutCode sind drin.
     */
    public List<Product> importProductsFromPdf(byte[] pdfBytes) throws IOException {
        List<ImportItem> items = importFromPdf(pdfBytes);
        return items.stream()
                .map(it -> new Product(it.id(), it.name(), null, it.layoutCode()))
                .toList();
    }


    // ---------------- Belegplan: detailed parse (add-belegplan-pdf-catalog-import) ----------------

    /** One recognised item line; {@code issueCode}/{@code issueText} are set when a consistency check failed. */
    public record BelegplanItem(int page, int line, String pos, int level, int position, Integer id, String name,
                                String layoutCode, String headerCategory, String headerMeter,
                                String issueCode, String issueText) {}

    public record HeaderInfo(@Schema(required = true) int category, @Schema(required = true) int meter, @Schema(required = true) int page, @Schema(required = true) int itemCount) {}

    public record IgnoredLine(@Schema(required = true) int page, @Schema(required = true) int line, @Schema(required = true) String text) {}

    public record DuplicateLayout(@Schema(required = true) String layoutCode, @Schema(required = true) int count) {}

    public record PriceListIssue(@Schema(required = true) int line, @Schema(required = true) String text) {}

    public record ParseReport(@Schema(required = true) int pages, @Schema(required = true) int textLines,
                              @Schema(required = true) int itemLines, @Schema(required = true) List<HeaderInfo> headers,
                              @Schema(required = true) int unparsedItemLines, @Schema(required = true) List<IgnoredLine> ignored,
                              @Schema(required = true) int itemsOutsideHeader,
                              @Schema(required = true) List<DuplicateLayout> duplicateLayoutCodes,
                              @Schema(required = true) int inconsistentItems,
                              @Schema(required = true) List<PriceListIssue> priceListIssues) {
        public ParseReport withPriceListIssues(List<PriceListIssue> issues) {
            return new ParseReport(pages, textLines, itemLines, headers, unparsedItemLines, ignored, itemsOutsideHeader,
                    duplicateLayoutCodes, inconsistentItems, issues);
        }
    }

    public record BelegplanParseResult(List<BelegplanItem> items, ParseReport report) {}

    /** The file is not a loadable, unencrypted PDF. */
    public static class PdfUnreadableException extends RuntimeException {
        public PdfUnreadableException(String message, Throwable cause) {
            super(message, cause);
        }
    }

    public static final int MAX_IGNORED_LISTED = 200;
    public static final int MAX_IGNORED_TEXT = 80;

    private static final Pattern ITEM_CANDIDATE = Pattern.compile("^B\\d{1,3}-P\\d{1,3}\\b");

    /**
     * Parses a Belegplan PDF into items plus a report of everything that was not turned into an item. Unlike
     * {@link #importFromPdf(byte[])} it keeps several items per layout code and checks every item against its header and
     * position marker. A PDF without text or without item lines is returned as such (empty items, counts in the report);
     * the caller decides how to reject it.
     *
     * @throws PdfInputException      size or page limit
     * @throws PdfUnreadableException not a PDF, damaged or encrypted
     */
    public BelegplanParseResult parseDetailed(byte[] pdfBytes) {
        if (pdfBytes == null || pdfBytes.length == 0) {
            throw new PdfUnreadableException("Leere Datei.", null);
        }
        if (pdfBytes.length > MAX_PDF_BYTES) {
            throw new PdfInputException("PDF-Datei ist zu gross (maximal 10 MB).");
        }
        List<String> pages;
        try {
            pages = runBounded(() -> loadAndExtract(pdfBytes, true), limits);
        } catch (PdfInputException | PdfUnreadableException | PdfBudgetExceededException e) {
            throw e;
        } catch (IOException | RuntimeException e) {
            throw new PdfUnreadableException("PDF konnte nicht gelesen werden.", e);
        }
        return parseDetailedPages(pages);
    }

    BelegplanParseResult parseDetailedPages(List<String> pageTexts) {
        List<BelegplanItem> items = new ArrayList<>();
        List<IgnoredLine> ignored = new ArrayList<>();
        List<int[]> headerData = new ArrayList<>(); // category, meter, page, itemCount
        int textLines = 0;
        int unparsed = 0;
        int outside = 0;
        int inconsistent = 0;
        String curCategory = null;
        String curMeter = null;
        int[] curHeader = null;

        for (int p = 0; p < pageTexts.size(); p++) {
            int page = p + 1;
            String text = pageTexts.get(p) == null ? "" : pageTexts.get(p);
            String[] lines = text.replace("\r", "\n").replaceAll("[ \\t\\f\\u00A0]+", " ").split("\n", -1);
            for (int i = 0; i < lines.length; i++) {
                String line = lines[i].strip();
                if (line.isEmpty()) continue;
                textLines++;
                int lineNo = i + 1;
                Matcher mh = HEADER_ANYWHERE.matcher(line);
                if (mh.find()) {
                    curCategory = String.valueOf(Long.parseLong(mh.group(1)));
                    curMeter = String.valueOf(Long.parseLong(mh.group(2)));
                    curHeader = new int[]{Integer.parseInt(mh.group(1)), Integer.parseInt(mh.group(2)), page, 0};
                    headerData.add(curHeader);
                }
                Matcher mi = ITEM_LINE.matcher(line);
                boolean matched = mi.find();
                String name = matched ? cleanupName(mi.group(5)) : null;
                if (matched && !isGarbageName(name)) {
                    String layoutCode = mi.group(6);
                    int level = Integer.parseInt(mi.group(2));
                    int position = Integer.parseInt(mi.group(3));
                    String issueCode = null;
                    String issueText = null;
                    String where = "Zeile " + lineNo + " (Seite " + page + ")";
                    String codeCategory = String.valueOf(Long.parseLong(mi.group(7)));
                    String codeMeter = String.valueOf(Long.parseLong(mi.group(8)));
                    if (curHeader == null) {
                        issueCode = "BELEGPLAN_NO_HEADER";
                        issueText = where + ": Artikel steht vor der ersten Kopfzeile \"BELEGPLAN: KATEGORIE n - METER m\".";
                        outside++;
                    } else {
                        if (!codeCategory.equals(curCategory) || !codeMeter.equals(curMeter)) {
                            issueCode = "BELEGPLAN_HEADER_MISMATCH";
                            issueText = where + ": Kopfzeile nennt " + curCategory + "/" + curMeter
                                    + ", der Layout-Code nennt " + codeCategory + "/" + codeMeter + ".";
                        } else if (Integer.parseInt(mi.group(9)) != level || Integer.parseInt(mi.group(10)) != position) {
                            issueCode = "BELEGPLAN_POS_MISMATCH";
                            issueText = where + ": Positionsmarke " + mi.group(1) + " (Fach " + level + ", Reihe " + position
                                    + "), der Layout-Code nennt Fach " + Integer.parseInt(mi.group(9)) + ", Reihe "
                                    + Integer.parseInt(mi.group(10)) + ".";
                        }
                        if (issueCode != null) {
                            inconsistent++;
                        }
                        curHeader[3]++;
                    }
                    items.add(new BelegplanItem(page, lineNo, mi.group(1), level, position, parseIdOrNull(mi.group(4)), name,
                            layoutCode, curCategory, curMeter, issueCode, issueText));
                } else if (ITEM_CANDIDATE.matcher(line).find()) {
                    unparsed++;
                    if (ignored.size() < MAX_IGNORED_LISTED) {
                        ignored.add(new IgnoredLine(page, lineNo,
                                line.length() > MAX_IGNORED_TEXT ? line.substring(0, MAX_IGNORED_TEXT) : line));
                    }
                }
            }
        }

        Map<String, Integer> layoutCounts = new LinkedHashMap<>();
        for (BelegplanItem item : items) {
            layoutCounts.merge(item.layoutCode(), 1, Integer::sum);
        }
        List<DuplicateLayout> duplicates = layoutCounts.entrySet().stream()
                .filter(e -> e.getValue() > 1)
                .map(e -> new DuplicateLayout(e.getKey(), e.getValue()))
                .toList();
        List<HeaderInfo> headers = headerData.stream().map(h -> new HeaderInfo(h[0], h[1], h[2], h[3])).toList();
        ParseReport report = new ParseReport(pageTexts.size(), textLines, items.size(), headers, unparsed,
                List.copyOf(ignored), outside, duplicates, inconsistent, List.of());
        return new BelegplanParseResult(List.copyOf(items), report);
    }

    private static Integer parseIdOrNull(String digits) {
        try {
            return Integer.parseInt(digits);
        } catch (NumberFormatException e) {
            return null;
        }
    }

    // ---------------- intern ----------------

    private String extractText(byte[] pdfBytes) throws IOException {
        if (pdfBytes == null || pdfBytes.length == 0) return "";
        List<String> pages = runBounded(() -> loadAndExtract(pdfBytes, false), limits);
        return String.join("", pages);
    }

    /**
     * Loads with a bounded stream cache and extracts the text page by page under the budget. API verified against
     * pdfbox 3.0.1 / pdfbox-io 3.0.1: {@code Loader.loadPDF(byte[], String, InputStream, String,
     * StreamCacheCreateFunction)} and {@code MemoryUsageSetting.setupMixed(long, long).streamCache}.
     */
    private List<String> loadAndExtract(byte[] pdfBytes, boolean rejectEncrypted) throws IOException {
        PdfParseBudget budget = new PdfParseBudget(limits, clock);
        try (PDDocument doc = Loader.loadPDF(pdfBytes, "", null, null,
                MemoryUsageSetting.setupMixed(4L << 20, limits.maxScratchBytes()).streamCache)) {
            if (rejectEncrypted && doc.isEncrypted()) {
                throw new PdfUnreadableException("PDF ist verschluesselt.", null);
            }
            if (doc.getNumberOfPages() > limits.maxPages()) {
                throw new PdfInputException("PDF hat zu viele Seiten (maximal " + limits.maxPages() + ").");
            }
            PdfDecodedSizeGuard.check(doc, limits, budget);
            BudgetedStripper stripper = new BudgetedStripper(budget);
            stripper.setSortByPosition(true);
            stripper.setLineSeparator("\n");
            List<String> pages = new ArrayList<>();
            for (int page = 1; page <= doc.getNumberOfPages(); page++) {
                budget.checkTime();
                stripper.setStartPage(page);
                stripper.setEndPage(page);
                pages.add(stripper.getText(doc));
            }
            return pages;
        } catch (IOException e) {
            if (isScratchExceeded(e)) {
                throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.MEMORY, e);
            }
            throw e;
        } catch (RuntimeException e) {
            if (!(e instanceof PdfBudgetExceededException) && isScratchExceeded(e)) {
                throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.MEMORY, e);
            }
            throw e;
        }
    }

    static boolean isScratchExceeded(Throwable t) {
        String text = SCRATCH_EXCEEDED;
        for (int i = 0; t != null && i < 20; i++, t = t.getCause()) {
            if (t.getMessage() != null && t.getMessage().contains(text)) return true;
        }
        return false;
    }

    private static final class BudgetedStripper extends PDFTextStripper {
        private final PdfParseBudget budget;

        BudgetedStripper(PdfParseBudget budget) throws IOException {
            this.budget = budget;
        }

        private final java.util.ArrayDeque<org.apache.pdfbox.cos.COSBase> formPath = new java.util.ArrayDeque<>();

        /**
         * PDFBox decodes and buffers a form at every nesting level. A form that is already on the current path (cycle)
         * or nesting beyond 16 would multiply the heap, so both are MEMORY. Distinct forms on one path are bounded by
         * the decoded-size guard, which counts each of them once against the page cap.
         */
        @Override
        public void showForm(org.apache.pdfbox.pdmodel.graphics.form.PDFormXObject form) throws IOException {
            org.apache.pdfbox.cos.COSBase key = form.getCOSObject();
            for (org.apache.pdfbox.cos.COSBase onPath : formPath) {
                if (onPath == key) throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.MEMORY);
            }
            if (formPath.size() >= MAX_FORM_NESTING) {
                throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.MEMORY);
            }
            formPath.push(key);
            try {
                super.showForm(form);
            } finally {
                formPath.pop();
            }
        }

        @Override
        protected void processOperator(org.apache.pdfbox.contentstream.operator.Operator operator,
                                       java.util.List<org.apache.pdfbox.cos.COSBase> operands) throws IOException {
            // every "q" clones the whole graphics state; unbalanced saves are a heap bomb that the byte cap cannot bound
            budget.checkTime();
            if (getGraphicsStackSize() > MAX_GRAPHICS_STACK) {
                throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.MEMORY);
            }
            super.processOperator(operator, operands);
        }

        @Override
        protected void startPage(org.apache.pdfbox.pdmodel.PDPage page) throws IOException {
            budget.startPage();
            super.startPage(page);
        }

        /**
         * PDFBox keeps one TextPosition per glyph until the page ends, long before writeString runs, so the text cap
         * has to count here to bound the heap of a page with millions of tiny Tj operators.
         */
        @Override
        protected void processTextPosition(org.apache.pdfbox.text.TextPosition text) {
            budget.addChars(Math.max(1, text.getUnicode() == null ? 0 : text.getUnicode().length()));
            super.processTextPosition(text);
        }

        @Override
        protected void writeString(String text, java.util.List<org.apache.pdfbox.text.TextPosition> textPositions) throws IOException {
            budget.checkTime();
            super.writeString(text, textPositions);
        }
    }

    List<ImportItem> parseExtractedText(String text) {
        if (text == null || text.isBlank()) return List.of();

        String normalized = text
                .replace("\r", "\n")
                .replaceAll("[ \\t\\f\\u00A0]+", " ")
                .replaceAll("\\n{2,}", "\n");

        List<HeaderHit> headers = new ArrayList<>();
        Matcher mh = HEADER_ANYWHERE.matcher(normalized);
        while (mh.find()) {
            headers.add(new HeaderHit(mh.start(), mh.group(1), mh.group(2)));
        }

        // Falls kein Header gefunden wird: trotzdem global parsen
        if (headers.isEmpty()) {
            return dedupByLayout(parseItemsInBlock(normalized, "?", "?"));
        }

        List<ImportItem> out = new ArrayList<>();
        // Zeilen vor dem ersten Header nicht verwerfen (wie der Detail-Parser), Kategorie/Meter "?"
        int firstHeader = headers.get(0).start;
        if (firstHeader > 0) {
            out.addAll(parseItemsInBlock(normalized.substring(0, firstHeader), "?", "?"));
        }
        for (int i = 0; i < headers.size(); i++) {
            HeaderHit h = headers.get(i);
            int start = h.start;
            int end = (i + 1 < headers.size()) ? headers.get(i + 1).start : normalized.length();
            String block = normalized.substring(start, end);

            out.addAll(parseItemsInBlock(block, h.category, h.meter));
        }

        return dedupByLayout(out);
    }

    private List<ImportItem> parseItemsInBlock(String block, String category, String meter) {
        List<ImportItem> items = new ArrayList<>();

        for (String line : block.split("\n")) {
            Matcher mi = ITEM_LINE.matcher(line.strip());
            if (!mi.find()) continue;

            String pos = mi.group(1);
            int level = Integer.parseInt(mi.group(2));
            int position = Integer.parseInt(mi.group(3));

            Integer id;
            try {
                id = Integer.parseInt(mi.group(4));
            } catch (Exception e) {
                id = null;
            }

            String name = cleanupName(mi.group(5));
            String layoutCode = mi.group(6);

            if (isGarbageName(name)) continue;

            items.add(new ImportItem(id, category, meter, pos, level, position, name, layoutCode));
        }

        return items;
    }

    private List<ImportItem> dedupByLayout(List<ImportItem> items) {
        Map<String, ImportItem> map = new LinkedHashMap<>();
        for (ImportItem it : items) {
            if (it.layoutCode() != null && !it.layoutCode().isBlank()) {
                map.putIfAbsent(it.layoutCode(), it);
            }
        }
        return new ArrayList<>(map.values());
    }

    private String cleanupName(String name) {
        if (name == null) return "";
        return name.replace("\n", " ").replaceAll("\\s{2,}", " ").trim();
    }

    private boolean isGarbageName(String name) {
        if (name == null) return true;
        String n = name.trim().toUpperCase(Locale.ROOT);

        return n.isEmpty()
                || n.equals("POS")
                || n.equals("ID")
                || n.equals("ARTIKELNAME")
                || n.equals("CODE")
                || n.equals("VISUALISIERUNG")
                || n.equals("BESTÜCKUNGSLISTE")
                || n.startsWith("ERSTELLT:");
    }

    private record HeaderHit(int start, String category, String meter) {}
}
