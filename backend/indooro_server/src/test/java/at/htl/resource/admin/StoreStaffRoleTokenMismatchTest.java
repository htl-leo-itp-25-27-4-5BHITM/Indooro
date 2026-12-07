package at.htl.resource.admin;

import at.htl.admin.entity.RegionEntity;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.entity.UserAccessAssignmentEntity;
import at.htl.admin.repository.UserAccessAssignmentRepository;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.Optional;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.equalTo;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Scenario "Role in token differs from assignment" (add-store-staff-roles): an active {@code store-viewer}
 * assignment and a token that carries only the realm role {@code store-editor} is rejected with 403 on the
 * protected admin API. AdminAccessService and the data services are real; only the assignment lookup is mocked, so a 403 comes
 * from the role comparison before any data is read.
 */
@QuarkusTest
class StoreStaffRoleTokenMismatchTest {

    private static final String SUBJECT = "mismatch-user";
    private static final UUID STORE = UUID.fromString("96969696-9696-9696-9696-969696969696");
    private static final UUID REGION = UUID.fromString("97979797-9797-9797-9797-979797979797");

    @InjectMock UserAccessAssignmentRepository assignments;

    @BeforeEach
    void activeViewerAssignment() {
        RegionEntity region = new RegionEntity();
        region.id = REGION;
        region.name = "Region A";
        StoreEntity store = new StoreEntity();
        store.id = STORE;
        store.name = "Store A";
        store.region = region;
        UserAccessAssignmentEntity assignment = new UserAccessAssignmentEntity();
        assignment.keycloakSubject = SUBJECT;
        assignment.username = SUBJECT;
        assignment.role = "store-viewer";
        assignment.store = store;
        when(assignments.findActiveBySubject(SUBJECT)).thenReturn(Optional.of(assignment));
    }

    @Test
    @TestSecurity(user = SUBJECT, roles = "store-editor")
    void tokenWithOnlyTheEditorRoleIsForbiddenOnProtectedAdminApis() {
        given().get("/api/admin/me").then().statusCode(403);
        given().get("/api/stores").then().statusCode(403);
        given().get("/api/stores/" + STORE + "/layout/current").then().statusCode(403);
        given().get("/api/beacons").then().statusCode(403);
        given().contentType("application/json")
                .body("{\"layoutName\":\"T\",\"changeNote\":\"T\",\"activate\":false,\"layout\":{\"shopName\":\"T\",\"gridSize\":{\"width\":10,\"height\":10},\"elements\":[]}}")
                .post("/api/stores/" + STORE + "/layout/versions").then().statusCode(403);

        verify(assignments, org.mockito.Mockito.atLeastOnce()).findActiveBySubject(SUBJECT);
    }

    @Test
    @TestSecurity(user = SUBJECT, roles = "store-viewer")
    void sameAssignmentWithTheMatchingTokenRoleIsAccepted() {
        given().get("/api/admin/me").then().statusCode(200).body("role", equalTo("store-viewer"));
    }
}
