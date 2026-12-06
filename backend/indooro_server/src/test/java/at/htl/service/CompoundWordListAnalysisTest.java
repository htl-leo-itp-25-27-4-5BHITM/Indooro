package at.htl.service;

import at.htl.model.Product;
import at.htl.testsupport.TestPorts;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * EP-110: the AUTHORITY for the decompounder behaviour. The index is created from
 * {@link ProductIndexDefinition#json()} (the production settings with the committed word list) in a scratch index
 * and the real Lucene {@code dictionary_decompounder} is asked through {@code _analyze}. It checks that
 * <ul>
 *   <li>the Java model {@link DictionaryDecompounderModel} emits exactly what Lucene emits for every fixture and
 *       catalogue token (so the fast test {@link CompoundWordListTest} cannot drift),</li>
 *   <li>no catalogue product name gets a sub-word outside the fixture parts of its tokens, with the real
 *       tokenisation of the index chain (including {@code word_delimiter_graph} catenation),</li>
 *   <li>the subfield {@code name.compound} indexes "Mineralwasser" with the tokens of its parts.</li>
 * </ul>
 * Availability like {@code SearchQualityTest}: skipped locally without OpenSearch, a failure when {@code CI=true}.
 * Start (OpenSearch locally, port variable {@code SEARCH_QUALITY_PORT}, then {@code STORE_ISOLATION_OPENSEARCH_PORT}, default 9201):
 * <pre>
 * SEARCH_QUALITY_PORT=9201 ./mvnw -B test -Dtest=CompoundWordListAnalysisTest
 * </pre>
 * Writes only to the scratch index {@code compound_wordlist_analysis_test}, never to {@code products}.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class CompoundWordListAnalysisTest {

    private static final String INDEX = "compound_wordlist_analysis_test";
    /** The index chain of {@code de_compound_index} without the stemmer, with and without the decompounder. */
    private static final List<String> CHAIN_BEFORE = List.of("lowercase", "de_wdg", "german_normalization", "de_fold");
    private static final ObjectMapper JSON = new ObjectMapper();

    private final HttpClient http = HttpClient.newHttpClient();
    private boolean reachable;
    private String base;

    @BeforeAll
    void setUp() throws IOException, InterruptedException {
        int port = TestPorts.configuredOpenSearchPort();
        reachable = isReachable(port);
        if (!reachable) {
            if ("true".equalsIgnoreCase(System.getenv("CI"))) {
                fail("OpenSearch not reachable on localhost:" + port
                        + " - CompoundWordListAnalysisTest must not be skipped in CI. Check the OpenSearch service of job backend-test.");
            }
            Assumptions.assumeTrue(false, "OpenSearch not reachable - CompoundWordListAnalysisTest skipped (localhost:" + port + ")");
        }
        base = "http://localhost:" + port;
        send("DELETE", "/" + INDEX, null);
        JsonNode created = JSON.readTree(send("PUT", "/" + INDEX, ProductIndexDefinition.json()));
        assertTrue(created.path("acknowledged").asBoolean(), "index not created: " + created);
    }

    @AfterAll
    void tearDown() throws IOException, InterruptedException {
        if (reachable) {
            send("DELETE", "/" + INDEX, null);
        }
    }

    @Test
    void luceneEmitsExactlyWhatTheModelEmitsForEveryFixtureAndCatalogueToken() throws Exception {
        Set<String> words = CompoundFixture.wordList();
        Set<String> tokens = new TreeSet<>(CompoundFixture.catalogueTokens());
        CompoundFixture.lines().forEach(l -> tokens.add(l.token()));
        tokens.addAll(CompoundFixture.compoundQueryTokens());
        List<String> problems = new ArrayList<>();
        for (String token : tokens) {
            Set<String> lucene = new TreeSet<>(analyzeKeyword(token, true));
            lucene.remove(token);
            Set<String> model = new TreeSet<>(DictionaryDecompounderModel.subWords(token, words));
            if (!lucene.equals(model)) {
                problems.add(token + ": lucene " + lucene + " model " + model);
            }
        }
        assertTrue(problems.isEmpty(), "the model differs from Lucene (fix the model): " + problems);
    }

    @Test
    void everyFixtureLineIsReproducedByLucene() throws Exception {
        List<String> problems = new ArrayList<>();
        for (CompoundFixture.Line line : CompoundFixture.lines()) {
            Set<String> lucene = new TreeSet<>(analyzeKeyword(line.token(), true));
            lucene.remove(line.token());
            Set<String> expected = new TreeSet<>(line.listedParts());
            if (!lucene.equals(expected)) {
                problems.add(line.token() + ": lucene " + lucene + " fixture " + expected);
            }
        }
        assertTrue(problems.isEmpty(), "fixture lines Lucene does not reproduce: " + problems);
    }

    @Test
    void noCatalogueTokenOfEightOrMoreLettersGetsASubWordOutsideItsFixtureParts() throws Exception {
        Map<String, CompoundFixture.Line> lines = CompoundFixture.byToken();
        List<String> problems = new ArrayList<>();
        for (String token : CompoundFixture.catalogueTokens()) {
            if (token.length() < DictionaryDecompounderModel.MIN_WORD_SIZE) continue;
            Set<String> allowed = new LinkedHashSet<>(lines.containsKey(token) ? lines.get(token).listedParts() : List.of());
            for (String sub : analyzeKeyword(token, true)) {
                if (!sub.equals(token) && !allowed.contains(sub)) problems.add(token + " -> " + sub);
            }
        }
        assertTrue(problems.isEmpty(), "accidental sub-words in the real filter: " + problems);
    }

    /** The same rule with the real tokenisation of the index chain (whitespace, word_delimiter_graph catenation). */
    @Test
    void noCatalogueNameGetsASubTokenOutsideTheFixturePartsOfItsRealTokens() throws Exception {
        Map<String, CompoundFixture.Line> lines = CompoundFixture.byToken();
        List<String> problems = new ArrayList<>();
        for (Product product : SearchQualityData.loadCatalog()) {
            String name = product.getName();
            if (name == null) continue;
            Set<String> plain = new LinkedHashSet<>(analyzeChain(name, false));
            Set<String> allowed = new LinkedHashSet<>(plain);
            for (String token : plain) {
                if (lines.containsKey(token)) allowed.addAll(lines.get(token).listedParts());
            }
            for (String token : analyzeChain(name, true)) {
                if (!allowed.contains(token)) problems.add(product.getId() + " " + name + " -> " + token);
            }
        }
        assertTrue(problems.isEmpty(), "accidental sub-tokens in product names: " + problems);
    }

    @Test
    void nameCompoundIndexesMineralwasserWithTheTokensOfItsParts() throws Exception {
        List<String> tokens = fieldTokens("name.compound", "Mineralwasser");
        assertTrue(tokens.containsAll(fieldTokens("name.compound", "mineral")), tokens.toString());
        assertTrue(tokens.containsAll(fieldTokens("name.compound", "wasser")), tokens.toString());
        assertTrue(tokens.size() >= 3, "whole token plus two parts: " + tokens);
    }

    // ---- helpers ----

    /** Analyses one already normalised token as a single term, with or without {@code de_decompound}. */
    private List<String> analyzeKeyword(String token, boolean withDecompound) throws IOException, InterruptedException {
        List<String> filters = new ArrayList<>(List.of("lowercase", "german_normalization", "de_fold"));
        if (withDecompound) filters.add("de_decompound");
        return analyze(token, "keyword", filters);
    }

    /** Analyses a product name with the index chain minus the stemmer. */
    private List<String> analyzeChain(String name, boolean withDecompound) throws IOException, InterruptedException {
        List<String> filters = new ArrayList<>(CHAIN_BEFORE);
        if (withDecompound) filters.add("de_decompound");
        return analyze(name, "whitespace", filters);
    }

    private List<String> analyze(String text, String tokenizer, List<String> filters) throws IOException, InterruptedException {
        ObjectNode body = JSON.createObjectNode();
        body.put("text", text);
        body.put("tokenizer", tokenizer);
        ArrayNode filter = body.putArray("filter");
        filters.forEach(filter::add);
        return tokens(send("POST", "/" + INDEX + "/_analyze", JSON.writeValueAsString(body)));
    }

    private List<String> fieldTokens(String field, String text) throws IOException, InterruptedException {
        ObjectNode body = JSON.createObjectNode();
        body.put("field", field);
        body.put("text", text);
        return tokens(send("POST", "/" + INDEX + "/_analyze", JSON.writeValueAsString(body)));
    }

    private static List<String> tokens(String response) throws IOException {
        JsonNode root = JSON.readTree(response);
        if (!root.has("tokens")) {
            throw new IllegalStateException("_analyze failed: " + response);
        }
        List<String> tokens = new ArrayList<>();
        root.path("tokens").forEach(t -> tokens.add(t.path("token").asText()));
        return tokens;
    }

    private String send(String method, String path, String body) throws IOException, InterruptedException {
        HttpRequest.Builder builder = HttpRequest.newBuilder(URI.create(base + path)).header("Content-Type", "application/json");
        builder.method(method, body == null ? HttpRequest.BodyPublishers.noBody()
                : HttpRequest.BodyPublishers.ofString(body, StandardCharsets.UTF_8));
        return http.send(builder.build(), HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8)).body();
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
