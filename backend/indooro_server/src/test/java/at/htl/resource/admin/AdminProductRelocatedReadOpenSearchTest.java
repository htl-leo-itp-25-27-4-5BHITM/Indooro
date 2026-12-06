package at.htl.resource.admin;

import at.htl.admin.service.AdminAccessService;
import at.htl.model.Product;
import at.htl.service.CatalogBulkResult;
import at.htl.service.CatalogStoreResolver;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.OpenSearchService;
import at.htl.service.ProductIndexDefinition;
import at.htl.testsupport.TestPorts;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import io.quarkus.test.security.TestSecurity;
import jakarta.inject.Inject;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.opensearch.client.opensearch.OpenSearchClient;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.equalTo;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.fail;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.when;

/**
 * EP-44 scenario "Relocated product in the admin read" (spec product-catalog-search, requirement "Public product reads
 * show relocated products at their current place"): {@code GET /api/admin/products/12?storeCode=S1} returns the home
 * {@code layoutCode} and the {@code relocatedLayoutCode}, while the public read of the same product shows the target.
 * Real OpenSearch with the repo mapping, own index {@code qadmrl_products}. Skipped locally when OpenSearch is
 * unreachable, fails when {@code CI=true}.
 */
@QuarkusTest
@TestProfile(AdminProductRelocatedReadOpenSearchTest.RelocatedReadIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class AdminProductRelocatedReadOpenSearchTest {

    private static final String INDEX = "qadmrl_products";
    private static final UUID STORE_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000e6");
    private static final String STORE_CODE = "S1-RELOC";
    private static final ResolvedStore STORE = new ResolvedStore(STORE_ID, STORE_CODE);

    public static class RelocatedReadIndexProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(TestPorts.configuredOpenSearchPort()),
                    "opensearch.index", INDEX,
                    "opensearch.index-prefix", "qadmrl_v",
                    "opensearch.alias", "qadmrl_live");
        }
    }

    @Inject OpenSearchService openSearch;
    @Inject OpenSearchClient client;
    @InjectMock AdminAccessService access;
    @InjectMock CatalogStoreResolver storeResolver;

    private boolean reachable;

    @BeforeAll
    void setUp() throws IOException {
        reachable = isReachable(TestPorts.configuredOpenSearchPort());
        if (!reachable) {
            return;
        }
        assertNotEquals("products", INDEX);
        deleteIndex();
        client.indices().create(ProductIndexDefinition.createIndexRequest(INDEX));
    }

    @AfterAll
    void tearDown() {
        if (reachable) {
            deleteIndex();
        }
    }

    @BeforeEach
    void seed() throws IOException {
        if (!reachable && "true".equalsIgnoreCase(System.getenv("CI"))) {
            fail("OpenSearch nicht erreichbar auf localhost:" + TestPorts.configuredOpenSearchPort()
                    + " - in der CI darf AdminProductRelocatedReadOpenSearchTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "OpenSearch nicht erreichbar - AdminProductRelocatedReadOpenSearchTest uebersprungen");
        when(storeResolver.require(isNull(), eq(STORE_CODE))).thenReturn(STORE);
        when(storeResolver.require(any(), eq(STORE_CODE))).thenReturn(STORE);
        client.deleteByQuery(d -> d.index(INDEX).query(q -> q.matchAll(m -> m)).refresh(true));
        Product product = new Product(12, "Vollmilch", 1.19, "310/1/1/1", STORE_ID.toString(), STORE_CODE);
        openSearch.indexProduct(product);
        Map<String, Object> doc = new LinkedHashMap<>();
        doc.put("availability", "RELOCATED");
        doc.put("availabilityReason", null);
        doc.put("relocatedLayoutCode", "520/2/3/1");
        doc.put("availabilityUpdatedAt", Instant.now().toString());
        CatalogBulkResult result = openSearch.updateAvailability(STORE_CODE, List.of(12), List.of(doc));
        assertEquals(1, result.saved(), String.valueOf(result.rows()));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void adminReadReturnsTheStoredHomeShelfAndTheRelocationTarget() {
        given().queryParam("storeCode", STORE_CODE)
                .when().get("/api/admin/products/12")
                .then().statusCode(200)
                .body("id", equalTo(12))
                .body("layoutCode", equalTo("310/1/1/1"))
                .body("relocatedLayoutCode", equalTo("520/2/3/1"))
                .body("availability", equalTo("RELOCATED"));
    }

    @Test
    void publicReadOfTheSameProductShowsTheRelocationTargetAsLayoutCode() {
        given().queryParam("storeCode", STORE_CODE)
                .when().get("/api/products/12")
                .then().statusCode(200)
                .body("layoutCode", equalTo("520/2/3/1"))
                .body("availability", equalTo("RELOCATED"));
    }

    private void deleteIndex() {
        try {
            client.indices().delete(d -> d.index(INDEX).ignoreUnavailable(true));
        } catch (IOException | RuntimeException ignored) {
            // index absent
        }
    }

    private static boolean isReachable(int port) {
        try (Socket socket = new Socket()) {
            socket.connect(new InetSocketAddress("localhost", port), 500);
            return true;
        } catch (IOException e) {
            return false;
        }
    }
}
