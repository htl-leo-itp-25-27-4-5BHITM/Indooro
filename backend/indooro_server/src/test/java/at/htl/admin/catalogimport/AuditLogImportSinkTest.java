package at.htl.admin.catalogimport;

import at.htl.admin.service.AuditLogService;
import org.junit.jupiter.api.Test;

import java.util.Map;
import java.util.UUID;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;

/** Session steps are written as PRODUCT_CATALOG audit entries of the store. */
class AuditLogImportSinkTest {

    @Test
    void writesProductCatalogEntryForTheStore() {
        AuditLogService audit = mock(AuditLogService.class);
        AuditLogImportSink sink = new AuditLogImportSink();
        sink.auditLogService = audit;
        UUID store = UUID.randomUUID();
        Map<String, Object> after = Map.of("new", 1);

        sink.record(ImportHarness.ACTOR, store, "IMPORT_SESSION_APPLY", "Import gestartet", after);

        verify(audit).logByAdmin(eq(ImportHarness.ACTOR), eq("PRODUCT_CATALOG"), eq(store), eq("IMPORT_SESSION_APPLY"),
                eq("Import gestartet"), isNull(), eq(after));
    }
}
