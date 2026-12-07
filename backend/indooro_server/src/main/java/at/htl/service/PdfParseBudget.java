package at.htl.service;

import java.util.function.LongSupplier;

/** Deadline and text counters of one parse. Not thread safe: used by the single parse thread. */
final class PdfParseBudget {

    private final LongSupplier clock;
    private final long deadline;
    private final int maxPageChars;
    private final int maxTotalChars;
    private int pageChars;
    private long totalChars;

    PdfParseBudget(PdfParseLimits limits, LongSupplier clock) {
        this.clock = clock;
        this.deadline = clock.getAsLong() + limits.budget().toNanos();
        this.maxPageChars = limits.maxPageChars();
        this.maxTotalChars = limits.maxTotalChars();
    }

    void checkTime() {
        if (clock.getAsLong() >= deadline) {
            throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.TIME);
        }
    }

    void startPage() {
        checkTime();
        pageChars = 0;
    }

    void addChars(int n) {
        checkTime();
        pageChars += n;
        totalChars += n;
        if (pageChars > maxPageChars || totalChars > maxTotalChars) {
            throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.TEXT);
        }
    }
}
