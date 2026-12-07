package at.htl.resource.admin;

import at.htl.admin.catalogimport.TestActiveLayouts;
import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.AuditLogService;
import at.htl.admin.service.ErrorLogService;
import at.htl.model.Product;
import at.htl.service.CatalogBulkResult;
import at.htl.service.CatalogStoreResolver;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.LegacyDocumentGuard;
import at.htl.service.OpenSearchService;
import at.htl.service.ProductKeyIndex;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import io.restassured.response.ValidatableResponse;
import jakarta.ws.rs.ForbiddenException;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.nullValue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyCollection;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

/** POST /api/admin/products/availability with stubbed OpenSearch, key index and layout. */
@QuarkusTest
class AdminProductAvailabilityResourceTest {

    private static final UUID STORE_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000c1");
    private static final String STORE_CODE = "AVAIL-001";
    private static final ResolvedStore STORE = new ResolvedStore(STORE_ID, STORE_CODE);

    @InjectMock AdminAccessService access;
    @InjectMock OpenSearchService openSearchService;
    @InjectMock ProductKeyIndex productKeyIndex;
    @InjectMock CatalogStoreResolver storeResolver;
    @InjectMock AuditLogService audit;
    @InjectMock LegacyDocumentGuard legacyGuard;
    @InjectMock ErrorLogService errorLogService;

    @BeforeEach
    void stubStore() throws IOException {
        when(storeResolver.require(isNull(), eq(STORE_CODE))).thenReturn(STORE);
        when(openSearchService.getStoreProductsByIds(eq(STORE_CODE), anyCollection())).thenAnswer(invocation -> {
            Map<Integer, Product> found = new java.util.LinkedHashMap<>();
            for (Integer id : (java.util.Collection<Integer>) invocation.getArgument(1)) {
                if (id < 90) {
                    found.put(id, new Product(id, "Produkt " + id, 1.0, "310/1/1/1", STORE_ID.toString(), STORE_CODE));
                }
            }
            return found;
        });
        when(openSearchService.updateAvailability(eq(STORE_CODE), anyList(), anyList())).thenAnswer(invocation -> {
            List<Integer> ids = invocation.getArgument(1);
            List<CatalogBulkResult.Row> rows = new ArrayList<>();
            for (int i = 0; i < ids.size(); i++) {
                rows.add(new CatalogBulkResult.Row(i + 1, String.valueOf(ids.get(i)), "saved", null));
            }
            return CatalogBulkResult.fromRows(rows);
        });
    }

    @AfterEach
    void clear() {
        TestActiveLayouts.clear();
    }

    private ValidatableResponse post(String body) {
        return given().contentType("application/json").body(body).queryParam("storeCode", STORE_CODE)
                .when().post("/api/admin/products/availability").then();
    }

    @SuppressWarnings("unchecked")
    private List<Map<String, Object>> writtenDocs() throws IOException {
        ArgumentCaptor<List<Map<String, Object>>> captor = ArgumentCaptor.forClass(List.class);
        verify(openSearchService).updateAvailability(eq(STORE_CODE), anyList(), captor.capture());
        return captor.getValue();
    }

    private void activeLayout() throws IOException {
        try (InputStream in = getClass().getClassLoader().getResourceAsStream("catalog-import/layout-small.json")) {
            TestActiveLayouts.set(STORE_ID, new ObjectMapper().readTree(in));
        }
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void markOutOfStockWritesOnlyAvailabilityFields() throws IOException {
        post("[{\"id\":12,\"availability\":\"UNAVAILABLE\",\"reason\":\"OUT_OF_STOCK\"}]").statusCode(200)
                .body("saved", equalTo(1), "rows[0].status", equalTo("saved"), "rows[0].id", equalTo("12"));

        Map<String, Object> doc = writtenDocs().get(0);
        org.junit.jupiter.api.Assertions.assertEquals("UNAVAILABLE", doc.get("availability"));
        org.junit.jupiter.api.Assertions.assertEquals("OUT_OF_STOCK", doc.get("availabilityReason"));
        org.junit.jupiter.api.Assertions.assertFalse(doc.containsKey("name"));
        org.junit.jupiter.api.Assertions.assertFalse(doc.containsKey("layoutCode"));
        org.junit.jupiter.api.Assertions.assertFalse(doc.containsKey("price"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void addressByProductKeyUsesTheCanonicalKey() throws IOException {
        when(productKeyIndex.findOwners(eq(STORE_CODE), anyCollection()))
                .thenReturn(Map.of("04006381333931", List.of(12)));

        post("[{\"productKey\":\"4006381333931\",\"availability\":\"UNAVAILABLE\",\"reason\":\"DISCONTINUED\"}]")
                .statusCode(200).body("saved", equalTo(1), "rows[0].id", equalTo("4006381333931"));

        verify(openSearchService).updateAvailability(eq(STORE_CODE), eq(List.of(12)), anyList());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void availableClearsAllFourFields() throws IOException {
        post("[{\"id\":12,\"availability\":\"AVAILABLE\"}]").statusCode(200).body("saved", equalTo(1));

        Map<String, Object> doc = writtenDocs().get(0);
        org.junit.jupiter.api.Assertions.assertEquals(4, doc.size());
        doc.values().forEach(org.junit.jupiter.api.Assertions::assertNull);
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void oneBadRowDoesNotStopTheOthers() throws IOException {
        post("[{\"id\":1,\"availability\":\"UNAVAILABLE\",\"reason\":\"OUT_OF_STOCK\"},"
                + "{\"id\":99,\"availability\":\"UNAVAILABLE\",\"reason\":\"OUT_OF_STOCK\"},"
                + "{\"id\":3,\"availability\":\"AVAILABLE\"}]").statusCode(200)
                .body("saved", equalTo(2), "failed", equalTo(1),
                        "rows[0].status", equalTo("saved"),
                        "rows[1].status", equalTo("failed"), "rows[1].reason", containsString("PRODUCT_NOT_FOUND"),
                        "rows[2].status", equalTo("saved"), "rows[2].row", equalTo(3));
        verify(openSearchService).updateAvailability(eq(STORE_CODE), eq(List.of(1, 3)), anyList());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void everyRowReasonCodeIsReported() throws IOException {
        activeLayout();
        when(productKeyIndex.findOwners(eq(STORE_CODE), anyCollection())).thenReturn(Map.of());
        post("[{\"id\":1,\"productKey\":\"A1\",\"availability\":\"AVAILABLE\"},"
                + "{\"availability\":\"AVAILABLE\"},"
                + "{\"id\":0,\"availability\":\"AVAILABLE\"},"
                + "{\"productKey\":\"has space\",\"availability\":\"AVAILABLE\"},"
                + "{\"productKey\":\"4006381333932\",\"availability\":\"AVAILABLE\"},"
                + "{\"productKey\":\"" + "A".repeat(41) + "\",\"availability\":\"AVAILABLE\"},"
                + "{\"productKey\":\"UNKNOWN-1\",\"availability\":\"AVAILABLE\"},"
                + "{\"id\":2,\"availability\":\"SOLD\"},"
                + "{\"id\":3,\"availability\":\"UNAVAILABLE\"},"
                + "{\"id\":4,\"availability\":\"AVAILABLE\",\"reason\":\"OUT_OF_STOCK\"},"
                + "{\"id\":5,\"availability\":\"RELOCATED\"},"
                + "{\"id\":6,\"availability\":\"UNAVAILABLE\",\"reason\":\"OUT_OF_STOCK\",\"relocatedLayoutCode\":\"520/1/1/1\"},"
                + "{\"id\":7,\"availability\":\"RELOCATED\",\"relocatedLayoutCode\":\"999/9/9/9\"},"
                + "{\"id\":8,\"availability\":\"RELOCATED\",\"relocatedLayoutCode\":\"310/1/1/1\"}]").statusCode(200)
                .body("rows[0].reason", containsString("ADDRESS_INVALID"),
                        "rows[1].reason", containsString("ADDRESS_INVALID"),
                        "rows[2].reason", containsString("ADDRESS_INVALID"),
                        "rows[3].reason", containsString("KEY_INVALID"),
                        "rows[4].reason", containsString("KEY_CHECKDIGIT"),
                        "rows[5].reason", containsString("KEY_TOO_LONG"),
                        "rows[6].reason", containsString("PRODUCT_NOT_FOUND"),
                        "rows[7].reason", containsString("AVAILABILITY_INVALID"),
                        "rows[8].reason", containsString("REASON_REQUIRED"),
                        "rows[9].reason", containsString("REASON_NOT_ALLOWED"),
                        "rows[10].reason", containsString("TARGET_REQUIRED"),
                        "rows[11].reason", containsString("TARGET_NOT_ALLOWED"),
                        "rows[12].reason", containsString("TARGET_INVALID"),
                        "rows[13].reason", containsString("TARGET_SAME_AS_HOME"),
                        "saved", equalTo(0), "failed", equalTo(14));
        verify(openSearchService, never()).updateAvailability(anyString(), anyList(), anyList());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void relocationToAShelfOfTheActiveLayoutIsSaved() throws IOException {
        activeLayout();

        post("[{\"id\":5,\"availability\":\"RELOCATED\",\"relocatedLayoutCode\":\"520/2/3/1\"}]").statusCode(200)
                .body("saved", equalTo(1), "message", org.hamcrest.Matchers.not(containsString("nicht geprüft")));

        Map<String, Object> doc = writtenDocs().get(0);
        org.junit.jupiter.api.Assertions.assertEquals("RELOCATED", doc.get("availability"));
        org.junit.jupiter.api.Assertions.assertEquals("520/2/3/1", doc.get("relocatedLayoutCode"));
        org.junit.jupiter.api.Assertions.assertNotNull(doc.get("availabilityUpdatedAt"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void relocationWithoutActiveLayoutChecksTheFormatAndSaysSo() throws IOException {
        post("[{\"id\":5,\"availability\":\"RELOCATED\",\"relocatedLayoutCode\":\"520/2/3/1\"},"
                + "{\"id\":6,\"availability\":\"RELOCATED\",\"relocatedLayoutCode\":\"abc\"}]").statusCode(200)
                .body("saved", equalTo(1), "rows[1].reason", containsString("TARGET_INVALID"),
                        "message", containsString("Regal nicht geprüft: kein aktives Layout"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void sameProductTwiceFailsBothRows() throws IOException {
        when(productKeyIndex.findOwners(eq(STORE_CODE), anyCollection())).thenReturn(Map.of("A1", List.of(12)));

        post("[{\"id\":12,\"availability\":\"AVAILABLE\"},{\"productKey\":\"a1\",\"availability\":\"AVAILABLE\"},"
                + "{\"id\":13,\"availability\":\"AVAILABLE\"}]").statusCode(200)
                .body("rows[0].reason", containsString("DUPLICATE_ROW"), "rows[1].reason", containsString("DUPLICATE_ROW"),
                        "rows[2].status", equalTo("saved"));
        verify(openSearchService).updateAvailability(eq(STORE_CODE), eq(List.of(13)), anyList());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void requestLimitsAndMissingStoreAreRefused() throws IOException {
        post("[]").statusCode(400).body("code", equalTo("BAD_REQUEST"), "status", equalTo(400),
                "error", equalTo("Produktliste ist erforderlich."),
                "path", equalTo("/api/admin/products/availability"));
        StringBuilder many = new StringBuilder("[");
        for (int i = 1; i <= 501; i++) {
            many.append(i > 1 ? "," : "").append("{\"id\":").append(i).append(",\"availability\":\"AVAILABLE\"}");
        }
        post(many.append("]").toString()).statusCode(400).body("error", containsString("500"),
                "code", equalTo("BAD_REQUEST"), "status", equalTo(400),
                "path", equalTo("/api/admin/products/availability"));
        given().contentType("application/json").body("[{\"id\":1,\"availability\":\"AVAILABLE\"}]")
                .when().post("/api/admin/products/availability").then().statusCode(400)
                .body("code", equalTo("STORE_REQUIRED"), "status", equalTo(400),
                        "error", equalTo(CatalogStoreResolver.MISSING_STORE),
                        "path", equalTo("/api/admin/products/availability"));
        when(storeResolver.require(isNull(), eq("NOPE")))
                .thenThrow(new CatalogStoreResolver.CatalogStoreException(CatalogStoreResolver.UNKNOWN_STORE));
        given().contentType("application/json").body("[{\"id\":1,\"availability\":\"AVAILABLE\"}]")
                .queryParam("storeCode", "NOPE")
                .when().post("/api/admin/products/availability").then().statusCode(400)
                .body("code", equalTo("BAD_REQUEST"), "status", equalTo(400),
                        "path", equalTo("/api/admin/products/availability"));
        verify(openSearchService, never()).updateAvailability(anyString(), anyList(), anyList());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void fiveHundredItemsGiveFiveHundredRows() throws IOException {
        StringBuilder body = new StringBuilder("[");
        for (int i = 1; i <= 500; i++) {
            body.append(i > 1 ? "," : "").append("{\"id\":").append(i < 90 ? i : 1).append(",\"availability\":\"AVAILABLE\"}");
        }
        post(body.append("]").toString()).statusCode(200).body("count", equalTo(500), "rows.size()", equalTo(500));
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void noAccessToTheStoreIsForbiddenAndNothingIsWritten() throws IOException {
        doThrow(new ForbiddenException("Kein Zugriff auf diese Filiale.")).when(access).requireStoreAccess(STORE_ID);

        post("[{\"id\":1,\"availability\":\"AVAILABLE\"}]").statusCode(403);

        verify(openSearchService, never()).updateAvailability(anyString(), anyList(), anyList());
        verifyNoInteractions(audit);
    }

    @Test
    void anonymousIsRejected() {
        post("[{\"id\":1,\"availability\":\"AVAILABLE\"}]").statusCode(401);
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void openSearchDownAnswers503WithUnknownRows() throws IOException {
        when(openSearchService.updateAvailability(eq(STORE_CODE), anyList(), anyList())).thenThrow(new IOException("down"));

        post("[{\"id\":1,\"availability\":\"AVAILABLE\"},{\"id\":99,\"availability\":\"AVAILABLE\"}]").statusCode(503)
                .body("rows[0].status", equalTo("unknown"), "rows[1].status", equalTo("failed"), "saved", equalTo(0),
                        "code", equalTo("SERVICE_UNAVAILABLE"),
                        "correlationId", org.hamcrest.Matchers.notNullValue(),
                        "title", equalTo("Dienst nicht erreichbar"),
                        "instance", equalTo("/api/admin/products/availability"));
        verifyNoInteractions(audit);
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void lookupFailureAnswers503() throws IOException {
        when(openSearchService.getStoreProductsByIds(eq(STORE_CODE), anyCollection())).thenThrow(new IOException("down"));

        post("[{\"id\":1,\"availability\":\"AVAILABLE\"}]").statusCode(503)
                .body("rows[0].status", equalTo("unknown"),
                        "code", equalTo("SERVICE_UNAVAILABLE"),
                        "correlationId", org.hamcrest.Matchers.notNullValue(),
                        "title", equalTo("Dienst nicht erreichbar"),
                        "instance", equalTo("/api/admin/products/availability"));
        verify(openSearchService, never()).updateAvailability(anyString(), anyList(), anyList());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void transportFailureHonoursProblemJsonAccept() throws IOException {
        when(openSearchService.updateAvailability(eq(STORE_CODE), anyList(), anyList())).thenThrow(new IOException("down"));
        String body = "[{\"id\":1,\"availability\":\"AVAILABLE\"}]";

        given().contentType("application/json").accept("application/problem+json").body(body)
                .queryParam("storeCode", STORE_CODE)
                .when().post("/api/admin/products/availability").then()
                .statusCode(503).contentType("application/problem+json");
        post(body).statusCode(503).contentType("application/json");
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void everySavedRowIsAuditedAndAnAuditFailureDoesNotFailTheRow() throws IOException {
        doThrow(new IllegalStateException("audit down")).when(audit)
                .logByAdmin(any(), eq("PRODUCT"), any(), eq("AVAILABILITY"), anyString(), any(), any());

        post("[{\"id\":1,\"availability\":\"UNAVAILABLE\",\"reason\":\"OUT_OF_STOCK\"},{\"id\":2,\"availability\":\"AVAILABLE\"},"
                + "{\"id\":99,\"availability\":\"AVAILABLE\"}]").statusCode(200)
                .body("saved", equalTo(2), "rows[0].status", equalTo("saved"));

        verify(audit, times(2)).logByAdmin(any(), eq("PRODUCT"), any(), eq("AVAILABILITY"), anyString(), any(), any());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void auditEntryCarriesBeforeAndAfter() throws IOException {
        Product before = new Product(1, "Produkt 1", 1.0, "310/1/1/1", STORE_ID.toString(), STORE_CODE);
        before.setAvailability("RELOCATED");
        before.setRelocatedLayoutCode("520/2/3/1");
        when(openSearchService.getStoreProductsByIds(eq(STORE_CODE), anyCollection())).thenReturn(Map.of(1, before));

        post("[{\"id\":1,\"availability\":\"UNAVAILABLE\",\"reason\":\"DISCONTINUED\"}]").statusCode(200);

        ArgumentCaptor<Object> beforeCaptor = ArgumentCaptor.forClass(Object.class);
        ArgumentCaptor<Object> afterCaptor = ArgumentCaptor.forClass(Object.class);
        verify(audit).logByAdmin(any(), eq("PRODUCT"), any(), eq("AVAILABILITY"), anyString(), beforeCaptor.capture(), afterCaptor.capture());
        org.junit.jupiter.api.Assertions.assertEquals("RELOCATED", ((Map<?, ?>) beforeCaptor.getValue()).get("availability"));
        org.junit.jupiter.api.Assertions.assertEquals("UNAVAILABLE", ((Map<?, ?>) afterCaptor.getValue()).get("availability"));
    }
}
