package at.htl.admin.catalogimport;

import at.htl.model.Product;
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
 * Import sessions against a REAL OpenSearch with the repo mapping: 205-product import twice (second run writes
 * nothing), price change and rollback restore the identical catalogue hash, removal of missing products and their
 * restore, resume after a forced failure. Own index {@code qimp_products}; the product index is never touched.
 * Skipped locally when OpenSearch is unreachable, fails when {@code CI=true}. Port from
 * {@code STORE_ISOLATION_OPENSEARCH_PORT} (the CI service container, default 9200 here).
 */
@QuarkusTest
@TestProfile(CatalogImportSessionOpenSearchTest.ImportIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class CatalogImportSessionOpenSearchTest {

    private static final String ENV_PORT = "STORE_ISOLATION_OPENSEARCH_PORT";
    private static final String INDEX = "qimp_products";
    private static final UUID STORE_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000e1");
    private static final String STORE_CODE = "IMPORT-OS-001";
    private static final ResolvedStore STORE = new ResolvedStore(STORE_ID, STORE_CODE);

    public static class ImportIndexProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(configuredPort()),
                    "opensearch.index", INDEX,
                    "opensearch.index-prefix", "qimp_v",
                    "opensearch.alias", "qimp_live");
        }
    }

    @Inject OpenSearchCatalogAdapter adapter;
    @Inject OpenSearchClient client;
    @Inject StoreWriteLock lock;
    // the store row lives in PostgreSQL in production; ProductBulkService resolves it by id and code
    @InjectMock CatalogStoreResolver storeResolver;

    private boolean reachable;
    private InMemoryImportSessionStore sessions;
    private final AtomicInteger failBatches = new AtomicInteger();
    private CatalogImportService service;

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
                    + " - in der CI darf CatalogImportSessionOpenSearchTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "OpenSearch nicht erreichbar - CatalogImportSessionOpenSearchTest uebersprungen");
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
                UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000e2"), CatalogImportFixtures.layout()));
        service = new CatalogImportService(sessions, adapter, flaky, layouts, lock,
                (actor, storeId, action, summary, after) -> { }, Runnable::run, Clock.systemUTC());
    }

    private static List<IncomingRow> rows(int count, double priceFor1) {
        List<IncomingRow> rows = new ArrayList<>();
        for (int i = 1; i <= count; i++) {
            String code = "520/1/" + (1 + i % 99) + "/" + (1 + i / 99);
            rows.add(new IncomingRow(i + 1, String.valueOf(1000 + i), "Ware " + i, i == 1 ? priceFor1 : 1.0 + (i % 50) / 10.0, code, null));
        }
        return rows;
    }

    private ImportSession create(List<IncomingRow> rows) {
        return service.create(STORE, new CatalogImportService.CreateRequest("datei.csv", "x", rows, null), null, ImportHarness.ACTOR).session();
    }

    private ImportSession apply(ImportSession s, boolean removeMissing) {
        ImportSession fresh = service.get(STORE_ID, s.id);
        return service.apply(STORE, s.id, new ApplyRequest(removeMissing, false, fresh.summary.changed(),
                fresh.summary.missing(), false), ImportHarness.ACTOR).session();
    }

    private String problems(ImportSession s) {
        return sessions.rowsAfter(s.id, java.util.EnumSet.allOf(ImportAction.class), java.util.EnumSet.of(ApplyStatus.FAILED, ApplyStatus.UNKNOWN), 0, 3)
                .stream().map(r -> r.productId + ":" + r.applyStatus + ":" + r.applyReason).toList().toString();
    }

    private List<Product> catalog() {
        return adapter.readOwnProducts(STORE);
    }

    private String hash() {
        return CatalogHash.catalog(catalog());
    }

    @Test
    void importingTheSame205ProductsTwiceWritesNothingTheSecondTime() {
        List<IncomingRow> rows = rows(205, 1.0);
        ImportSession first = create(rows);
        assertEquals(205, first.summary.newCount());
        apply(first, false);
        assertEquals(SessionStatus.APPLIED, service.get(STORE_ID, first.id).status, problems(first));
        assertEquals(205, catalog().size());
        String before = hash();

        ImportSession second = create(rows);
        assertEquals(0, second.summary.newCount());
        assertEquals(0, second.summary.changed());
        assertEquals(205, second.summary.unchanged());
        ImportSession applied = apply(second, false);
        ApplyResult result = service.get(STORE_ID, applied.id).applyResult;
        assertEquals(0, result.created() + result.updated() + result.removed());
        assertEquals(before, hash());
        assertEquals(205, catalog().size());
    }

    @Test
    void priceChangeAppliesAndRollbackRestoresTheIdenticalHash() {
        apply(create(rows(20, 1.0)), false);
        String baseline = hash();

        ImportSession changed = create(rows(20, 9.99));
        assertEquals(1, changed.summary.changed());
        apply(changed, false);
        assertNotEquals(baseline, hash());
        assertEquals(9.99, catalog().stream().filter(p -> p.getId() == 1001).findFirst().orElseThrow().getPrice());

        service.rollback(STORE, changed.id, ImportHarness.ACTOR);
        assertEquals(baseline, hash());
        assertEquals(SessionStatus.ROLLED_BACK, service.get(STORE_ID, changed.id).status);
    }

    @Test
    void missingProductsAreRemovedAndRestoredByRollback() {
        apply(create(rows(20, 1.0)), false);
        String baseline = hash();

        ImportSession removal = create(rows(15, 1.0));
        assertEquals(5, removal.summary.missing());
        apply(removal, true);
        assertEquals(15, catalog().size());

        service.rollback(STORE, removal.id, ImportHarness.ACTOR);
        assertEquals(20, catalog().size());
        assertEquals(baseline, hash());
    }

    @Test
    void resumeAfterAForcedFailureCompletesWithoutDuplicates() {
        ImportSession session = create(rows(30, 1.0));
        failBatches.set(1);
        apply(session, false);
        ImportSession partial = service.get(STORE_ID, session.id);
        assertEquals(SessionStatus.APPLY_PARTIAL, partial.status);
        assertEquals(0, catalog().size(), "the failed batch did not commit");

        apply(session, false);
        assertEquals(SessionStatus.APPLIED, service.get(STORE_ID, session.id).status);
        assertEquals(30, catalog().size());
        assertTrue(catalog().stream().allMatch(p -> STORE_CODE.equals(p.getStoreCode())));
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
