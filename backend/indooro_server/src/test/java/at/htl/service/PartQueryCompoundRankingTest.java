package at.htl.service;

import at.htl.model.Product;
import at.htl.testsupport.TestPorts;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import jakarta.inject.Inject;
import jakarta.json.stream.JsonParser;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.opensearch.client.json.jackson.JacksonJsonpMapper;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.mapping.TypeMapping;
import org.opensearch.client.opensearch.indices.CreateIndexRequest;
import org.opensearch.client.opensearch.indices.IndexSettings;

import java.io.IOException;
import java.io.StringReader;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * EP-42, scenario "Part query finds a compound" (requirement "German compound words in a query match their
 * parts"), THEN "the product is returned and ranks above a product that matches only through the character n-gram
 * subfield {@code name.parts}", against a REAL OpenSearch. The scenario's GIVEN is a word list containing
 * {@code mineral} and {@code wasser}; the committed list does not, so the test index is built from the repository
 * definition with exactly that word list ({@link ProductIndexDefinition#injectCompoundWords}).
 *
 * <p>The product that matches only through {@code name.parts} is "Awasser 1L": the n-gram {@code wasser} is inside
 * its token, but the token is shorter than the decompounder's {@code min_word_size} (8), so {@code name.compound}
 * has nothing for it, and {@code wasser} is not a prefix ({@code name.prefix}) nor a whole word ({@code name}).
 * It is the shorter name, so without the compound clause the field-length norm would put it first.
 *
 * <p>Own index {@code products_ep42_part_query_test}, never {@code products}. Port as in {@link SearchQualityTest}
 * (see {@link TestPorts#configuredOpenSearchPort()}); skipped locally without OpenSearch, fails when
 * {@code CI=true}.
 */
@QuarkusTest
@TestProfile(PartQueryCompoundRankingTest.PartQueryIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class PartQueryCompoundRankingTest {

    private static final String TEST_INDEX = "products_ep42_part_query_test";
    private static final String TEST_CATEGORY_INDEX = "categories_ep42_part_query_test";

    private static final int MINERALWASSER = 42001;
    private static final int PARTS_ONLY = 42002;

    private static final String CATALOG = """
            {"id": 42001, "name": "Mineralwasser still 1,5L", "price": 0.59, "layoutCode": "540/1/1/1"}
            {"id": 42002, "name": "Awasser 1L", "price": 0.99, "layoutCode": "540/1/1/2"}
            {"id": 42003, "name": "Vollmilch 1L", "price": 1.29, "layoutCode": "520/2/1/3"}
            {"id": 42004, "name": "Apfelsaft naturtrueb 1L", "price": 1.49, "layoutCode": "540/2/1/1"}
            """;

    @Inject
    OpenSearchService service;

    @Inject
    OpenSearchClient client;

    private boolean reachable;

    public static class PartQueryIndexProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(TestPorts.configuredOpenSearchPort()),
                    "opensearch.index", TEST_INDEX,
                    "opensearch.category-index", TEST_CATEGORY_INDEX);
        }
    }

    @BeforeAll
    void setUp() throws IOException {
        reachable = isReachable("localhost", TestPorts.configuredOpenSearchPort());
        if (!reachable) {
            return;
        }
        deleteTestIndicesQuietly();
        String json = ProductIndexDefinition.injectCompoundWords(ProductIndexDefinition.json(), List.of("mineral", "wasser"));
        client.indices().create(createIndexRequest(json));
        CatalogBulkResult result = service.indexProducts(SearchQualityData.parseNdjson(CATALOG));
        if (result.failed() > 0 || result.unknown() > 0) {
            throw new IllegalStateException("Bulk indexing incomplete: failed=" + result.failed() + ", unknown=" + result.unknown());
        }
        client.indices().refresh(r -> r.index(TEST_INDEX));
    }

    @BeforeEach
    void requireOpenSearch() {
        if (!reachable && "true".equalsIgnoreCase(System.getenv("CI"))) {
            fail("OpenSearch not reachable on localhost:" + TestPorts.configuredOpenSearchPort()
                    + " - PartQueryCompoundRankingTest must not be skipped in CI.");
        }
        Assumptions.assumeTrue(reachable, "OpenSearch not reachable - skipped (localhost:" + TestPorts.configuredOpenSearchPort() + ")");
    }

    @AfterAll
    void tearDown() {
        if (reachable) {
            deleteTestIndicesQuietly();
        }
    }

    /** THEN the product is returned and ranks above the product that matches only through {@code name.parts}. */
    @Test
    void mineralwasserIsReturnedAndRanksAboveAProductThatMatchesOnlyThroughNameParts() throws IOException {
        List<Integer> ids = service.searchProducts("wasser", 10, null, null).stream().map(Product::getId).toList();

        assertTrue(ids.contains(MINERALWASSER), "Mineralwasser still 1,5L is returned: " + ids);
        assertTrue(ids.contains(PARTS_ONLY), "the parts-only product is returned too, so the ranking is a real comparison: " + ids);
        assertTrue(ids.indexOf(MINERALWASSER) < ids.indexOf(PARTS_ONLY),
                "compound match ranks above parts-only match: " + ids);
    }

    private static CreateIndexRequest createIndexRequest(String json) throws IOException {
        com.fasterxml.jackson.databind.JsonNode root = new ObjectMapper().readTree(json);
        JacksonJsonpMapper mapper = new JacksonJsonpMapper();
        IndexSettings settings = parse(mapper, root.path("settings").toString(), IndexSettings.class);
        TypeMapping mappings = parse(mapper, root.path("mappings").toString(), TypeMapping.class);
        return CreateIndexRequest.of(b -> b.index(TEST_INDEX).settings(settings).mappings(mappings));
    }

    private static <T> T parse(JacksonJsonpMapper mapper, String json, Class<T> type) {
        try (JsonParser parser = mapper.jsonProvider().createParser(new StringReader(json))) {
            return mapper.deserialize(parser, type);
        }
    }

    private void deleteTestIndicesQuietly() {
        try {
            for (String index : List.of(TEST_INDEX, TEST_CATEGORY_INDEX)) {
                if (client.indices().exists(e -> e.index(index)).value()) {
                    client.indices().delete(d -> d.index(index));
                }
            }
        } catch (Exception ignored) {
            // nothing to delete or OpenSearch gone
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
