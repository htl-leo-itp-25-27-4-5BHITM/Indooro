package at.htl.service;

import at.htl.model.Category;
import at.htl.model.Product;
import at.htl.repository.CategoryRepository;
import at.htl.service.SearchQualityData.QueryCase;
import at.htl.service.SearchQualityMetrics.KindMetrics;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import jakarta.inject.Inject;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.opensearch.client.opensearch.OpenSearchClient;

import java.io.IOException;
import java.io.InputStream;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.stream.Collectors;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.fail;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Search quality against a REAL OpenSearch: demo catalogue {@code demoproducts.ndjson} plus the invented products of
 * {@code search-quality/extra-products.ndjson}, queries from {@code search-quality/queries.csv}
 * ({@code query,relevantIds,kind[,top1]}). Measures hit@3, strict precision@3 and MRR per kind and compares them
 * with the committed floor {@code search-quality/baseline.json}. Writes the report to stdout and
 * {@code target/search-quality-report.txt}.
 *
 * <p>All numbers describe a self-written query set on a demo catalogue. They show whether a change regresses or
 * improves that set; they are not production relevance and not user metrics.
 *
 * <p>Without a reachable OpenSearch the test is skipped locally and fails when {@code CI=true}. It only writes to
 * the test index {@code products_quality_test} and never touches {@code products}.
 *
 * <p>Start (OpenSearch locally on port 9201):
 * <pre>
 * SEARCH_QUALITY_PORT=9201 sh ./mvnw -B test -Dtest=SearchQualityTest
 * </pre>
 * Port: {@code SEARCH_QUALITY_PORT}, then {@code STORE_ISOLATION_OPENSEARCH_PORT} (set by CI), then 9201.
 * {@code SEARCH_QUALITY_MIN_HIT} (optional) is an additional global minimum for hit@3.
 * Every run writes the measured values to {@code target/search-quality-baseline-candidate.json}; while
 * {@code baseline.json} holds no values the test fails with the instruction to commit that file.
 */
@QuarkusTest
@TestProfile(SearchQualityTest.QualityIndexProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class SearchQualityTest {

    private static final String ENV_MIN_HIT = "SEARCH_QUALITY_MIN_HIT";
    private static final String TEST_INDEX = "products_quality_test";
    private static final String TEST_CATEGORY_INDEX = "categories_quality_test";
    private static final String PRODUCTION_INDEX = "products";
    private static final Path CATEGORIES = Path.of("../../app/assets/data/categories.json");
    private static final int TOP_K = SearchQualityMetrics.TOP_K;
    private static final int SEARCH_SIZE = 10;
    private static final Path REPORT = Path.of("target/search-quality-report.txt");
    private static final Path CANDIDATE = Path.of("target/search-quality-baseline-candidate.json");

    @Inject
    OpenSearchService service;

    @Inject
    OpenSearchClient client;

    @Inject
    CategoryRepository categoryRepository;

    @ConfigProperty(name = "opensearch.index")
    String indexName;

    @ConfigProperty(name = "opensearch.category-index")
    String categoryIndexName;

    private boolean reachable;
    private Map<Integer, String> productNames;
    private List<QueryCase> queries;

    record Outcome(QueryCase queryCase, List<Product> ranked) {
        List<Integer> rankedIds() { return ranked.stream().map(Product::getId).toList(); }
        boolean hit() { return SearchQualityMetrics.hitAtK(rankedIds(), queryCase.relevantIds(), TOP_K); }
        boolean top1Miss() {
            return queryCase.top1() != null && !SearchQualityMetrics.top1Hit(rankedIds(), queryCase.top1());
        }
        SearchQualityMetrics.QueryResult asResult() {
            return new SearchQualityMetrics.QueryResult(queryCase.kind(), queryCase.relevantIds(), queryCase.top1(), rankedIds());
        }
    }

    /** Testindex-Konfiguration: eigener Index, nie der Produktindex. */
    public static class QualityIndexProfile implements QuarkusTestProfile {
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
            return; // @BeforeEach skips the test (or fails it in CI)
        }
        assertNotEquals(PRODUCTION_INDEX, indexName, "Testindex darf nicht der Produktindex 'products' sein");
        assertEquals(TEST_CATEGORY_INDEX, categoryIndexName, "own category index, never the real one");

        deleteTestIndexQuietly();
        service.createIndex();
        categoryRepository.ensureIndex();
        List<Category> categories = new ObjectMapper().readValue(Files.readString(CATEGORIES, StandardCharsets.UTF_8),
                new com.fasterxml.jackson.core.type.TypeReference<List<Category>>() {});
        categoryRepository.bulkIndex(categories);

        List<Product> catalog = SearchQualityData.loadCatalog();
        productNames = catalog.stream().collect(Collectors.toMap(Product::getId, Product::getName, (a, b) -> a));
        CatalogBulkResult result = service.indexProducts(catalog);
        if (result.failed() > 0 || result.unknown() > 0) {
            CatalogBulkResult.Row firstProblem = result.rows().stream().filter(r -> !"saved".equals(r.status())).findFirst().orElse(null);
            throw new IllegalStateException("Bulk-Indexierung unvollstaendig: failed=" + result.failed()
                    + ", unknown=" + result.unknown() + ", erstes Problem=" + firstProblem);
        }
        client.indices().refresh(r -> r.index(indexName));

        queries = SearchQualityData.loadQueries();
    }

    @BeforeEach
    void requireOpenSearch() {
        decideAvailability(reachable, System.getenv("CI"));
    }

    /** Pure decision (tested in SearchQualityAvailabilityTest): fail in CI, skip locally, run when reachable. */
    static void decideAvailability(boolean reachable, String ci) {
        if (!reachable && "true".equalsIgnoreCase(ci)) {
            fail("OpenSearch not reachable on localhost:" + SearchQualityData.configuredPort()
                    + " - SearchQualityTest must not be skipped in CI. Check the OpenSearch service of job backend-test.");
        }
        Assumptions.assumeTrue(reachable,
                "OpenSearch not reachable - SearchQualityTest skipped (localhost:" + SearchQualityData.configuredPort() + ")");
    }

    @AfterAll
    void tearDown() {
        if (reachable) {
            deleteTestIndexQuietly();
        }
    }

    @Test
    void measureSearchQuality() throws IOException {
        List<Outcome> outcomes = new ArrayList<>();
        for (QueryCase queryCase : queries) {
            List<Product> hits = service.searchProducts(queryCase.query(), SEARCH_SIZE, null, null);
            outcomes.add(new Outcome(queryCase, hits.stream().filter(p -> p.getId() != null).toList()));
        }

        List<SearchQualityMetrics.QueryResult> results = outcomes.stream().map(Outcome::asResult).toList();
        KindMetrics global = SearchQualityMetrics.aggregate(results);
        Map<String, KindMetrics> byKind = SearchQualityMetrics.byKind(results);

        Set<Integer> missingFromCatalog = new TreeSet<>();
        for (QueryCase queryCase : queries) {
            for (Integer id : queryCase.relevantIds()) {
                if (!productNames.containsKey(id)) missingFromCatalog.add(id);
            }
        }

        String report = buildReport(outcomes, global, byKind, missingFromCatalog);
        System.out.println(report);
        Files.createDirectories(REPORT.getParent());
        Files.writeString(REPORT, report, StandardCharsets.UTF_8);

        String minRaw = firstNonBlank(System.getenv(ENV_MIN_HIT), System.getProperty(ENV_MIN_HIT));
        if (minRaw != null) {
            double min = Double.parseDouble(minRaw.trim());
            assertTrue(global.hitAt3() >= min, String.format(Locale.ROOT,
                    "hit@3 %.3f is below the gate %.3f (%s)", global.hitAt3(), min, REPORT));
        }

        // Always written, so an improvement can be copied into baseline.json (measured values, not typed by hand).
        Files.writeString(CANDIDATE, SearchQualityBaseline.candidateJson(byKind, global), StandardCharsets.UTF_8);
        JsonNode baseline = loadBaseline();
        if (!SearchQualityBaseline.hasValues(baseline)) {
            fail("baseline.json has no values yet. Commit " + CANDIDATE
                    + " as src/test/resources/search-quality/baseline.json (measured values, never typed by hand).");
        }
        List<String> violations = SearchQualityBaseline.violations(baseline, byKind, global);
        if (!violations.isEmpty()) {
            fail("Search quality fell below the committed baseline:\n  " + String.join("\n  ", violations)
                    + "\nFailing queries:\n" + failingQueries(outcomes) + "\nReport: " + REPORT);
        }
    }

    /** Spec scenario "Shelf-mates of the category rank higher": same text match, layout code 430 vs 470. */
    @Test
    void shelfMatesOfTheCategoryRankHigher() throws IOException {
        List<Integer> ids = service.searchProducts("nudeln", 50, null, null).stream().map(Product::getId).toList();

        assertTrue(ids.contains(9010) && ids.contains(9011), "both Nudeln products match the text query: " + ids);
        assertTrue(ids.indexOf(9010) < ids.indexOf(9011),
                "9010 (430/...) must rank before 9011 (470/...): " + ids);
        Product first = service.searchProducts("nudeln", 1, null, null).get(0);
        assertTrue(first.getLayoutCode().startsWith("430/"), "first result is on the 430 shelf: " + first.getLayoutCode());
    }

    /** Spec scenario "Category alone does not add results": Zahnpasta on a 430 layout code is no "nudeln" hit. */
    @Test
    void categoryAloneDoesNotAddResults() throws IOException {
        List<Integer> ids = service.searchProducts("nudeln", 100, null, null).stream().map(Product::getId).toList();

        assertFalse(ids.contains(9004), "Zahnpasta (430/9/1/1) must not be returned for nudeln: " + ids);
        for (Product p : service.searchProducts("nudeln", 100, null, null)) {
            assertFalse(p.getName().toLowerCase(Locale.ROOT).contains("zahnpasta"), p.getName());
        }
    }

    private static String failingQueries(List<Outcome> outcomes) {
        return outcomes.stream().filter(o -> !o.hit() || o.top1Miss())
                .map(o -> "  - \"" + o.queryCase().query() + "\" [" + o.queryCase().kind() + "]"
                        + (o.hit() ? "" : " no relevant product in top 3") + (o.top1Miss() ? " top1 missed" : ""))
                .collect(Collectors.joining("\n"));
    }

    private static JsonNode loadBaseline() throws IOException {
        try (InputStream in = SearchQualityTest.class.getResourceAsStream(SearchQualityBaseline.RESOURCE)) {
            if (in == null) {
                return new ObjectMapper().createObjectNode();
            }
            return new ObjectMapper().readTree(in);
        }
    }

    private String buildReport(List<Outcome> outcomes, KindMetrics global, Map<String, KindMetrics> byKind,
                               Set<Integer> missingFromCatalog) {
        StringBuilder sb = new StringBuilder();
        sb.append("Search-Quality-Report ").append(LocalDateTime.now()).append('\n');
        sb.append("Computed on the test set: ").append(SearchQualityBaseline.ORIGIN)
                .append(". Not production relevance, not user metrics.\n");
        sb.append("Index: ").append(indexName).append(", catalogue: ").append(productNames.size())
                .append(" products, queries: ").append(outcomes.size()).append('\n');
        sb.append(String.format(Locale.ROOT, "hit@3 (gate):          %.3f  (%d/%d)%n", global.hitAt3(),
                outcomes.stream().filter(Outcome::hit).count(), outcomes.size()));
        sb.append(String.format(Locale.ROOT, "precision@3 (strict):  %.3f%n", global.precisionAt3()));
        sb.append(String.format(Locale.ROOT, "MRR (first 10):        %.3f%n", global.mrr()));
        sb.append("\nper kind:\n");
        sb.append(String.format(Locale.ROOT, "  %-15s %4s %8s %8s %8s %8s%n", "kind", "n", "hit@3", "prec@3", "MRR", "top1"));
        byKind.forEach((kind, m) -> sb.append(String.format(Locale.ROOT, "  %-15s %4d %8.3f %8.3f %8.3f %8s%n",
                kind, m.queries(), m.hitAt3(), m.precisionAt3(), m.mrr(),
                m.top1Queries() == 0 ? "-" : String.format(Locale.ROOT, "%.3f", m.top1Rate()))));

        if (!missingFromCatalog.isEmpty()) {
            sb.append("\nWARNING: relevant ids not in the catalogue: ").append(missingFromCatalog).append('\n');
        }

        List<Outcome> failed = outcomes.stream().filter(o -> !o.hit() || o.top1Miss()).toList();
        sb.append("\nMisses (no relevant product in top 3, or top1 missed): ").append(failed.size()).append('\n');
        for (Outcome outcome : failed) {
            QueryCase queryCase = outcome.queryCase();
            String expected = queryCase.relevantIds().stream()
                    .map(id -> id + " " + productNames.getOrDefault(id, "<not in catalogue>"))
                    .collect(Collectors.joining("; "));
            List<Product> top = outcome.ranked().stream().limit(TOP_K).toList();
            String actual = top.isEmpty() ? "(no hits)" : top.stream()
                    .map(p -> p.getId() + " " + p.getName())
                    .collect(Collectors.joining("; "));
            sb.append("  - \"").append(queryCase.query()).append("\" [").append(queryCase.kind()).append("]")
                    .append(outcome.hit() ? "" : " NO-HIT").append(outcome.top1Miss() ? " TOP1-MISS" : "").append('\n');
            sb.append("      expected: ").append(expected);
            if (queryCase.top1() != null) sb.append("  (first: ").append(queryCase.top1()).append(')');
            sb.append('\n');
            sb.append("      top 3:    ").append(actual).append('\n');
        }
        return sb.toString();
    }

    private void deleteTestIndexQuietly() {
        try {
            if (client.indices().exists(e -> e.index(indexName)).value()) {
                client.indices().delete(d -> d.index(indexName));
            }
            if (client.indices().exists(e -> e.index(categoryIndexName)).value()) {
                client.indices().delete(d -> d.index(categoryIndexName));
            }
        } catch (Exception ignored) {
            // Testindex existiert nicht oder OpenSearch ist nicht erreichbar: nichts zu loeschen.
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

    private static String firstNonBlank(String... values) {
        for (String value : values) {
            if (value != null && !value.isBlank()) return value;
        }
        return null;
    }
}
