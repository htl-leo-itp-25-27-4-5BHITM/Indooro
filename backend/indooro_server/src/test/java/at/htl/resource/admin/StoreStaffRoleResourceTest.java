package at.htl.resource.admin;

import at.htl.admin.dto.LayoutDtos;
import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.BeaconAdminService;
import at.htl.admin.service.StoreAdminService;
import at.htl.admin.service.StoreLayoutAdminService;
import at.htl.service.LayoutService;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

/** Token-role layer of the store staff roles: viewer reads, editor maintains content, neither manages the store. Services are mocked. */
@QuarkusTest
class StoreStaffRoleResourceTest {

    private static final UUID STORE = UUID.fromString("93939393-9393-9393-9393-939393939393");
    private static final UUID LAYOUT = UUID.fromString("94949494-9494-9494-9494-949494949494");
    private static final UUID BEACON = UUID.fromString("95959595-9595-9595-9595-959595959595");
    private static final String LAYOUT_JSON = "{\"shopName\":\"Test\",\"gridSize\":{\"width\":10,\"height\":10},\"elements\":[]}";
    private static final String SAVE_BODY = "{\"layoutName\":\"Test\",\"changeNote\":\"Test\",\"activate\":false,\"layout\":" + LAYOUT_JSON + "}";
    private static final String STORE_BODY = "{\"storeCode\":\"S-1\",\"name\":\"Test\",\"regionId\":\"" + UUID.randomUUID() + "\"}";
    private static final String BEACON_BODY = "{\"beaconCode\":\"B-1\",\"uuid\":\"11111111-2222-3333-4444-555555555555\",\"major\":1,\"minor\":1}";

    @InjectMock StoreLayoutAdminService layoutService;
    @InjectMock StoreAdminService storeService;
    @InjectMock BeaconAdminService beaconService;
    @InjectMock AdminAccessService access;
    @InjectMock LayoutService mobileLayoutService;

    private static LayoutDtos.StoreLayoutResponse layoutResponse() throws IOException {
        return new LayoutDtos.StoreLayoutResponse(LAYOUT, STORE, 1, "DRAFT", Instant.parse("2026-10-11T00:00:00Z"), null,
                new ObjectMapper().readTree(LAYOUT_JSON));
    }

    private void assertViewerWritesAreDenied() throws IOException {
        given().contentType("application/json").body(SAVE_BODY).post("/api/stores/" + STORE + "/layout/versions").then().statusCode(403);
        given().contentType("application/json").body("{}").post("/api/stores/" + STORE + "/layout/versions/" + LAYOUT + "/activate").then().statusCode(403);
        given().contentType("application/json").body("{}").post("/api/stores/" + STORE + "/layout/versions/" + LAYOUT + "/restore").then().statusCode(403);
        given().contentType("application/json").body(BEACON_BODY).post("/api/beacons").then().statusCode(403);
        given().contentType("application/json").body(BEACON_BODY).put("/api/beacons/" + BEACON).then().statusCode(403);
        given().contentType("application/json").post("/api/beacons/" + BEACON + "/release").then().statusCode(403);
        given().contentType("application/json").body("{\"id\":1,\"name\":\"X\"}").post("/api/admin/products?storeId=" + STORE).then().statusCode(403);
        given().contentType("application/json").delete("/api/admin/products/1?storeId=" + STORE).then().statusCode(403);
        given().contentType("application/json").body("[]").post("/api/admin/products/bulk?storeId=" + STORE).then().statusCode(403);
        given().contentType("application/json").body(STORE_BODY).put("/api/stores/" + STORE).then().statusCode(403);
        given().contentType("application/json").patch("/api/stores/" + STORE + "/archive").then().statusCode(403);
        given().contentType("application/json").patch("/api/beacons/" + BEACON + "/archive").then().statusCode(403);
        verify(layoutService, never()).saveLayoutVersion(any(), any());
        verify(layoutService, never()).activateLayoutVersion(any(), any());
        verifyNoInteractions(storeService);
        verify(beaconService, never()).createBeacon(any());
        verify(beaconService, never()).updateBeacon(any(), any());
        verify(beaconService, never()).archiveBeacon(any());
    }

    @Test
    @TestSecurity(user = "viewer", roles = "store-viewer")
    void viewerReadsLayoutAndBeacons() throws IOException {
        when(layoutService.getCurrentLayout(STORE)).thenReturn(layoutResponse());
        when(layoutService.listLayoutVersions(STORE)).thenReturn(List.of());
        given().get("/api/stores/" + STORE + "/layout/current").then().statusCode(200);
        given().get("/api/stores/" + STORE + "/layout/versions").then().statusCode(200);
        given().get("/api/beacons").then().statusCode(200);
    }

    @Test
    @TestSecurity(user = "viewer", roles = "store-viewer")
    void viewerGetsForbiddenOnEveryWriteWithoutTouchingTheServices() throws IOException {
        assertViewerWritesAreDenied();
    }

    @Test
    @TestSecurity(user = "editor", roles = "store-editor")
    void editorSavesALayout() throws IOException {
        when(layoutService.saveLayoutVersion(eq(STORE), any())).thenReturn(layoutResponse());
        given().contentType("application/json").body(SAVE_BODY).post("/api/stores/" + STORE + "/layout/versions")
                .then().statusCode(201);
        verify(layoutService).saveLayoutVersion(eq(STORE), any());
    }

    @Test
    @TestSecurity(user = "editor", roles = "store-editor")
    void editorCannotManageTheStoreOrCreateBeacons() {
        given().contentType("application/json").body(STORE_BODY).put("/api/stores/" + STORE).then().statusCode(403);
        given().contentType("application/json").patch("/api/stores/" + STORE + "/archive").then().statusCode(403);
        given().contentType("application/json").patch("/api/beacons/" + BEACON + "/archive").then().statusCode(403);
        given().contentType("application/json").body(BEACON_BODY).post("/api/beacons").then().statusCode(403);
        given().contentType("application/json").body("{\"count\":1}").post("/api/beacons/bulk").then().statusCode(403);
        given().contentType("application/json").patch("/api/stores/" + STORE + "/release").then().statusCode(403);
        given().contentType("application/json").patch("/api/stores/" + STORE + "/withdraw").then().statusCode(403);
        given().contentType("application/json").body(STORE_BODY).post("/api/stores").then().statusCode(403);
        verifyNoInteractions(storeService);
        verify(beaconService, never()).archiveBeacon(any());
        verify(beaconService, never()).createBeacon(any());
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void storeManagerKeepsStoreManagementOnTheRoleLayer() {
        given().contentType("application/json").patch("/api/stores/" + STORE + "/archive").then().statusCode(org.hamcrest.Matchers.not(403));
        given().contentType("application/json").patch("/api/beacons/" + BEACON + "/archive").then().statusCode(org.hamcrest.Matchers.not(403));
        verify(storeService).archiveStore(STORE);
        verify(beaconService).archiveBeacon(BEACON);
    }
}
