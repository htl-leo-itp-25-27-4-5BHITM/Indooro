package at.htl.service;

/** A PDF exceeded the memory, text or time budget of {@link PdfImportService} (or no parser slot was free). */
public class PdfBudgetExceededException extends RuntimeException {

    public enum Reason { TIME, TEXT, MEMORY, BUSY }

    private final Reason reason;

    public PdfBudgetExceededException(Reason reason) {
        this(reason, null);
    }

    public PdfBudgetExceededException(Reason reason, Throwable cause) {
        super("PDF budget exceeded: " + reason, cause);
        this.reason = reason;
    }

    public Reason reason() {
        return reason;
    }
}
