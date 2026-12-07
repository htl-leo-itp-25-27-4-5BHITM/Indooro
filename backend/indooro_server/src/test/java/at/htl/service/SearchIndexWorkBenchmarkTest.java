package at.htl.service;

import at.htl.perf.Informational;
import at.htl.perf.PerfBudgets;
import at.htl.perf.PerfOpenSearch;
import at.htl.perf.PerfReport;
import at.htl.perf.SyntheticCatalogue;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;

/**
 * Index token amplification and search result counts on a REAL OpenSearch, index {@code products_perf_test} only.
 *
 * <p>Lucene work counts ({@code luceneWork}) are NOT a gate: the determinism check of task 0.3 failed (the profile
 * counter {@code advance_count} differed between identical runs, see the README of the budget file). The work
 * scenarios therefore budget {@code hitsTotal} and the matching documents per query, which are exact for a fixed
 * corpus; they guard result loss and growth of the result sets, not scoring cost. Catalogues and queries are
 * synthetic; the numbers are no production numbers. Skipped without OpenSearch on a developer machine, failing
 * when {@code CI=true}.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class SearchIndexWorkBenchmarkTest {

    static final long SEED = 20261205L;
    static final Path DEMO_CATALOGUE = Path.of("../../demoproducts.ndjson");
    static final List<String> ANALYZED_FIELDS = List.of("name", "name.parts", "name.prefix", "name.compound");
    /** One query of every kind the shopper search sees; synthetic, spelled like the invented catalogue. */
    static final List<String> QUERIES = List.of(
            "Milch",                       // single word
            "Nudeln",                      // plural form
            "Mlich",                       // typo
            "Scho",                        // prefix while typing
            "wasser",                      // part of a compound
            "frische Milch",               // two words
            "Bio Joghurt mild",            // three words
            "Zzyzxqy",                     // no hit
            "Gemuesepfanne",               // category-like word that is also a product word
            "ALPENFROH",                   // brand-like upper-case token
            "500g",                        // numeric weight
            "frische Bio Vollmilch Schokolade ohne Zucker fuer Kinder im grossen Becher 500 g"); // 12 words

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final Map<String, Map<String, Long>> RESULTS = new TreeMap<>();

    private PerfOpenSearch os;
    private SearchRequestCapture capture;

    @BeforeAll
    void connect() throws IOException {
        os = PerfOpenSearch.connectOrSkip();
        capture = new SearchRequestCapture();
        PerfReport.shared().note("search.work.luceneWork",
                "not measured: Lucene profile counters were not deterministic (task 0.3)");
    }

    @AfterAll
    void cleanUp() throws IOException {
        if (os != null) {
            os.deleteQuietly(PerfOpenSearch.TEST_INDEX);
            os.close();
        }
        PerfBudgets budgets = PerfBudgets.committed();
        budgets.writeProposalIfRequested();
        synchronized (RESULTS) {
            budgets.checkRelative(new TreeMap<>(RESULTS));
        }
        System.out.println(PerfReport.shared().table());
    }

    // ---------------------------------------------------------------- scenarios

    @Test
    void analyzeDemoCatalogue() throws IOException {
        run("search.analyze.demo", Informational.timed("search.analyze.demo", () -> {
            try {
                return analyzeDemo();
            } catch (IOException e) {
                throw new IllegalStateException(e);
            }
        }));
    }

    @Test
    void work153() throws IOException {
        runWork(153);
    }

    @Test
    void work2000() throws IOException {
        runWork(2000);
    }

    @Test
    void work10000() throws IOException {
        runWork(10_000);
    }

    // ---------------------------------------------------------------- scenario bodies

    private Map<String, Long> analyzeDemo() throws IOException {
        List<String> names = demoNames();
        assertEquals(153, names.size(), "demo catalogue product count");
        os.recreateIndex(PerfOpenSearch.TEST_INDEX, ProductIndexDefinition.json());
        Map<String, Long> metrics = new TreeMap<>();
        long maxParts = 0;
        for (String field : ANALYZED_FIELDS) {
            long total = 0;
            for (String name : names) {
                ObjectNode body = JSON.createObjectNode().put("field", field).put("text", name);
                long tokens = os.call("POST", "/" + PerfOpenSearch.TEST_INDEX + "/_analyze", body.toString())
                        .path("tokens").size();
                total += tokens;
                if ("name.parts".equals(field)) {
                    maxParts = Math.max(maxParts, tokens);
                }
            }
            metrics.put("tokens." + (field.contains(".") ? field.substring(field.indexOf('.') + 1) : field), total);
        }
        metrics.put("maxTokensPerName.parts", maxParts);
        return metrics;
    }

    private void runWork(int count) throws IOException {
        String scenario = "search.work." + count;
        run(scenario, Informational.timed(scenario, () -> {
            try {
                return work(count);
            } catch (IOException e) {
                throw new IllegalStateException(e);
            }
        }));
    }

    private Map<String, Long> work(int count) throws IOException {
        String index = PerfOpenSearch.TEST_INDEX;
        os.recreateIndex(index, ProductIndexDefinition.json());
        List<SyntheticCatalogue.Product> products = SyntheticCatalogue.generate(count, SEED);
        for (int from = 0; from < products.size(); from += 500) {
            List<SyntheticCatalogue.Product> batch = products.subList(from, Math.min(products.size(), from + 500));
            JsonNode response = os.bulk(SyntheticCatalogue.bulkBody(index, batch));
            assertFalse(response.path("errors").asBoolean(), "bulk indexing reported errors");
        }
        os.call("POST", "/" + index + "/_refresh", null);
        os.call("POST", "/" + index + "/_forcemerge?max_num_segments=1", null);

        Map<String, Long> metrics = new TreeMap<>();
        long hitsTotal = 0;
        for (int q = 0; q < QUERIES.size(); q++) {
            ObjectNode body = JSON.createObjectNode();
            body.set("query", JSON.readTree(capture.queryJson(QUERIES.get(q), 10)));
            body.put("size", 10);
            body.put("track_total_hits", true);
            JsonNode response = os.call("POST", "/" + index + "/_search?request_cache=false", body.toString());
            long matches = response.path("hits").path("total").path("value").asLong(-1);
            assertEquals("eq", response.path("hits").path("total").path("relation").asText(), "exact hit count");
            metrics.put(String.format("matches.q%02d", q + 1), matches);
            hitsTotal += matches;
        }
        metrics.put("hitsTotal", hitsTotal);
        return metrics;
    }

    static List<String> demoNames() throws IOException {
        List<String> names = new ArrayList<>();
        for (String line : Files.readAllLines(DEMO_CATALOGUE)) {
            JsonNode node = JSON.readTree(line);
            if (node.has("name")) {
                names.add(node.get("name").asText());
            }
        }
        return names;
    }

    private static void run(String scenario, Map<String, Long> metrics) {
        synchronized (RESULTS) {
            RESULTS.put(scenario, metrics);
        }
        PerfBudgets.committed().check(scenario, metrics);
    }
}
