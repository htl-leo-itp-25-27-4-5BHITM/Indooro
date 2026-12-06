package at.htl.service.offline;

import at.htl.model.Product;
import at.htl.service.ProductIndexDefinition;
import at.htl.service.offline.OfflinePackageBuilder.BuiltPart;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import jakarta.inject.Inject;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.Refresh;
import org.opensearch.client.opensearch.core.BulkRequest;
import org.opensearch.client.opensearch.core.BulkResponse;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicLong;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Catalogue part of the offline store package against a REAL OpenSearch with the repo mapping. Own index
 * {@code offpkg_products}; the product index is never touched. Skipped locally when OpenSearch is unreachable,
 * fails when {@code CI=true}. Port from {@code STORE_ISOLATION_OPENSEARCH_PORT} (default 9201; CI sets 9200),
 * the same service container as {@code StoreIsolationOpenSearchIntegrationTest}:
 * <pre>
 * docker run -d --name indooro-iso-os -p 127.0.0.1:9201:9200 -e discovery.type=single-node \
 *   -e plugins.security.disabled=true -e DISABLE_INSTALL_DEMO_CONFIG=true opensearchproject/opensearch:2.9.0
 * sh ./mvnw -B test -Dtest=OfflinePackageOpenSearchIntegrationTest
 * </pre>
 */
@QuarkusTest
@TestProfile(OfflinePackageOpenSearchIntegrationTest.OfflineIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class OfflinePackageOpenSearchIntegrationTest {

    private static final String ENV_PORT = "STORE_ISOLATION_OPENSEARCH_PORT";
    private static final int DEFAULT_PORT = 9201;
    private static final String INDEX = "offpkg_products";
    private static final String STORE_A = "OFFPKG-A";
    private static final String STORE_B = "OFFPKG-B";
    private static final String STORE_BIG = "OFFPKG-BIG";
    private static final UUID STORE_A_ID = UUID.fromString("aaaaaaaa-0000-0000-0000-00000000000a");
    private static final ObjectMapper MAPPER = new ObjectMapper();
    private static final OfflinePackageBuilder BUILDER = new OfflinePackageBuilder(MAPPER);

    @Inject
    OpenSearchClient client;

    @Inject
    StoreCatalogueExcerptReader reader;

    private boolean reachable;

    public static class OfflineIndexProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(configuredPort()),
                    "opensearch.index", INDEX,
                    "opensearch.index-prefix", "offpkg_v",
                    "opensearch.alias", "offpkg_live");
        }
    }

    @BeforeAll
    void setUp() throws IOException {
        reachable = isReachable("localhost", configuredPort());
        if (!reachable) {
            return;
        }
        deleteIndex();
        client.indices().create(ProductIndexDefinition.createIndexRequest(INDEX));

        List<Product> small = new ArrayList<>();
        for (int id = 1; id <= 205; id++) {
            small.add(product(id, "Produkt A " + id, 1.0 + id / 100.0, STORE_A));
        }
        Collections.reverse(small); // indexed in descending order, the part must come back ascending
        for (int id = 1; id <= 40; id++) {
            small.add(product(id, "Produkt B " + id, 2.0, STORE_B));
        }
        for (int id = 1; id <= 5; id++) {
            small.add(product(id, "Global " + id, 3.0, null));
        }
        bulk(small, "s");

        List<Product> big = new ArrayList<>();
        for (int id = 1; id <= 10_001; id++) {
            big.add(product(id, "Synthetic " + id, 0.5, STORE_BIG));
        }
        bulk(big, "big");
    }

    @BeforeEach
    void requireOpenSearch() {
        if (!reachable && isCi()) {
            fail("OpenSearch nicht erreichbar auf localhost:" + configuredPort()
                    + " – in der CI darf OfflinePackageOpenSearchIntegrationTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable,
                "OpenSearch nicht erreichbar – OfflinePackageOpenSearchIntegrationTest übersprungen (localhost:" + configuredPort() + ")");
    }

    @AfterAll
    void tearDown() {
        if (reachable) {
            deleteIndex();
        }
    }

    @Test
    void catalogueHoldsExactlyTheOwnProductsSortedById() throws Exception {
        StoreCatalogueExcerptReader.Excerpt excerpt = reader.read(STORE_A);
        BuiltPart part = BUILDER.catalogue(STORE_A_ID, STORE_A, excerpt.products(), excerpt.truncated());

        JsonNode products = MAPPER.readTree(part.bytes()).get("products");
        assertEquals(205, products.size());
        assertEquals(205, part.count());
        assertFalse(part.truncated());
        for (int i = 0; i < 205; i++) {
            assertEquals(i + 1, products.get(i).get("id").asInt());
            assertTrue(products.get(i).get("name").asText().startsWith("Produkt A "));
        }
    }

    @Test
    void storeWithoutOwnProductsGetsAnEmptyCatalogue() throws Exception {
        StoreCatalogueExcerptReader.Excerpt excerpt = reader.read("OFFPKG-NONE");
        assertTrue(excerpt.products().isEmpty());
        assertFalse(excerpt.truncated());
    }

    @Test
    void oneProductAboveTheLimitIsTruncated() throws Exception {
        StoreCatalogueExcerptReader.Excerpt excerpt = reader.read(STORE_BIG);
        assertTrue(excerpt.truncated());
        assertEquals(10_000, excerpt.products().size());
        assertEquals(1, excerpt.products().get(0).getId());
        assertEquals(10_000, excerpt.products().get(9_999).getId());
    }

    @Test
    void exactlyTheLimitIsNotTruncated() throws Exception {
        client.delete(d -> d.index(INDEX).id("big-10001").refresh(Refresh.True));
        try {
            StoreCatalogueExcerptReader.Excerpt excerpt = reader.read(STORE_BIG);
            assertFalse(excerpt.truncated());
            assertEquals(10_000, excerpt.products().size());
        } finally {
            Product last = product(10_001, "Synthetic 10001", 0.5, STORE_BIG);
            client.index(i -> i.index(INDEX).id("big-10001").document(last).refresh(Refresh.True));
        }
    }

    @Test
    void changedPriceChangesOnlyTheCatalogueVersionAfterTheTimeToLive() throws Exception {
        AtomicLong now = new AtomicLong(0);
        CatalogueExcerptCache cache = new CatalogueExcerptCache(30_000, 20, now::get);
        BuiltPart layout = BUILDER.layout(new at.htl.admin.dto.MobileDtos.MobileLayoutResponse(
                STORE_A_ID, null, "DEFAULT", true, MAPPER.readTree("{}")));
        BuiltPart beacons = BUILDER.beacons(STORE_A_ID, List.of());

        BuiltPart first = cache.get(STORE_A_ID, () -> build());
        String packageBefore = BUILDER.manifest(STORE_A_ID, layout, beacons, first).manifest().packageVersion();

        Product changed = product(7, "Produkt A 7", 9.99, STORE_A);
        client.index(i -> i.index(INDEX).id("s-A-7").document(changed).refresh(Refresh.True));
        try {
            now.addAndGet(29_999);
            assertEquals(first.version(), cache.get(STORE_A_ID, () -> build()).version(), "within the time to live");

            now.addAndGet(1);
            BuiltPart second = cache.get(STORE_A_ID, () -> build());
            assertNotEquals(first.version(), second.version());
            assertEquals(layout.version(), BUILDER.layout(new at.htl.admin.dto.MobileDtos.MobileLayoutResponse(
                    STORE_A_ID, null, "DEFAULT", true, MAPPER.readTree("{}"))).version());
            assertNotEquals(packageBefore, BUILDER.manifest(STORE_A_ID, layout, beacons, second).manifest().packageVersion());
            assertEquals(205, second.count());
        } finally {
            Product original = product(7, "Produkt A 7", 1.07, STORE_A);
            client.index(i -> i.index(INDEX).id("s-A-7").document(original).refresh(Refresh.True));
        }
    }

    private BuiltPart build() {
        StoreCatalogueExcerptReader.Excerpt excerpt = reader.read(STORE_A);
        return BUILDER.catalogue(STORE_A_ID, STORE_A, excerpt.products(), excerpt.truncated());
    }

    /** Document ids are {@code <prefix>-<storeCode or G>-<id>} so a test can rewrite one document. */
    private void bulk(List<Product> products, String prefix) throws IOException {
        for (int from = 0; from < products.size(); from += 2_000) {
            List<Product> chunk = products.subList(from, Math.min(products.size(), from + 2_000));
            BulkRequest.Builder bulk = new BulkRequest.Builder().refresh(Refresh.True);
            for (Product product : chunk) {
                String docId = "big".equals(prefix)
                        ? "big-" + product.getId()
                        : prefix + "-" + (product.getStoreCode() == null ? "G" : product.getStoreCode().substring(STORE_A.length() - 1)) + "-" + product.getId();
                bulk.operations(op -> op.index(i -> i.index(INDEX).id(docId).document(product)));
            }
            BulkResponse response = client.bulk(bulk.build());
            assertFalse(response.errors(), "bulk indexing failed");
        }
    }

    private static Product product(int id, String name, double price, String storeCode) {
        Product product = new Product();
        product.setId(id);
        product.setName(name);
        product.setPrice(price);
        product.setLayoutCode("1/1/1/1");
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
