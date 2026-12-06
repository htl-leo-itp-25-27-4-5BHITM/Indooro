package at.htl.admin.catalogimport;

import at.htl.model.Product;
import at.htl.service.CatalogBulkResult;
import at.htl.service.CatalogStoreResolver;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.OpenSearchService;
import at.htl.service.ProductIndexDefinition;
import at.htl.service.StoreWriteLock;
import at.htl.testsupport.TestPorts;
import io.quarkus.test.InjectMock;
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
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * EP-44 scenario "Rollback after an availability change" (spec product-catalog-search, requirement "Whole-document
 * product writes keep availability") against a REAL OpenSearch with the repo mapping: an applied import session changed
 * the price of product 12, product 12 is then marked UNAVAILABLE, the session is rolled back. The price is restored,
 * the product is still UNAVAILABLE and the row is not skipped for having been edited.
 *
 * <p>Own index {@code qrbav_products}. Skipped locally when OpenSearch is unreachable, fails when {@code CI=true}.
 * Port from {@link TestPorts#configuredOpenSearchPort()}.
 */
@QuarkusTest
@TestProfile(CatalogImportRollbackAvailabilityOpenSearchTest.RollbackIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class CatalogImportRollbackAvailabilityOpenSearchTest {

    private static final String INDEX = "qrbav_products";
    private static final UUID STORE_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000e4");
    private static final String STORE_CODE = "ROLLBACK-AVAIL-001";
    private static final ResolvedStore STORE = new ResolvedStore(STORE_ID, STORE_CODE);
    private static final int PRODUCT = 12;

    public static class RollbackIndexProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(TestPorts.configuredOpenSearchPort()),
                    "opensearch.index", INDEX,
                    "opensearch.index-prefix", "qrbav_v",
                    "opensearch.alias", "qrbav_live");
        }
    }

    @Inject OpenSearchCatalogAdapter adapter;
    @Inject OpenSearchService openSearch;
    @Inject OpenSearchClient client;
    @Inject StoreWriteLock lock;
    @InjectMock CatalogStoreResolver storeResolver;

    private boolean reachable;
    private CatalogImportService service;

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
    void reset() throws IOException {
        if (!reachable && "true".equalsIgnoreCase(System.getenv("CI"))) {
            fail("OpenSearch nicht erreichbar auf localhost:" + TestPorts.configuredOpenSearchPort()
                    + " - in der CI darf CatalogImportRollbackAvailabilityOpenSearchTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "OpenSearch nicht erreichbar - CatalogImportRollbackAvailabilityOpenSearchTest uebersprungen");
        org.mockito.Mockito.when(storeResolver.resolveOptional(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any())).thenReturn(STORE);
        client.deleteByQuery(d -> d.index(INDEX).query(q -> q.matchAll(m -> m)).refresh(true));
        ActiveLayoutPort layouts = id -> Optional.of(new ActiveLayoutPort.ActiveLayout(
                UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000e5"), CatalogImportFixtures.layout()));
        service = new CatalogImportService(new InMemoryImportSessionStore(), adapter, adapter, layouts, lock,
                (actor, storeId, action, summary, after) -> { }, Runnable::run, Clock.systemUTC());
    }

    private static List<IncomingRow> rows(double priceOf12) {
        return List.of(
                new IncomingRow(2, "11", "Butter", 1.50, "520/1/1/1", null),
                new IncomingRow(3, String.valueOf(PRODUCT), "Vollmilch", priceOf12, "520/1/2/1", null),
                new IncomingRow(4, "13", "Joghurt", 0.99, "520/1/3/1", null));
    }

    private ImportSession create(List<IncomingRow> rows) {
        return service.create(STORE, new CatalogImportService.CreateRequest("datei.csv", "x", rows, null), null, ImportHarness.ACTOR).session();
    }

    private void apply(ImportSession s) {
        ImportSession fresh = service.get(STORE_ID, s.id);
        service.apply(STORE, s.id, new ApplyRequest(false, false, fresh.summary.changed(), fresh.summary.missing(), false), ImportHarness.ACTOR);
    }

    private Product stored(int id) throws IOException {
        return openSearch.getProductById(id, STORE_ID.toString(), STORE_CODE);
    }

    private static Map<String, Object> availabilityDoc(String availability, String reason) {
        Map<String, Object> doc = new LinkedHashMap<>();
        doc.put("availability", availability);
        doc.put("availabilityReason", reason);
        doc.put("relocatedLayoutCode", null);
        doc.put("availabilityUpdatedAt", Instant.now().toString());
        return doc;
    }

    @Test
    void rollbackRestoresThePriceAndKeepsTheProductUnavailableWithoutSkippingTheRow() throws IOException {
        apply(create(rows(1.19)));
        assertEquals(1.19, stored(PRODUCT).getPrice());

        ImportSession change = create(rows(1.49));
        assertEquals(1, change.summary.changed());
        apply(change);
        assertEquals(SessionStatus.APPLIED, service.get(STORE_ID, change.id).status);
        assertEquals(1.49, stored(PRODUCT).getPrice());

        CatalogBulkResult marked = openSearch.updateAvailability(STORE_CODE, List.of(PRODUCT),
                List.of(availabilityDoc("UNAVAILABLE", "OUT_OF_STOCK")));
        assertEquals(1, marked.saved(), String.valueOf(marked.rows()));

        ImportSession rolled = service.rollback(STORE, change.id, ImportHarness.ACTOR);

        assertEquals(SessionStatus.ROLLED_BACK, rolled.status);
        assertTrue(rolled.rollbackResult.skipped().isEmpty(), "row must not be skipped as edited: " + rolled.rollbackResult.skipped());
        assertEquals(1, rolled.rollbackResult.restored());
        Product after = stored(PRODUCT);
        assertEquals(1.19, after.getPrice(), "price is restored");
        assertEquals("UNAVAILABLE", after.getAvailability());
        assertEquals("OUT_OF_STOCK", after.getAvailabilityReason());
        assertNotNull(after.getAvailabilityUpdatedAt());
    }

    @Test
    void rollbackOfACreatedProductThatWasMarkedUnavailableDeletesItAndDoesNotSkipIt() throws IOException {
        ImportSession created = create(rows(1.19));
        apply(created);
        openSearch.updateAvailability(STORE_CODE, List.of(PRODUCT), List.of(availabilityDoc("UNAVAILABLE", "DISCONTINUED")));

        ImportSession rolled = service.rollback(STORE, created.id, ImportHarness.ACTOR);

        assertTrue(rolled.rollbackResult.skipped().isEmpty(), String.valueOf(rolled.rollbackResult.skipped()));
        assertEquals(3, rolled.rollbackResult.deleted());
        assertEquals(null, stored(PRODUCT));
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
