package at.htl.resource.admin;

import at.htl.admin.dto.AuditEventDtos;
import at.htl.admin.service.AuditEventService;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.equalTo;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@QuarkusTest
class AuditEventResourceRoleTest {

    private static final UUID ID = UUID.fromString("91919191-9191-9191-9191-919191919191");
    private static final UUID STORE = UUID.fromString("92929292-9292-9292-9292-929292929292");
    private static final String LIST = "/api/admin/audit-events";

    @InjectMock AuditEventService service;

    private void stub() {
        AuditEventDtos.AuditEvent event = new AuditEventDtos.AuditEvent(ID, Instant.parse("2026-12-06T10:00:00Z"),
                "STORE", STORE, "UPDATE", "Filiale aktualisiert", "admin", "erik", STORE, null);
        when(service.list(any(), any(), any(), any(), any(), any(), any(), any(), any()))
                .thenReturn(new AuditEventDtos.AuditEventPage(List.of(event), null));
        when(service.get(ID)).thenReturn(new AuditEventDtos.AuditEventDetail(ID, event.createdAt(), "STORE", STORE,
                "UPDATE", "Filiale aktualisiert", "admin", "erik", null, STORE, null, null, null, false, false));
    }

    private void assertReachable() {
        stub();
        given().get(LIST).then().statusCode(200).body("entries[0].id", equalTo(ID.toString()));
        given().get(LIST + "/" + ID).then().statusCode(200).body("action", equalTo("UPDATE"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void adminReachesListAndDetail() {
        assertReachable();
    }

    @Test
    @TestSecurity(user = "region", roles = "region-manager")
    void regionManagerReachesListAndDetail() {
        assertReachable();
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void storeManagerReachesListAndDetail() {
        assertReachable();
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void queryParametersReachTheService() {
        stub();
        given().queryParam("storeId", STORE).queryParam("entityType", "BEACON").queryParam("limit", 5)
                .queryParam("cursor", "abc").get(LIST).then().statusCode(200);
        verify(service).list(eq(STORE), isNull(), eq("BEACON"), isNull(), isNull(), isNull(), isNull(), eq(5), eq("abc"));
    }

    @Test
    void anonymousGets401() {
        given().get(LIST).then().statusCode(401);
        given().get(LIST + "/" + ID).then().statusCode(401);
        verifyNoInteractions(service);
    }

    @Test
    @TestSecurity(user = "other", roles = "customer")
    void unknownRoleGets403WithoutCallingTheService() {
        given().get(LIST).then().statusCode(403);
        given().get(LIST + "/" + ID).then().statusCode(403);
        verifyNoInteractions(service);
    }
}
