package at.htl.admin.catalogimport;

import at.htl.model.Product;
import at.htl.service.CatalogStoreResolver;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.OpenSearchService;
import at.htl.service.ProductIndexDefinition;
import at.htl.service.ProductKeyIndex;
import at.htl.service.StoreWriteLock;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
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
import java.io.StringReader;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.time.Clock;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Product keys against a REAL OpenSearch: additive mapping update of an index created without the field, per-store
 * term lookup, same key in two stores, keyed re-import keeps ids and moves the shelf, and an id based reference (the
 * recipe mapping stores product ids) still resolves afterwards. Own index {@code qpk_products}; the product index is
 * never touched. Skipped locally when OpenSearch is unreachable, fails when {@code CI=true}.
 */
@QuarkusTest
@TestProfile(ProductKeyOpenSearchTest.KeyIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class ProductKeyOpenSearchTest {

    private static final String ENV_PORT = "STORE_ISOLATION_OPENSEARCH_PORT";
    private static final String INDEX = "qpk_products";
    private static final UUID STORE_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000f1");
    private static final String STORE_CODE = "KEY-OS-001";
    private static final ResolvedStore STORE = new ResolvedStore(STORE_ID, STORE_CODE);
    private static final UUID OTHER_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000f2");
    private static final String OTHER_CODE = "KEY-OS-002";
    private static final ResolvedStore OTHER = new ResolvedStore(OTHER_ID, OTHER_CODE);
    private static final String EAN = "04006381333931";

    public static class KeyIndexProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(configuredPort()),
                    "opensearch.index", INDEX,
                    "opensearch.index-prefix", "qpk_v",
                    "opensearch.alias", "qpk_live");
        }
    }

    @Inject OpenSearchCatalogAdapter adapter;
    @Inject OpenSearchClient client;
    @Inject OpenSearchService openSearchService;
    @Inject ProductKeyIndex keyIndex;
    @Inject StoreWriteLock lock;
    @InjectMock CatalogStoreResolver storeResolver;

    private boolean reachable;

    @BeforeAll
    void setUp() throws IOException {
        reachable = isReachable(configuredPort());
        if (!reachable) {
            return;
        }
        assertNotEquals("products", INDEX);
        deleteIndex();
        // an index as it exists in production today: the current definition without the productKey field
        ObjectMapper json = new ObjectMapper();
        ObjectNode root = (ObjectNode) json.readTree(ProductIndexDefinition.json());
        ((ObjectNode) root.path("mappings").path("properties")).remove("productKey");
        var mapper = new org.opensearch.client.json.jackson.JacksonJsonpMapper();
        var settings = parse(mapper, json.writeValueAsString(root.path("settings")),
                org.opensearch.client.opensearch.indices.IndexSettings.class);
        var mappings = parse(mapper, json.writeValueAsString(root.path("mappings")),
                org.opensearch.client.opensearch._types.mapping.TypeMapping.class);
        client.indices().create(c -> c.index(INDEX).settings(settings).mappings(mappings));
    }

    private static <T> T parse(org.opensearch.client.json.JsonpMapper mapper, String text, Class<T> type) {
        try (jakarta.json.stream.JsonParser parser = mapper.jsonProvider().createParser(new StringReader(text))) {
            return mapper.deserialize(parser, type);
        }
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
                    + " - in der CI darf ProductKeyOpenSearchTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "OpenSearch nicht erreichbar - ProductKeyOpenSearchTest uebersprungen");
        org.mockito.Mockito.when(storeResolver.resolveOptional(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.eq(STORE_CODE))).thenReturn(STORE);
        org.mockito.Mockito.when(storeResolver.resolveOptional(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.eq(OTHER_CODE))).thenReturn(OTHER);
        org.mockito.Mockito.when(storeResolver.resolveOptional(org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.isNull())).thenReturn(STORE);
        openSearchService.ensureProductKeyMapping();
        client.deleteByQuery(d -> d.index(INDEX).query(q -> q.matchAll(m -> m)).refresh(true));
    }

    private static Product product(int id, String name, String code, String key, ResolvedStore store) {
        Product p = new Product(id, name, 1.0, code, store.id().toString(), store.storeCode());
        p.setProductKey(key);
        return p;
    }

    private void write(ResolvedStore store, Product... products) {
        Map<Integer, CatalogWritePort.WriteOutcome> outcomes = adapter.upsert(store, List.of(products));
        outcomes.forEach((id, outcome) -> assertEquals(ApplyStatus.SAVED, outcome.status(), id + ": " + outcome.reason()));
        refresh();
    }

    private void refresh() {
        try {
            client.indices().refresh(r -> r.index(INDEX));
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    @Test
    void mappingUpdateAddsKeywordFieldToAnIndexCreatedWithoutIt() throws IOException {
        var mapping = client.indices().getMapping(g -> g.index(INDEX)).result().get(INDEX).mappings().properties();
        assertTrue(mapping.get("productKey").isKeyword());
        openSearchService.ensureProductKeyMapping(); // idempotent
        assertTrue(client.indices().getMapping(g -> g.index(INDEX)).result().get(INDEX).mappings().properties().get("productKey").isKeyword());
    }

    @Test
    void ownersAreLookedUpPerStoreAndTheSameKeyMayExistInTwoStores() throws IOException {
        write(STORE, product(1, "Milch", "520/1/1/1", EAN, STORE), product(2, "Joghurt", "520/2/1/1", null, STORE));
        write(OTHER, product(1, "Milch", "520/1/1/1", EAN, OTHER));

        assertEquals(Map.of(EAN, List.of(1)), keyIndex.findOwners(STORE_CODE, List.of(EAN, "UNKNOWN-1")));
        assertEquals(Map.of(EAN, List.of(1)), keyIndex.findOwners(OTHER_CODE, List.of(EAN)));
        assertTrue(keyIndex.findOwners(STORE_CODE, List.of("UNKNOWN-1")).isEmpty());
    }

    @Test
    void bulkWriteRefusesAKeyOwnedByAnotherProductOfTheSameStore() {
        write(STORE, product(1, "Milch", "520/1/1/1", EAN, STORE));
        Map<Integer, CatalogWritePort.WriteOutcome> outcomes =
                adapter.upsert(STORE, List.of(product(7, "Andere Milch", "520/1/1/2", EAN, STORE)));
        assertEquals(ApplyStatus.FAILED, outcomes.get(7).status());
        assertTrue(outcomes.get(7).reason().startsWith("KEY_CONFLICT: "), outcomes.get(7).reason());
    }

    @Test
    void keyedReImportKeepsIdsMovesTheShelfAndTheIdReferenceStillResolves() throws IOException {
        write(STORE, product(1, "Milch", "520/1/1/1", EAN, STORE));
        CatalogImportService service = service();
        IncomingRow moved = new IncomingRow(2, null, "Milch", 1.0, "520/2/1/1", null, "4006381333931");
        ImportSession session = service.create(STORE, new CatalogImportService.CreateRequest("datei.csv", "x", List.of(moved), null),
                null, ImportHarness.ACTOR).session();
        assertEquals(1, session.summary.changed());
        assertEquals(1, session.summary.moved());
        assertEquals(0, session.summary.newCount());

        service.apply(STORE, session.id, new ApplyRequest(false, false, 1, 0, false), ImportHarness.ACTOR);
        refresh();

        // a recipe mapping stores the integer product id: it still resolves, now to the new shelf
        Product resolved = openSearchService.getStoreProductsByIds(STORE_CODE, List.of(1)).get(1);
        assertEquals("520/2/1/1", resolved.getLayoutCode());
        assertEquals(EAN, resolved.getProductKey());
        assertEquals(1, adapter.readOwnProducts(STORE).size());
    }

    private CatalogImportService service() {
        ActiveLayoutPort layouts = id -> Optional.of(new ActiveLayoutPort.ActiveLayout(
                UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000f3"), CatalogImportFixtures.layout()));
        return new CatalogImportService(new InMemoryImportSessionStore(), adapter, adapter, layouts, lock,
                (actor, storeId, action, summary, after) -> { }, Runnable::run, Clock.systemUTC());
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
