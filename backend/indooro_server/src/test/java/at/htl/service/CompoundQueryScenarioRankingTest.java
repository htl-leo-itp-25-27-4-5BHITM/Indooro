package at.htl.service;

import at.htl.model.Product;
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
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * EP-96 scenarios of {@code improve-search-compound-query-matching}, ranking part, against a REAL OpenSearch
 * (index from the repository mapping, word list {@code compound_words_de.txt}): "One part is not enough" and
 * "Order of the parts does not matter". The products named in the scenarios are indexed together with distractors
 * that match only one part, so that "within the first three results" is not true by accident of a tiny index.
 *
 * <p>Own index {@code products_ep96_scenario_test}, never {@code products}. Port as in {@link SearchQualityTest}
 * ({@code SEARCH_QUALITY_PORT}, then {@code STORE_ISOLATION_OPENSEARCH_PORT}, then 9201); skipped locally without
 * OpenSearch, fails when {@code CI=true}.
 */
@QuarkusTest
@TestProfile(CompoundQueryScenarioRankingTest.ScenarioIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class CompoundQueryScenarioRankingTest {

    private static final String TEST_INDEX = "products_ep96_scenario_test";
    private static final String TEST_CATEGORY_INDEX = "categories_ep96_scenario_test";

    private static final int JOGHURT_ERDBEER = 96001;
    private static final int ERDBEEREN = 96002;
    private static final int JOGHURT = 96003;
    private static final int SCHOKOLADE_VOLLMILCH = 96010;

    private static final String CATALOG = """
            {"id": 96001, "name": "S-BUDGET Joghurt Erdbeer 500g", "price": 1.19, "layoutCode": "520/2/2/2"}
            {"id": 96002, "name": "Erdbeeren 250g", "price": 2.99, "layoutCode": "310/1/1/1"}
            {"id": 96003, "name": "S-BUDGET Joghurt 500g", "price": 1.29, "layoutCode": "520/1/3/2"}
            {"id": 96004, "name": "SPAR Joghurt Natur 500g", "price": 1.39, "layoutCode": "520/1/3/3"}
            {"id": 96005, "name": "Joghurt Heidelbeer 250g", "price": 0.89, "layoutCode": "520/1/3/4"}
            {"id": 96006, "name": "Joghurt Mango 150g", "price": 0.79, "layoutCode": "520/1/3/5"}
            {"id": 96007, "name": "Erdbeeren Schale 500g", "price": 3.49, "layoutCode": "310/1/1/2"}
            {"id": 96008, "name": "Erdbeeren tiefgekuehlt 300g", "price": 2.49, "layoutCode": "540/1/1/1"}
            {"id": 96010, "name": "Schokolade Vollmilch 100g", "price": 1.49, "layoutCode": "470/3/1/1"}
            {"id": 96011, "name": "Schokolade Zartbitter 85g", "price": 1.79, "layoutCode": "470/3/1/2"}
            {"id": 96012, "name": "Schokolade Haselnuss 100g", "price": 1.59, "layoutCode": "470/3/1/3"}
            {"id": 96013, "name": "Vollmilch Haferdrink 1L", "price": 1.99, "layoutCode": "520/2/4/3"}
            {"id": 96014, "name": "Vollmilch 1L", "price": 1.29, "layoutCode": "520/2/1/3"}
            """;

    @Inject
    OpenSearchService service;

    @Inject
    OpenSearchClient client;

    private boolean reachable;

    public static class ScenarioIndexProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(SearchQualityData.configuredPort()),
                    "opensearch.index", TEST_INDEX,
                    "opensearch.category-index", TEST_CATEGORY_INDEX);
        }
    }

    @BeforeAll
    void setUp() throws IOException {
        reachable = isReachable("localhost", SearchQualityData.configuredPort());
        if (!reachable) {
            return;
        }
        deleteTestIndicesQuietly();
        service.createIndex();
        CatalogBulkResult result = service.indexProducts(SearchQualityData.parseNdjson(CATALOG));
        if (result.failed() > 0 || result.unknown() > 0) {
            throw new IllegalStateException("Bulk indexing incomplete: failed=" + result.failed() + ", unknown=" + result.unknown());
        }
        client.indices().refresh(r -> r.index(TEST_INDEX));
    }

    @BeforeEach
    void requireOpenSearch() {
        if (!reachable && "true".equalsIgnoreCase(System.getenv("CI"))) {
            fail("OpenSearch not reachable on localhost:" + SearchQualityData.configuredPort()
                    + " - CompoundQueryScenarioRankingTest must not be skipped in CI.");
        }
        Assumptions.assumeTrue(reachable, "OpenSearch not reachable - skipped (localhost:" + SearchQualityData.configuredPort() + ")");
    }

    @AfterAll
    void tearDown() {
        if (reachable) {
            deleteTestIndicesQuietly();
        }
    }

    /** Scenario "One part is not enough", THEN 1: the product with both parts is within the first three results. */
    @Test
    void onePartIsNotEnoughProductWithBothPartsIsWithinTheFirstThree() throws IOException {
        List<Integer> ids = ids("Erdbeerjoghurt");

        int rank = ids.indexOf(JOGHURT_ERDBEER);
        assertTrue(rank >= 0 && rank < 3, "S-BUDGET Joghurt Erdbeer 500g must be in the top 3: " + ids);
        // The scenario's one-part products must not push it out; both parts beat one part.
        assertTrue(ids.indexOf(JOGHURT_ERDBEER) < ids.indexOf(JOGHURT) || !ids.contains(JOGHURT),
                "product with both parts ranks before the Joghurt-only product: " + ids);
        assertTrue(ids.indexOf(JOGHURT_ERDBEER) < ids.indexOf(ERDBEEREN) || !ids.contains(ERDBEEREN),
                "product with both parts ranks before the Erdbeeren-only product: " + ids);
    }

    /** Scenario "Order of the parts does not matter": "Vollmilchschokolade" finds "Schokolade Vollmilch 100g". */
    @Test
    void orderOfThePartsDoesNotMatterProductIsWithinTheFirstThree() throws IOException {
        List<Integer> ids = ids("Vollmilchschokolade");

        int rank = ids.indexOf(SCHOKOLADE_VOLLMILCH);
        assertTrue(rank >= 0 && rank < 3, "Schokolade Vollmilch 100g must be in the top 3: " + ids);
    }

    private List<Integer> ids(String query) throws IOException {
        List<Product> hits = service.searchProducts(query, 10, null, null);
        return hits.stream().map(Product::getId).toList();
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
