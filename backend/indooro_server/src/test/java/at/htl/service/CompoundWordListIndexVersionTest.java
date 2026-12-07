package at.htl.service;

import at.htl.testsupport.OpenSearchAvailability;
import at.htl.testsupport.TestPorts;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import org.junit.jupiter.api.AfterAll;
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
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * EP-110 scenario "Existing index keeps the old list": an index created before a word list change keeps the old
 * list until a new index version is created and activated. The list change is simulated with
 * {@link ProductIndexDefinition#injectCompoundWords} on the production index JSON (the committed file is read
 * only through {@link ProductIndexDefinition#json()}). Real OpenSearch, scratch indices only, never {@code products}.
 * Availability like {@link CompoundWordListAnalysisTest}: skipped locally without OpenSearch, a failure when {@code CI=true}.
 */
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class CompoundWordListIndexVersionTest {

    private static final String OLD_INDEX = "compound_list_version_test_1";
    private static final String NEW_INDEX = "compound_list_version_test_2";
    private static final String ALIAS = "compound_list_version_test";
    /** Not in the committed list; "wasser" is (stemmed to "wass"), so only the added word can make the difference. */
    private static final String NEW_PART = "zorkel";
    private static final String TOKEN = "zorkelwasser";
    private static final ObjectMapper JSON = new ObjectMapper();

    private final HttpClient http = HttpClient.newHttpClient();
    private boolean reachable;
    private String base;

    @BeforeAll
    void setUp() throws IOException, InterruptedException {
        int port = TestPorts.configuredOpenSearchPort();
        reachable = isReachable(port);
        OpenSearchAvailability.require(reachable, port, getClass().getSimpleName());
        base = "http://localhost:" + port;
        deleteScratch();
    }

    @AfterAll
    void tearDown() throws IOException, InterruptedException {
        if (reachable) {
            deleteScratch();
        }
    }

    @Test
    void indexCreatedBeforeAListChangeKeepsTheOldListUntilANewVersionIsActivated() throws Exception {
        assertFalse(ProductIndexDefinition.parseCompoundWords(
                new String(getClass().getResourceAsStream(ProductIndexDefinition.COMPOUND_WORDS_RESOURCE).readAllBytes(),
                        StandardCharsets.UTF_8)).contains(NEW_PART), "precondition: the committed list must not contain " + NEW_PART);

        // GIVEN an index created before the change, active behind the alias
        created(send("PUT", "/" + OLD_INDEX, ProductIndexDefinition.json()));
        send("POST", "/_aliases", "{\"actions\":[{\"add\":{\"index\":\"" + OLD_INDEX + "\",\"alias\":\"" + ALIAS + "\"}}]}");
        List<String> oldBefore = compoundTokens(ALIAS);
        assertTrue(oldBefore.contains("wass"), "the old list splits on a listed word (stem of wasser): " + oldBefore);
        assertFalse(oldBefore.contains(NEW_PART), "precondition: " + oldBefore);
        List<String> oldList = wordList(OLD_INDEX);

        // WHEN the word list changes (a new word is added)
        List<String> changed = new ArrayList<>(ProductIndexDefinition.parseCompoundWords(
                new String(getClass().getResourceAsStream(ProductIndexDefinition.COMPOUND_WORDS_RESOURCE).readAllBytes(),
                        StandardCharsets.UTF_8)));
        changed.add(NEW_PART);
        String changedJson = ProductIndexDefinition.injectCompoundWords(ProductIndexDefinition.json(), changed);

        // THEN the index is unchanged: stored list and analysis result are the old ones
        assertEquals(oldList, wordList(OLD_INDEX), "the stored word list of the existing index changed");
        assertFalse(compoundTokens(ALIAS).contains(NEW_PART), "the existing index picked up the new word");

        // ... until a new index version is created and activated
        created(send("PUT", "/" + NEW_INDEX, changedJson));
        assertFalse(compoundTokens(ALIAS).contains(NEW_PART), "creating a new version alone must not change the alias target");
        assertFalse(compoundTokens(OLD_INDEX).contains(NEW_PART), "the old version changed when the new one was created");
        assertTrue(compoundTokens(NEW_INDEX).contains(NEW_PART), "the new version must use the changed list");
        send("POST", "/_aliases", "{\"actions\":[{\"remove\":{\"index\":\"" + OLD_INDEX + "\",\"alias\":\"" + ALIAS + "\"}},"
                + "{\"add\":{\"index\":\"" + NEW_INDEX + "\",\"alias\":\"" + ALIAS + "\"}}]}");
        assertTrue(compoundTokens(ALIAS).contains(NEW_PART), "after activation the alias must use the changed list");
        assertEquals(oldList, wordList(OLD_INDEX), "the old version must stay unchanged after the activation");
    }

    // ---- helpers ----

    private List<String> compoundTokens(String target) throws IOException, InterruptedException {
        ObjectNode body = JSON.createObjectNode();
        body.put("field", "name.compound");
        body.put("text", TOKEN);
        JsonNode root = JSON.readTree(send("POST", "/" + target + "/_analyze", JSON.writeValueAsString(body)));
        assertTrue(root.has("tokens"), "_analyze failed: " + root);
        List<String> tokens = new ArrayList<>();
        root.path("tokens").forEach(t -> tokens.add(t.path("token").asText()));
        return tokens;
    }

    private List<String> wordList(String index) throws IOException, InterruptedException {
        JsonNode root = JSON.readTree(send("GET", "/" + index + "/_settings", null));
        JsonNode list = root.path(index).path("settings").path("index").path("analysis").path("filter")
                .path(ProductIndexDefinition.DECOMPOUND_FILTER).path("word_list");
        assertTrue(list.isArray() && list.size() > 0, "no stored word list in " + index + ": " + root);
        List<String> words = new ArrayList<>();
        list.forEach(w -> words.add(w.asText()));
        return words;
    }

    private static void created(String response) throws IOException {
        assertTrue(JSON.readTree(response).path("acknowledged").asBoolean(), "index not created: " + response);
    }

    private void deleteScratch() throws IOException, InterruptedException {
        send("DELETE", "/" + OLD_INDEX, null);
        send("DELETE", "/" + NEW_INDEX, null);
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
