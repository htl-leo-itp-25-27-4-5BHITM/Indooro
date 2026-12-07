package at.htl.admin.catalogimport;

import at.htl.admin.service.AuditLogService;
import at.htl.admin.service.CurrentAdminUser;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;

import java.util.Map;
import java.util.UUID;

/** Writes session steps as {@code PRODUCT_CATALOG} audit entries of the store. */
@ApplicationScoped
public class AuditLogImportSink implements ImportAuditSink {

    @Inject
    AuditLogService auditLogService;

    @Override
    public void record(CurrentAdminUser actor, UUID storeId, String action, String summary, Map<String, Object> after) {
        auditLogService.logByAdmin(auditLogService.scopeOfStore(storeId), actor, "PRODUCT_CATALOG", storeId, action, summary, null, after);
    }
}
