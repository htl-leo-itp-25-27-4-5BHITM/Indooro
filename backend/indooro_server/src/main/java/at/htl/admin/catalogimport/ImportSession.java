package at.htl.admin.catalogimport;

import java.time.Instant;
import java.util.UUID;

/** Mutable session state as the service sees it; the store implementations map it to rows or entities. */
public class ImportSession {
    public UUID id;
    public UUID storeId;
    public String storeCode;
    public SessionStatus status = SessionStatus.OPEN;
    public String sourceFileName;
    public String sourceSha256;
    public String rowsSha256;
    public String idempotencyKey;
    public UUID layoutVersionId;
    public String baseHash;
    public int baseProductCount;
    public ImportOptions options = ImportOptions.NONE;
    public ImportSummary summary;
    public ApplyRequest applyRequest;
    public ApplyResult applyResult;
    public RollbackResult rollbackResult;
    public String createdByRole;
    public String createdByLabel;
    public Instant createdAt;
    public Instant updatedAt;
    public Instant appliedAt;
    public Instant rolledBackAt;
    public Instant expiresAt;

    public ImportSession copy() {
        ImportSession c = new ImportSession();
        c.id = id;
        c.storeId = storeId;
        c.storeCode = storeCode;
        c.status = status;
        c.sourceFileName = sourceFileName;
        c.sourceSha256 = sourceSha256;
        c.rowsSha256 = rowsSha256;
        c.idempotencyKey = idempotencyKey;
        c.layoutVersionId = layoutVersionId;
        c.baseHash = baseHash;
        c.baseProductCount = baseProductCount;
        c.options = options;
        c.summary = summary;
        c.applyRequest = applyRequest;
        c.applyResult = applyResult;
        c.rollbackResult = rollbackResult;
        c.createdByRole = createdByRole;
        c.createdByLabel = createdByLabel;
        c.createdAt = createdAt;
        c.updatedAt = updatedAt;
        c.appliedAt = appliedAt;
        c.rolledBackAt = rolledBackAt;
        c.expiresAt = expiresAt;
        return c;
    }
}
