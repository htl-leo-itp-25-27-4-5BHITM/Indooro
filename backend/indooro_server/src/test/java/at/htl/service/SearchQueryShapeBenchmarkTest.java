package at.htl.service;

import at.htl.model.Product;
import at.htl.perf.Informational;
import at.htl.perf.PerfBudgets;
import at.htl.perf.PerfReport;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.json.stream.JsonGenerator;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.opensearch.client.json.JsonpSerializable;
import org.opensearch.client.json.jackson.JacksonJsonpMapper;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.mapping.TypeMapping;
import org.opensearch.client.opensearch.core.SearchRequest;
import org.opensearch.client.opensearch.core.SearchResponse;
import org.opensearch.client.opensearch.core.search.TotalHitsRelation;
import org.opensearch.client.opensearch.indices.GetMappingRequest;
import org.opensearch.client.opensearch.indices.GetMappingResponse;
import org.opensearch.client.opensearch.indices.OpenSearchIndicesClient;
import org.opensearch.client.opensearch.indices.get_mapping.IndexMappingRecord;

import java.io.IOException;
import java.io.StringWriter;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Structure of the request {@link OpenSearchService#searchProducts} builds for queries of 1, 4 and 12 words, with
 * a mocked client (no OpenSearch). The gate values are counts in the serialised query (clauses, depth, fuzzy
 * expansions, JSON bytes), compared with {@code perf/budgets.json}. Synthetic query texts; no production numbers.
 */
class SearchQueryShapeBenchmarkTest {

    private static final JacksonJsonpMapper MAPPER = new JacksonJsonpMapper();
    private static final ObjectMapper JSON = new ObjectMapper();
    private static final Map<String, Map<String, Long>> RESULTS = new TreeMap<>();

    static final String ONE_WORD = "Backpulver";
    static final String FOUR_WORDS = "frische Bio Vollmilch 1L";
    static final String TWELVE_WORDS = "frische Bio Vollmilch Schokolade ohne Zucker fuer Kinder im grossen Becher 500 g";

    private OpenSearchClient client;
    private OpenSearchService service;

    @BeforeEach
    void setUp() throws IOException {
        client = mock(OpenSearchClient.class);
        SearchCategoryHints hints = mock(SearchCategoryHints.class);
        when(hints.codesFor(any())).thenReturn(List.of());
        OpenSearchIndicesClient indices = mock(OpenSearchIndicesClient.class);
        when(client.indices()).thenReturn(indices);
        service = new OpenSearchService();
        service.client = client;
        service.indexName = "products";
        service.indexPrefix = "products_v";
        service.aliasName = "products_live";
        service.categoryHints = hints;
        GetMappingResponse response = mock(GetMappingResponse.class);
        TypeMapping mapping = ProductIndexDefinition.createIndexRequest("products").mappings();
        when(response.result()).thenReturn(Map.of("products", IndexMappingRecord.of(b -> b.mappings(mapping))));
        when(indices.getMapping(any(GetMappingRequest.class))).thenReturn(response);
        SearchResponse<Product> empty = SearchResponse.searchResponseOf(builder -> builder.took(1).timedOut(false)
                .shards(shards -> shards.total(1).successful(1).failed(0))
                .hits(hits -> hits.total(total -> total.value(0).relation(TotalHitsRelation.Eq)).hits(List.of())));
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenReturn(empty);
    }

    // ---------------------------------------------------------------- measurement helpers (pure)

    @Test
    void shapeOfAHandWrittenQueryIsCountedCorrectly() throws IOException {
        JsonNode query = JSON.readTree("""
                {"bool":{"must":[{"bool":{"should":[{"term":{"a":1}},{"match":{"f":{"max_expansions":50}}},
                {"match":{"g":{"max_expansions":7}}}]}}],"filter":[{"term":{"s":"x"}}]}}""");
        Map<String, Long> shape = shape(query);
        assertEquals(3, shape.get("clauses"));
        assertEquals(57, shape.get("fuzzyExpansions"));
        assertTrue(shape.get("maxDepth") >= 7);
        assertTrue(shape.get("jsonBytes") > 100);
    }

    // ---------------------------------------------------------------- scenarios

    @Test
    void oneWord() throws IOException {
        run("search.queryShape.1words", ONE_WORD);
    }

    @Test
    void fourWords() throws IOException {
        run("search.queryShape.4words", FOUR_WORDS);
    }

    @Test
    void twelveWords() throws IOException {
        run("search.queryShape.12words", TWELVE_WORDS);
    }

    @Test
    void clausesAndDepthDoNotDependOnTheNumberOfWords() throws IOException {
        Map<String, Long> one = measure(ONE_WORD);
        Map<String, Long> four = measure(FOUR_WORDS);
        Map<String, Long> twelve = measure(TWELVE_WORDS);
        for (String metric : List.of("clauses", "maxDepth")) {
            assertEquals(one.get(metric), four.get(metric), metric + " 1 vs 4 words");
            assertEquals(one.get(metric), twelve.get(metric), metric + " 1 vs 12 words");
        }
        assertTrue(one.get("clauses") >= 6, "text clauses found");
    }

    @AfterAll
    static void relativeRules() {
        PerfBudgets budgets = PerfBudgets.committed();
        budgets.writeProposalIfRequested();
        synchronized (RESULTS) {
            budgets.checkRelative(new TreeMap<>(RESULTS));
        }
        System.out.println(PerfReport.shared().table());
    }

    // ---------------------------------------------------------------- helpers

    private void run(String scenario, String query) throws IOException {
        Map<String, Long> metrics = Informational.timed(scenario, () -> {
            try {
                return measure(query);
            } catch (IOException e) {
                throw new IllegalStateException(e);
            }
        });
        synchronized (RESULTS) {
            RESULTS.put(scenario, metrics);
        }
        PerfBudgets.committed().check(scenario, metrics);
    }

    private Map<String, Long> measure(String query) throws IOException {
        service.searchProducts(query, 10, null, null);
        ArgumentCaptor<SearchRequest> captor = ArgumentCaptor.forClass(SearchRequest.class);
        verify(client, org.mockito.Mockito.atLeastOnce()).search(captor.capture(), eq(Product.class));
        SearchRequest request = captor.getValue();
        StringWriter writer = new StringWriter();
        try (JsonGenerator generator = MAPPER.jsonProvider().createGenerator(writer)) {
            ((JsonpSerializable) request.query()).serialize(generator, MAPPER);
        }
        Map<String, Long> shape = shape(JSON.readTree(writer.toString()));
        shape.put("size", (long) request.size());
        return shape;
    }

    /** Counts in a serialised query: largest {@code should} list, JSON nesting depth, expansions, bytes. */
    static Map<String, Long> shape(JsonNode query) {
        long[] clauses = {0};
        long[] expansions = {0};
        walkShould(query, clauses, expansions);
        Map<String, Long> metrics = new TreeMap<>();
        metrics.put("clauses", clauses[0]);
        metrics.put("maxDepth", (long) depth(query));
        metrics.put("fuzzyExpansions", expansions[0]);
        metrics.put("jsonBytes", (long) query.toString().getBytes(StandardCharsets.UTF_8).length);
        return metrics;
    }

    private static void walkShould(JsonNode node, long[] clauses, long[] expansions) {
        if (node.isObject()) {
            node.fields().forEachRemaining(entry -> {
                if ("should".equals(entry.getKey()) && entry.getValue().isArray()) {
                    clauses[0] = Math.max(clauses[0], entry.getValue().size());
                }
                if ("max_expansions".equals(entry.getKey()) && entry.getValue().isNumber()) {
                    expansions[0] += entry.getValue().asLong();
                }
                walkShould(entry.getValue(), clauses, expansions);
            });
        } else if (node.isArray()) {
            node.forEach(child -> walkShould(child, clauses, expansions));
        }
    }

    private static int depth(JsonNode node) {
        int deepest = 0;
        for (JsonNode child : node) {
            deepest = Math.max(deepest, depth(child));
        }
        return deepest + (node.isContainerNode() ? 1 : 0);
    }
}
