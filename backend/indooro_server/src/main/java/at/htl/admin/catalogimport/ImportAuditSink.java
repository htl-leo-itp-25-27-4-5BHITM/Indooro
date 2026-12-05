package at.htl.admin.catalogimport;

import at.htl.admin.service.CurrentAdminUser;

import java.util.Map;
import java.util.UUID;

/** Audit entries of session steps (entity type PRODUCT_CATALOG). Failures must never change the response. */
public interface ImportAuditSink {
    void record(CurrentAdminUser actor, UUID storeId, String action, String summary, Map<String, Object> after);
}
