package at.htl.admin.service;

import at.htl.admin.dto.OfferDtos.OfferRequest;
import at.htl.admin.dto.OfferDtos.OfferResponse;
import at.htl.admin.service.OfferTestFixtures.FakePersistence;
import at.htl.admin.service.OfferTestFixtures.FakeStores;
import at.htl.admin.service.OfferTestFixtures.RecordingAudit;
import at.htl.model.Product;
import at.htl.service.OpenSearchService;
import at.htl.service.ProductIndexDefinition;
import at.htl.testsupport.TestPorts;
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

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Map;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Offers against a REAL OpenSearch (own index {@code qoffer_products}): the store-scoped lookup of the catalogue
 * adapter, and the story "re-import keeps the id and moves the layout code, the offer follows the product".
 * Storage, store facts and audit are in-memory fakes, so no PostgreSQL is needed. Skipped locally without OpenSearch,
 * fails when {@code CI=true}. Port: {@code STORE_ISOLATION_OPENSEARCH_PORT} (default 9201).
 */
@QuarkusTest
@TestProfile(StoreOffersOpenSearchIntegrationTest.OfferIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class StoreOffersOpenSearchIntegrationTest {

    private static final String INDEX = "qoffer_products";
    private static final UUID STORE_A = UUID.fromString("aaaaaaaa-0000-0000-0000-00000000000a");
    private static final UUID STORE_B = UUID.fromString("bbbbbbbb-0000-0000-0000-00000000000b");

    @Inject
    OpenSearchService openSearch;

    @Inject
    OpenSearchClient client;

    private boolean reachable;
    private StoreOfferService service;

    public static class OfferIndexProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(TestPorts.configuredOpenSearchPort()),
                    "opensearch.index", INDEX,
                    "opensearch.index-prefix", "qoffer_v",
                    "opensearch.alias", "qoffer_live");
        }
    }

    @BeforeAll
    void setUp() throws IOException {
        reachable = isReachable("localhost", TestPorts.configuredOpenSearchPort());
        if (!reachable) {
            return;
        }
        deleteIndex();
        client.indices().create(ProductIndexDefinition.createIndexRequest(INDEX));
        openSearch.indexProduct(product(17, "Vollmilch", "120/1/1/1", "OFFER-A", "K17"));
        openSearch.indexProduct(product(17, "Vollmilch B", "310/1/1/1", "OFFER-B", null));
        openSearch.indexProduct(product(18, "Butter", "120/2/1/1", "OFFER-A", null));

        OpenSearchOfferCatalog catalog = new OpenSearchOfferCatalog();
        catalog.openSearchService = openSearch;
        OfferTestFixtures.FakeStores stores = new FakeStores();
        stores.stores.put(STORE_A, new OfferStoreContext.StoreInfo(STORE_A, "OFFER-A", true, true));
        stores.stores.put(STORE_B, new OfferStoreContext.StoreInfo(STORE_B, "OFFER-B", true, true));
        stores.layouts.put(STORE_A, OfferTestFixtures.layoutOf("s-1", "120/1", "s-2", "130/1", "s-3", "120/2"));
        service = new StoreOfferService(new FakePersistence(), catalog, stores, new RecordingAudit(),
                Clock.fixed(Instant.parse("2026-12-07T09:00:00Z"), ZoneOffset.UTC));
    }

    @BeforeEach
    void requireOpenSearch() {
        if (!reachable && "true".equalsIgnoreCase(System.getenv("CI"))) {
            fail("OpenSearch nicht erreichbar auf localhost:" + TestPorts.configuredOpenSearchPort()
                    + " – in der CI darf StoreOffersOpenSearchIntegrationTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "OpenSearch nicht erreichbar – StoreOffersOpenSearchIntegrationTest uebersprungen");
    }

    @AfterAll
    void tearDown() {
        if (reachable) {
            deleteIndex();
        }
    }

    @Test
    void catalogLookupIsStoreScopedForAnIdThatExistsInTwoStores() throws IOException {
        OpenSearchOfferCatalog catalog = new OpenSearchOfferCatalog();
        catalog.openSearchService = openSearch;
        assertEquals("Vollmilch", catalog.products("OFFER-A", java.util.List.of(17, 18, 999)).get(17).getName());
        assertEquals("Vollmilch B", catalog.products("OFFER-B", java.util.List.of(17, 18)).get(17).getName());
        assertEquals(1, catalog.products("OFFER-B", java.util.List.of(17, 18)).size(), "id 18 exists only in store A");
        assertTrue(catalog.products("OFFER-A", java.util.List.of()).isEmpty());
        assertTrue(catalog.products("UNKNOWN", java.util.List.of(17)).isEmpty());
    }

    @Test
    void offerFollowsTheProductAcrossAReImportThatMovesTheLayoutCode() throws IOException {
        OfferResponse created = service.create(STORE_A,
                new OfferRequest(17, "Wochenangebot", "0.99", "2026-12-07", "2026-12-13", null, true));
        assertEquals("VALID", created.state());
        assertEquals("K17", created.productKey());
        assertEquals("s-1", service.listForMobile(STORE_A).offers().get(0).placement().shelfElementId());

        // Re-import: same id and key, the product now stands at another shelf.
        openSearch.indexProduct(product(17, "Vollmilch", "130/1/1/1", "OFFER-A", "K17"));

        var offers = service.listForMobile(STORE_A).offers();
        assertEquals(1, offers.size());
        assertEquals(17, offers.get(0).productId());
        assertEquals("s-2", offers.get(0).placement().shelfElementId());
        assertEquals(1.79, offers.get(0).regularPrice(), "the regular price is never changed by the offer");
    }

    private static Product product(int id, String name, String layoutCode, String storeCode, String key) {
        Product product = new Product();
        product.setId(id);
        product.setName(name);
        product.setPrice(1.79);
        product.setLayoutCode(layoutCode);
        product.setStoreCode(storeCode);
        product.setProductKey(key);
        return product;
    }

    private void deleteIndex() {
        try {
            if (client.indices().exists(e -> e.index(INDEX)).value()) {
                client.indices().delete(d -> d.index(INDEX));
            }
        } catch (Exception ignored) {
            // nothing to delete
        }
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
