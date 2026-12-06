package at.htl.admin.catalogimport;

import at.htl.admin.catalogimport.belegplan.BelegplanImportService;
import at.htl.admin.catalogimport.belegplan.InMemoryBelegplanReportStore;
import at.htl.model.Product;
import at.htl.service.BelegplanFixtures;
import at.htl.service.PdfImportService;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.ProductIndexDefinition;
import at.htl.service.StoreWriteLock;
import io.quarkus.test.InjectMock;
import at.htl.service.CatalogStoreResolver;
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
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Belegplan import against a REAL OpenSearch with the repo mapping: 40 synthetic products twice (second run writes
 * nothing), a scoped session leaves other categories untouched, rollback restores the identical catalogue hash.
 * Own index {@code qbel_products}; the product index is never touched.
 * Skipped locally when OpenSearch is unreachable, fails when {@code CI=true}. Port from
 * {@code STORE_ISOLATION_OPENSEARCH_PORT} (the CI service container, default 9200 here).
 */
@QuarkusTest
@TestProfile(BelegplanImportOpenSearchTest.ImportIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class BelegplanImportOpenSearchTest {

    private static final String ENV_PORT = "STORE_ISOLATION_OPENSEARCH_PORT";
    private static final String INDEX = "qbel_products";
    private static final UUID STORE_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000d1");
    private static final String STORE_CODE = "BELEG-OS-001";
    private static final ResolvedStore STORE = new ResolvedStore(STORE_ID, STORE_CODE);

    public static class ImportIndexProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(configuredPort()),
                    "opensearch.index", INDEX,
                    "opensearch.index-prefix", "qbel_v",
                    "opensearch.alias", "qbel_live");
        }
    }

    @Inject OpenSearchCatalogAdapter adapter;
    @Inject OpenSearchClient client;
    @Inject StoreWriteLock lock;
    // the store row lives in PostgreSQL in production; ProductBulkService resolves it by id and code
    @InjectMock CatalogStoreResolver storeResolver;

    private static final com.fasterxml.jackson.databind.JsonNode LAYOUT = layout();

    private static com.fasterxml.jackson.databind.JsonNode layout() {
        try {
            return new com.fasterxml.jackson.databind.ObjectMapper().readTree("""
                    {"gridSize":{"width":30,"height":20},"elements":[
                      {"type":"shelf","id":"a","x":1,"y":1,"width":4,"height":1,"category":"310/2","label":"Obst"},
                      {"type":"shelf","id":"b","x":1,"y":3,"width":4,"height":1,"category":"530/1","label":"Getraenke"},
                      {"type":"shelf","id":"c","x":1,"y":5,"width":4,"height":1,"category":"520/1","label":"Milch"}]}""");
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    private boolean reachable;
    private InMemoryImportSessionStore sessions;
    private final AtomicInteger failBatches = new AtomicInteger();
    private CatalogImportService service;
    private BelegplanImportService belegplan;

    @BeforeAll
    void setUp() throws IOException {
        reachable = isReachable(configuredPort());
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
            fail("OpenSearch nicht erreichbar auf localhost:" + configuredPort()
                    + " - in der CI darf BelegplanImportOpenSearchTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "OpenSearch nicht erreichbar - BelegplanImportOpenSearchTest uebersprungen");
        org.mockito.Mockito.when(storeResolver.resolveOptional(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.any())).thenReturn(STORE);
        client.deleteByQuery(d -> d.index(INDEX).query(q -> q.matchAll(m -> m)).refresh(true));
        sessions = new InMemoryImportSessionStore();
        failBatches.set(0);
        CatalogWritePort flaky = new CatalogWritePort() {
            @Override
            public Map<Integer, WriteOutcome> upsert(ResolvedStore store, List<Product> products) {
                if (failBatches.getAndUpdate(n -> Math.max(0, n - 1)) > 0) {
                    Map<Integer, WriteOutcome> unknown = new java.util.LinkedHashMap<>();
                    products.forEach(p -> unknown.put(p.getId(), WriteOutcome.unknown("simulierter Timeout")));
                    return unknown;
                }
                return adapter.upsert(store, products);
            }

            @Override
            public Map<Integer, WriteOutcome> delete(ResolvedStore store, List<Integer> ids) {
                return adapter.delete(store, ids);
            }
        };
        ActiveLayoutPort layouts = id -> Optional.of(new ActiveLayoutPort.ActiveLayout(
                UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000d2"), LAYOUT));
        service = new CatalogImportService(sessions, adapter, flaky, layouts, lock,
                (actor, storeId, action, summary, after) -> { }, Runnable::run, Clock.systemUTC());
        belegplan = new BelegplanImportService(service, adapter, new PdfImportService(), new InMemoryBelegplanReportStore(),
                (actor, storeId, action, summary, after) -> { });
    }

    private static byte[] prices(int n) {
        StringBuilder sb = new StringBuilder("id;preis\n");
        for (int i = 1; i <= n; i++) {
            sb.append(i).append(';').append("1,99\n");
        }
        return sb.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8);
    }

    private ImportSession create(byte[] pdf, byte[] prices) {
        return belegplan.create(STORE, "belegplan.pdf", pdf, prices, ImportHarness.ACTOR).session();
    }

    private ImportSession apply(ImportSession s, boolean removeMissing) {
        ImportSession fresh = service.get(STORE_ID, s.id);
        return service.apply(STORE, s.id, new ApplyRequest(removeMissing, false, fresh.summary.changed(),
                fresh.summary.missing(), false), ImportHarness.ACTOR).session();
    }

    private List<Product> catalog() {
        return adapter.readOwnProducts(STORE);
    }

    private String hash() {
        return CatalogHash.catalog(catalog());
    }

    @Test
    void fortySyntheticProductsTwiceWriteNothingTheSecondTime() throws Exception {
        byte[] pdf = BelegplanFixtures.synthetic(40);
        ImportSession first = create(pdf, prices(40));
        assertEquals(40, first.summary.newCount());
        apply(first, false);
        assertEquals(SessionStatus.APPLIED, service.get(STORE_ID, first.id).status);
        assertEquals(40, catalog().size());
        String before = hash();

        ImportSession second = create(pdf, null);
        assertEquals(0, second.summary.newCount());
        assertEquals(0, second.summary.changed());
        assertEquals(40, second.summary.unchanged());
        ImportSession applied = apply(second, false);
        ApplyResult result = service.get(STORE_ID, applied.id).applyResult;
        assertEquals(0, result.created() + result.updated() + result.removed());
        assertEquals(before, hash());
    }

    @Test
    void scopedSessionLeavesOtherCategoriesUntouchedAndRollbackRestoresTheHash() throws Exception {
        apply(create(BelegplanFixtures.synthetic(40), prices(40)), false);
        // a product of a category the Belegplan below does not mention
        adapter.upsert(STORE, List.of(new Product(900, "Anderes Regal", 1.0, "520/1/1/1", STORE_ID.toString(), STORE_CODE)));
        String baseline = hash();
        assertEquals(41, catalog().size());

        // only the block "310/2" with products 1 and 2; products 3..20 of 310/2 are missing, 530/1 and 520/1 are not
        byte[] partial = BelegplanFixtures.fromText("BELEGPLAN: KATEGORIE 310 - METER 2",
                "B1-P1 1 Testprodukt 1 310/2/1/1", "B2-P1 2 Testprodukt 2 310/2/2/1");
        ImportSession session = create(partial, null);
        assertEquals(18, session.summary.missing());
        apply(session, true);

        List<Product> after = catalog();
        assertEquals(23, after.size());
        assertTrue(after.stream().anyMatch(p -> p.getId() == 900));
        assertEquals(20, after.stream().filter(p -> p.getLayoutCode().startsWith("530/1/")).count());

        service.rollback(STORE, session.id, ImportHarness.ACTOR);
        assertEquals(baseline, hash());
    }

    private void deleteIndex() {
        try {
            client.indices().delete(d -> d.index(INDEX).ignoreUnavailable(true));
        } catch (IOException | RuntimeException ignored) {
            // index absent
        }
    }

    private static int configuredPort() {
        String raw = System.getenv(ENV_PORT);
        if (raw == null || raw.isBlank()) raw = System.getProperty(ENV_PORT);
        return (raw == null || raw.isBlank()) ? 9200 : Integer.parseInt(raw.trim());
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
