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
import io.quarkus.test.security.TestSecurity;
import io.restassured.response.ValidatableResponse;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.equalTo;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.argThat;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Layout code validation of POST /api/admin/products/bulk against the ACTIVE layout (default: enforce). */
@QuarkusTest
class AdminProductBulkLayoutCheckTest {

    private static final UUID STORE_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000b1");
    private static final String STORE_CODE = "LAYOUT-CHECK-001";
    private static final ResolvedStore STORE = new ResolvedStore(STORE_ID, STORE_CODE);
    private static final String BODY = "[{\"id\":1,\"name\":\"Milch\",\"price\":1.2,\"layoutCode\":\"520/1/1/1\"},"
            + "{\"id\":2,\"name\":\"Unbekannt\",\"price\":1.3,\"layoutCode\":\"999/1/1/1\"},"
            + "{\"id\":3,\"name\":\"Kaputt\",\"price\":1.3,\"layoutCode\":\"abc\"},"
            + "{\"id\":4,\"name\":\"Fach\",\"price\":1.3,\"layoutCode\":\"520/1/0/1\"},"
            + "{\"id\":5,\"name\":\"Reihe\",\"price\":1.3,\"layoutCode\":\"520/1/1/0\"}]";

    @InjectMock AdminAccessService access;
    @InjectMock OpenSearchService openSearchService;
    @InjectMock CatalogStoreResolver storeResolver;
    @InjectMock AuditLogService audit;
    @InjectMock ErrorLogService errorLogService;

    @AfterEach
    void clear() {
        TestActiveLayouts.clear();
    }

    private ValidatableResponse post(String body) {
        return given().contentType("application/json").body(body).queryParam("storeCode", STORE_CODE)
                .when().post("/api/admin/products/bulk").then();
    }

    private static CatalogBulkResult saved(int count) {
        List<CatalogBulkResult.Row> rows = new ArrayList<>();
        for (int i = 1; i <= count; i++) {
            rows.add(new CatalogBulkResult.Row(i, String.valueOf(i), "saved", null));
        }
        return new CatalogBulkResult("All rows indexed", count, count, 0, 0, rows);
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void unknownShelfAndBadCodesFailWhileOthersAreSaved() throws IOException {
        when(storeResolver.require(isNull(), eq(STORE_CODE))).thenReturn(STORE);
        try (InputStream in = getClass().getClassLoader().getResourceAsStream("catalog-import/layout-small.json")) {
            TestActiveLayouts.set(STORE_ID, new ObjectMapper().readTree(in));
        }
        when(openSearchService.indexProducts(anyList())).thenReturn(saved(1));

        post(BODY).statusCode(200)
                .body("saved", equalTo(1), "failed", equalTo(4),
                        "rows[0].status", equalTo("saved"),
                        "rows[1].status", equalTo("failed"), "rows[1].reason", containsString("SHELF_NOT_FOUND"),
                        "rows[2].reason", containsString("LAYOUT_CODE_FORMAT"),
                        "rows[3].reason", containsString("FACH_OUT_OF_RANGE"),
                        "rows[4].reason", containsString("REIHE_OUT_OF_RANGE"));
        verify(openSearchService).indexProducts(argThat(list -> list.size() == 1 && list.get(0).getId() == 1));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void withoutActiveLayoutNothingIsCheckedAndTheMessageSaysSo() throws IOException {
        when(storeResolver.require(isNull(), eq(STORE_CODE))).thenReturn(STORE);
        when(openSearchService.indexProducts(anyList())).thenReturn(saved(5));

        post(BODY).statusCode(200)
                .body("saved", equalTo(5), "message", containsString("Layout-Code nicht geprüft: kein aktives Layout"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void allRowsRejectedWritesNothing() throws IOException {
        when(storeResolver.require(isNull(), eq(STORE_CODE))).thenReturn(STORE);
        try (InputStream in = getClass().getClassLoader().getResourceAsStream("catalog-import/layout-small.json")) {
            TestActiveLayouts.set(STORE_ID, new ObjectMapper().readTree(in));
        }
        post("[{\"id\":2,\"name\":\"Unbekannt\",\"price\":1.3,\"layoutCode\":\"999/1/1/1\"}]")
                .statusCode(200).body("saved", equalTo(0), "failed", equalTo(1));
        verify(openSearchService, never()).indexProducts(anyList());
    }
}
