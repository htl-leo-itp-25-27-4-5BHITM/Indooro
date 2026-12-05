package at.htl.admin.catalogimport;

import at.htl.model.Product;

import java.util.UUID;

/** One stored row of a session. {@code postApplyHash} is the hash of the confirmed stored document or {@link CatalogHash#ABSENT}. */
public class ImportRow {
    public UUID sessionId;
    public int rowNo;
    public int sourceLine;
    public Integer productId;
    public ImportAction action;
    public ReasonCode reasonCode;
    public String reasonText;
    public ProductData payload;
    public Product before;
    public ApplyStatus applyStatus = ApplyStatus.PENDING;
    public String applyReason;
    public String postApplyHash;

    public static ImportRow of(UUID sessionId, PlannedRow planned) {
        ImportRow row = new ImportRow();
        row.sessionId = sessionId;
        row.rowNo = planned.rowNo();
        row.sourceLine = planned.sourceLine();
        row.productId = planned.productId();
        row.action = planned.action();
        row.reasonCode = planned.reason() == null ? null : planned.reason().code();
        row.reasonText = planned.reason() == null ? null : planned.reason().text();
        row.payload = planned.payload();
        row.before = planned.before();
        return row;
    }

    public ImportRow copy() {
        ImportRow c = new ImportRow();
        c.sessionId = sessionId;
        c.rowNo = rowNo;
        c.sourceLine = sourceLine;
        c.productId = productId;
        c.action = action;
        c.reasonCode = reasonCode;
        c.reasonText = reasonText;
        c.payload = payload;
        c.before = before;
        c.applyStatus = applyStatus;
        c.applyReason = applyReason;
        c.postApplyHash = postApplyHash;
        return c;
    }
}
