package at.htl.service;

import at.htl.model.Product;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import jakarta.inject.Inject;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.opensearch.client.opensearch.OpenSearchClient;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Availability against a REAL OpenSearch: additive mapping on an index created without the fields, partial update,
 * carry-over on whole-document writes, shopper reads, upsell query and admin filter.
 *
 * <p>Skipped locally without a reachable OpenSearch, fails when {@code CI=true} (same pattern and port variable
 * {@code STORE_ISOLATION_OPENSEARCH_PORT}, default 9201, as {@link StoreIsolationOpenSearchIntegrationTest}). Own index
 * {@code qavail_products}; the product index {@code products} is never touched.
 */
@QuarkusTest
@TestProfile(ProductAvailabilityOpenSearchTest.AvailabilityIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class ProductAvailabilityOpenSearchTest {

    private static final String ENV_PORT = "STORE_ISOLATION_OPENSEARCH_PORT";
    private static final int DEFAULT_PORT = 9201;
    private static final String INDEX = "qavail_products";
    private static final String S1 = "AVAIL-S1";
    private static final String S2 = "AVAIL-S2";

    @Inject
    OpenSearchService service;

    @Inject
    OpenSearchClient client;

    @ConfigProperty(name = "opensearch.index")
    String indexName;

    private final boolean reachable = isReachable("localhost", configuredPort());

    public static class AvailabilityIndexProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(configuredPort()),
                    "opensearch.index", INDEX,
                    "opensearch.index-prefix", "qavail_v",
                    "opensearch.alias", "qavail_live");
        }
    }

    /** Index as it was before this change: no availability fields in the mapping. */
    @BeforeEach
    void freshIndex() throws IOException {
        if (!reachable && isCi()) {
            fail("OpenSearch nicht erreichbar auf localhost:" + configuredPort()
                    + " – in der CI darf ProductAvailabilityOpenSearchTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "OpenSearch nicht erreichbar – ProductAvailabilityOpenSearchTest übersprungen");
        assertEquals(INDEX, indexName);
        assertNotEquals("products", indexName);
        deleteIndex();
        client.indices().create(c -> c.index(INDEX).mappings(m -> m
                .properties("id", p -> p.integer(i -> i))
                .properties("name", p -> p.text(t -> t))
                .properties("price", p -> p.double_(d -> d))
                .properties("layoutCode", p -> p.keyword(k -> k))
                .properties("storeId", p -> p.keyword(k -> k))
                .properties("storeCode", p -> p.keyword(k -> k))));
        service.ensureProductMappings();
    }

    @AfterAll
    void tearDown() {
        if (reachable) {
            deleteIndex();
        }
    }

    @Test
    void mappingIsAddedToAnIndexCreatedWithoutTheFields() throws IOException {
        var properties = client.indices().getMapping(g -> g.index(INDEX)).result().get(INDEX).mappings().properties();

        assertTrue(properties.get("availability").isKeyword());
        assertTrue(properties.get("availabilityReason").isKeyword());
        assertTrue(properties.get("relocatedLayoutCode").isKeyword());
        assertTrue(properties.get("availabilityUpdatedAt").isDate());
        assertTrue(properties.get("productKey").isKeyword());
        service.ensureProductMappings(); // idempotent
    }

    @Test
    void partialUpdateKeepsNamePriceAndShelfAndAvailableRemovesTheFields() throws IOException {
        service.indexProduct(product(12, "Vollmilch", "310/1/1/1", S1));

        CatalogBulkResult result = service.updateAvailability(S1, List.of(12), List.of(doc("RELOCATED", null, "520/2/3/1")));

        assertEquals(1, result.saved(), String.valueOf(result.rows()));
        Product stored = service.getProductById(12, null, S1);
        assertEquals("Vollmilch", stored.getName());
        assertEquals(1.79, stored.getPrice());
        assertEquals("310/1/1/1", stored.getLayoutCode());
        assertEquals("RELOCATED", stored.getAvailability());
        assertEquals("520/2/3/1", stored.getRelocatedLayoutCode());
        assertNotNull(stored.getAvailabilityUpdatedAt());

        service.updateAvailability(S1, List.of(12), List.of(doc(null, null, null)));

        Product cleared = service.getProductById(12, null, S1);
        assertNull(cleared.getAvailability());
        assertNull(cleared.getRelocatedLayoutCode());
        assertNull(cleared.getAvailabilityUpdatedAt());
        assertEquals("310/1/1/1", cleared.getLayoutCode());
        // a cleared product answers like a product that was never touched: no availability key in the JSON
        assertFalse(new com.fasterxml.jackson.databind.ObjectMapper().valueToTree(cleared).has("availability"));
        assertEquals(0, service.searchAdminProductsPage("", 0, 20, "id", null, "UNAVAILABLE", null, S1).totalElements());
        assertEquals(0, service.searchAdminProductsPage("", 0, 20, "id", null, "RELOCATED", null, S1).totalElements());
        assertEquals(1, service.searchAdminProductsPage("", 0, 20, "id", null, "AVAILABLE", null, S1).totalElements());
    }

    @Test
    void updateOfAMissingProductIsAFailedRow() throws IOException {
        CatalogBulkResult result = service.updateAvailability(S1, List.of(404), List.of(doc("UNAVAILABLE", "OUT_OF_STOCK", null)));

        assertEquals(1, result.failed());
    }

    @Test
    void wholeDocumentWritesKeepAvailabilityAndIgnoreRequestValues() throws IOException {
        service.indexProduct(product(12, "Vollmilch", "310/1/1/1", S1));
        service.indexProduct(product(13, "Butter", "310/1/1/2", S1));
        service.updateAvailability(S1, List.of(12), List.of(doc("UNAVAILABLE", "OUT_OF_STOCK", null)));

        Product upsert = product(12, "Vollmilch 1L", "310/1/1/1", S1);
        upsert.setPrice(1.99);
        upsert.setAvailability("RELOCATED");
        upsert.setRelocatedLayoutCode("999/9/9/9");
        service.indexProduct(upsert);
        Product tryToSet = product(13, "Butter 250g", "310/1/1/2", S1);
        tryToSet.setAvailability("UNAVAILABLE");
        Product bulk = product(12, "Vollmilch 1L Bio", "310/1/1/1", S1);
        CatalogBulkResult result = service.indexProducts(List.of(tryToSet, bulk));

        assertEquals(2, result.saved());
        Product milk = service.getProductById(12, null, S1);
        assertEquals("Vollmilch 1L Bio", milk.getName());
        assertEquals("UNAVAILABLE", milk.getAvailability());
        assertEquals("OUT_OF_STOCK", milk.getAvailabilityReason());
        assertNull(milk.getRelocatedLayoutCode());
        Product butter = service.getProductById(13, null, S1);
        assertEquals("Butter 250g", butter.getName());
        assertNull(butter.getAvailability());
    }

    @Test
    void reimportThatMovesTheHomeShelfKeepsTheRelocation() throws IOException {
        service.indexProduct(product(12, "Vollmilch", "310/1/1/1", S1));
        service.updateAvailability(S1, List.of(12), List.of(doc("RELOCATED", null, "520/2/3/1")));

        service.indexProducts(List.of(product(12, "Vollmilch", "310/2/1/1", S1)));

        Product stored = service.getProductById(12, null, S1);
        assertEquals("310/2/1/1", stored.getLayoutCode());
        assertEquals("RELOCATED", stored.getAvailability());
        assertEquals("520/2/3/1", stored.getRelocatedLayoutCode());
        assertEquals("520/2/3/1", ProductAvailability.shopperView(stored).getLayoutCode());
    }

    @Test
    void twoStoresWithTheSameProductIdAreIndependent() throws IOException {
        service.indexProduct(product(1, "Milch", "310/1/1/1", S1));
        service.indexProduct(product(1, "Milch", "310/1/1/1", S2));

        service.updateAvailability(S1, List.of(1), List.of(doc("UNAVAILABLE", "DISCONTINUED", null)));
        service.indexProduct(product(1, "Milch neu", "310/1/1/1", S2));

        assertEquals("UNAVAILABLE", service.getProductById(1, null, S1).getAvailability());
        assertNull(service.getProductById(1, null, S2).getAvailability());
        assertEquals("Milch neu", service.getProductById(1, null, S2).getName());
    }

    @Test
    void upsellQueryExcludesUnavailableButKeepsRelocatedProducts() throws IOException {
        service.indexProduct(product(1, "Milch", "520/1/1/1", S1));
        service.indexProduct(product(2, "Joghurt", "520/1/1/2", S1));
        service.indexProduct(product(3, "Butter", "520/1/1/3", S1));
        service.updateAvailability(S1, List.of(2, 3),
                List.of(doc("UNAVAILABLE", "OUT_OF_STOCK", null), doc("RELOCATED", null, "525/1/1/1")));

        List<Integer> ids = service.findUpsellCandidates(50, null, S1, List.of("520"), List.of()).stream()
                .map(Product::getId).sorted().collect(Collectors.toList());

        assertEquals(List.of(1, 3), ids);
    }

    @Test
    void adminFilterTotalsAndShopperByIds() throws IOException {
        for (int id = 1; id <= 6; id++) {
            service.indexProduct(product(id, "Produkt " + id, "310/1/1/" + id, S1));
        }
        service.updateAvailability(S1, List.of(1, 2, 3, 4),
                List.of(doc("UNAVAILABLE", "OUT_OF_STOCK", null), doc("UNAVAILABLE", "DISCONTINUED", null),
                        doc("UNAVAILABLE", "OUT_OF_STOCK", null), doc("RELOCATED", null, "520/2/3/1")));

        assertEquals(3, service.searchAdminProductsPage("", 0, 20, "id", null, "UNAVAILABLE", null, S1).totalElements());
        assertEquals(1, service.searchAdminProductsPage("", 0, 20, "id", null, "RELOCATED", null, S1).totalElements());
        assertEquals(2, service.searchAdminProductsPage("", 0, 20, "id", null, "AVAILABLE", null, S1).totalElements());
        assertEquals(6, service.searchAdminProductsPage("", 0, 20, "id", null, null, null, S1).totalElements());

        List<Product> byIds = service.getProductsByIdsInStore(List.of(4, 5, 99), null, S1);
        assertEquals(List.of(4, 5), byIds.stream().map(Product::getId).toList());
        assertEquals("520/2/3/1", ProductAvailability.shopperView(byIds.get(0)).getLayoutCode());
        assertTrue(service.getProductsByIdsInStore(List.of(4), null, S2).isEmpty());
        assertTrue(service.getProductsByIdsInStore(List.of(4), null, null).isEmpty(), "fail-closed without a store");
    }

    private static Map<String, Object> doc(String availability, String reason, String target) {
        java.util.LinkedHashMap<String, Object> doc = new java.util.LinkedHashMap<>();
        doc.put("availability", availability);
        doc.put("availabilityReason", reason);
        doc.put("relocatedLayoutCode", target);
        doc.put("availabilityUpdatedAt", availability == null ? null : java.time.Instant.now().toString());
        return doc;
    }

    private static Product product(int id, String name, String layoutCode, String storeCode) {
        Product product = new Product();
        product.setId(id);
        product.setName(name);
        product.setPrice(1.79);
        product.setLayoutCode(layoutCode);
        product.setStoreCode(storeCode);
        return product;
    }

    private void deleteIndex() {
        try {
            if (client.indices().exists(e -> e.index(INDEX)).value()) {
                client.indices().delete(d -> d.index(INDEX));
            }
        } catch (Exception ignored) {
            // Nothing to delete or OpenSearch not reachable.
        }
    }

    private static boolean isCi() {
        return "true".equalsIgnoreCase(System.getenv("CI"));
    }

    private static int configuredPort() {
        String raw = System.getenv(ENV_PORT);
        if (raw == null || raw.isBlank()) raw = System.getProperty(ENV_PORT);
        return (raw == null || raw.isBlank()) ? DEFAULT_PORT : Integer.parseInt(raw.trim());
    }

    private static boolean isReachable(String host, int port) {
        try (Socket socket = new Socket()) {
            socket.connect(new InetSocketAddress(host, port), 500);
            return true;
        } catch (IOException e) {
            return false;
        }
    }
}
