package at.htl.resource.admin;

import at.htl.admin.catalogimport.TestActiveLayouts;
import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.AuditLogService;
import at.htl.admin.service.ErrorLogService;
import at.htl.service.CatalogBulkResult;
import at.htl.service.CatalogStoreResolver;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.OpenSearchService;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;

import java.io.InputStream;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.equalTo;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.when;

/** {@code indooro.catalog.layout-code-validation=off}: the row with an unknown shelf is saved as before. */
@QuarkusTest
@TestProfile(AdminProductBulkLayoutCheckOffTest.OffProfile.class)
class AdminProductBulkLayoutCheckOffTest {

    public static class OffProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of("indooro.catalog.layout-code-validation", "off");
        }
    }

    private static final UUID STORE_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000b2");
    private static final String STORE_CODE = "LAYOUT-OFF-001";

    @InjectMock AdminAccessService access;
    @InjectMock OpenSearchService openSearchService;
    @InjectMock CatalogStoreResolver storeResolver;
    @InjectMock AuditLogService audit;
    @InjectMock ErrorLogService errorLogService;

    @AfterEach
    void clear() {
        TestActiveLayouts.clear();
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void unknownShelfIsSavedWhenValidationIsOff() throws Exception {
        when(storeResolver.require(isNull(), eq(STORE_CODE))).thenReturn(new ResolvedStore(STORE_ID, STORE_CODE));
        try (InputStream in = getClass().getClassLoader().getResourceAsStream("catalog-import/layout-small.json")) {
            TestActiveLayouts.set(STORE_ID, new ObjectMapper().readTree(in));
        }
        when(openSearchService.indexProducts(anyList()))
                .thenReturn(new CatalogBulkResult("All rows indexed", 1, 1, 0, 0,
                        List.of(new CatalogBulkResult.Row(1, "2", "saved", null))));

        given().contentType("application/json").queryParam("storeCode", STORE_CODE)
                .body("[{\"id\":2,\"name\":\"Unbekannt\",\"price\":1.3,\"layoutCode\":\"999/1/1/1\"}]")
                .when().post("/api/admin/products/bulk").then().statusCode(200)
                .body("saved", equalTo(1), "message", containsString("Layout-Code nicht geprüft"));
    }
}
