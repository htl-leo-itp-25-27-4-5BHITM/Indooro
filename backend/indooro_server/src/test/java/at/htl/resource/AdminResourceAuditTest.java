package at.htl.resource;

import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.AuditLogService;
import at.htl.admin.service.CurrentAdminUser;
import at.htl.admin.service.AdminRole;
import at.htl.admin.util.AuditEntityIds;
import at.htl.service.OpenSearchService;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;

import static io.restassured.RestAssured.given;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Search index operations write one SEARCH_INDEX audit entry each; an audit failure never changes the response. */
@QuarkusTest
class AdminResourceAuditTest {

    private static final CurrentAdminUser ADMIN = new CurrentAdminUser("sub-1", "admin", null, AdminRole.ADMIN, null);

    @InjectMock OpenSearchService openSearchService;
    @InjectMock AdminAccessService access;
    @InjectMock AuditLogService audit;

    @BeforeEach
    void stubUser() {
        when(access.currentUser()).thenReturn(ADMIN);
    }

    private void verifyEntry(String action) {
        verify(audit).logByAdmin(eq(ADMIN), eq("SEARCH_INDEX"), eq(AuditEntityIds.searchIndex()), eq(action), anyString(),
                isNull(), isNull());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void createIndexIsAudited() throws IOException {
        given().contentType("application/json").body("{}").post("/api/admin/index/create").then().statusCode(200);
        verifyEntry("CREATE");
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void deleteIndexIsAudited() throws IOException {
        given().contentType("application/json").delete("/api/admin/index").then().statusCode(200);
        verifyEntry("DELETE");
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void reindexIsAudited() throws IOException {
        given().contentType("application/json").body("{}").post("/api/admin/index/reindex").then().statusCode(200);
        verifyEntry("REINDEX");
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void activateIsAuditedWithTheIndexName() throws IOException {
        given().contentType("application/json").body("{}").queryParam("index", "products_v2")
                .post("/api/admin/index/activate").then().statusCode(200);
        verify(audit).logByAdmin(eq(ADMIN), eq("SEARCH_INDEX"), eq(AuditEntityIds.searchIndex()), eq("ACTIVATE"),
                org.mockito.ArgumentMatchers.contains("products_v2"), isNull(), isNull());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void failedOperationWritesNoAuditEntry() throws IOException {
        doThrow(new IOException("down")).when(openSearchService).createIndex();

        given().contentType("application/json").body("{}").post("/api/admin/index/create").then().statusCode(503);

        verify(audit, never()).logByAdmin(any(), anyString(), any(), anyString(), anyString(), any(), any());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void auditFailureDoesNotChangeTheResponse() throws IOException {
        doThrow(new RuntimeException("audit store down")).when(audit)
                .logByAdmin(any(), anyString(), any(), anyString(), anyString(), any(), any());

        given().contentType("application/json").body("{}").post("/api/admin/index/create").then().statusCode(200);
        given().contentType("application/json").body("{}").post("/api/admin/index/reindex").then().statusCode(200);
    }
}
