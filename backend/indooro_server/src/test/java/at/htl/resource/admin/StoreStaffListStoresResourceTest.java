package at.htl.resource.admin;

import at.htl.admin.entity.RecordStatus;
import at.htl.admin.entity.RegionEntity;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.entity.UserAccessAssignmentEntity;
import at.htl.admin.repository.BeaconAssignmentRepository;
import at.htl.admin.repository.LayoutVersionRepository;
import at.htl.admin.repository.StoreRepository;
import at.htl.admin.repository.UserAccessAssignmentRepository;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.containsInAnyOrder;
import static org.hamcrest.Matchers.equalTo;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyMap;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;

/**
 * Scenario "Viewer lists stores" (add-store-staff-roles) at REST level: {@code GET /api/stores} with a store-viewer or
 * store-editor token returns only the assigned store, an admin sees both. Resource, {@code StoreAdminService} and
 * {@code AdminAccessService} are real; only the repositories are mocked. The store repository answers like the
 * database: it honours the {@code s.id = :storeId} predicate of the generated query, so a resource or service that
 * skips the scope cut returns both stores and fails.
 */
@QuarkusTest
class StoreStaffListStoresResourceTest {

    private static final UUID STORE_A = UUID.fromString("a1a1a1a1-a1a1-a1a1-a1a1-a1a1a1a1a1a1");
    private static final UUID STORE_B = UUID.fromString("b2b2b2b2-b2b2-b2b2-b2b2-b2b2b2b2b2b2");
    private static final UUID REGION = UUID.fromString("c3c3c3c3-c3c3-c3c3-c3c3-c3c3c3c3c3c3");

    @InjectMock UserAccessAssignmentRepository assignments;
    @InjectMock StoreRepository stores;
    @InjectMock BeaconAssignmentRepository beaconAssignments;
    @InjectMock LayoutVersionRepository layoutVersions;

    private StoreEntity storeA;
    private StoreEntity storeB;
    private RegionEntity region;

    private StoreEntity store(UUID id, String code) {
        StoreEntity s = new StoreEntity();
        s.id = id;
        s.storeCode = code;
        s.name = "Store " + code;
        s.region = region;
        s.status = RecordStatus.ACTIVE;
        return s;
    }

    @BeforeEach
    void twoStoresInTheDatabase() {
        region = new RegionEntity();
        region.id = REGION;
        region.name = "Region";
        region.code = "R";
        storeA = store(STORE_A, "S-A");
        storeB = store(STORE_B, "S-B");

        when(stores.listPageIds(anyString(), anyMap(), anyString(), anyInt(), anyInt())).thenAnswer(call -> {
            String where = call.getArgument(0);
            Map<String, Object> params = call.getArgument(1);
            return List.of(storeA, storeB).stream()
                    .filter(s -> !where.contains("s.id = :storeId") || s.id.equals(params.get("storeId")))
                    .map(s -> s.id).toList();
        });
        when(stores.countWhere(anyString(), anyMap())).thenAnswer(call ->
                ((String) call.getArgument(0)).contains("s.id = :storeId") ? 1L : 2L);
        when(stores.listWithRegionByIds(any())).thenAnswer(call -> {
            Collection<UUID> ids = call.getArgument(0);
            return List.of(storeA, storeB).stream().filter(s -> ids.contains(s.id)).toList();
        });
    }

    private void assignment(String subject, String role, StoreEntity store) {
        UserAccessAssignmentEntity a = new UserAccessAssignmentEntity();
        a.keycloakSubject = subject;
        a.username = subject;
        a.role = role;
        a.store = store;
        a.region = store == null ? null : region;
        when(assignments.findActiveBySubject(subject)).thenReturn(Optional.of(a));
    }

    @Test
    @TestSecurity(user = "list-viewer", roles = "store-viewer")
    void viewerListsOnlyTheAssignedStore() {
        assignment("list-viewer", "store-viewer", storeA);
        given().get("/api/stores").then().statusCode(200)
                .body("content.storeCode", contains("S-A"), "content.id", contains(STORE_A.toString()),
                        "totalElements", equalTo(1));
    }

    @Test
    @TestSecurity(user = "list-editor", roles = "store-editor")
    void editorListsOnlyTheAssignedStore() {
        assignment("list-editor", "store-editor", storeB);
        given().get("/api/stores").then().statusCode(200)
                .body("content.storeCode", contains("S-B"), "content.id", contains(STORE_B.toString()),
                        "totalElements", equalTo(1));
    }

    @Test
    @TestSecurity(user = "list-admin", roles = "admin")
    void adminControlListsBothStores() {
        assignment("list-admin", "admin", null);
        given().get("/api/stores").then().statusCode(200)
                .body("content.storeCode", containsInAnyOrder("S-A", "S-B"), "totalElements", equalTo(2));
    }
}
