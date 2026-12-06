package at.htl.perf;

import at.htl.testsupport.TestPorts;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.apache.http.HttpHost;
import org.junit.jupiter.api.Assumptions;
import org.opensearch.client.Request;
import org.opensearch.client.Response;
import org.opensearch.client.ResponseException;
import org.opensearch.client.RestClient;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.Map;

/**
 * Connection of the benchmark classes to a real OpenSearch on {@code localhost}. Port: {@link TestPorts}
 * (variables {@code SEARCH_QUALITY_PORT}, then {@code STORE_ISOLATION_OPENSEARCH_PORT}, which CI sets). Only the
 * index {@value #TEST_INDEX} is ever created or deleted, never {@code products}. Unreachable: skipped locally,
 * failed when {@code CI=true}.
 */
public final class PerfOpenSearch implements AutoCloseable {

    public static final String TEST_INDEX = "products_perf_test";
    public static final String EXPECTED_VERSION = "2.9.0";
    private static final ObjectMapper JSON = new ObjectMapper();

    public enum Decision { PROCEED, SKIP, FAIL }

    private final RestClient client;
    private final int port;
    private final String version;

    private PerfOpenSearch(RestClient client, int port, String version) {
        this.client = client;
        this.port = port;
        this.version = version;
    }

    /** Pure decision of the availability rule. */
    public static Decision decide(boolean reachable, Map<String, String> env) {
        if (reachable) {
            return Decision.PROCEED;
        }
        return "true".equalsIgnoreCase(env.get("CI")) ? Decision.FAIL : Decision.SKIP;
    }

    public static String unreachableMessage(int port) {
        return "no OpenSearch on localhost:" + port + " (variable SEARCH_QUALITY_PORT or STORE_ISOLATION_OPENSEARCH_PORT);"
                + " the performance scenarios on a real OpenSearch need OpenSearch " + EXPECTED_VERSION;
    }

    /** Index names other than the test index are refused. */
    public static String requireTestIndex(String name) {
        if (!TEST_INDEX.equals(name)) {
            throw new IllegalArgumentException("performance benchmarks may only use the index " + TEST_INDEX
                    + ", not '" + name + "'");
        }
        return name;
    }

    /**
     * Connects, or skips the calling test (developer machine), or fails it ({@code CI=true}). The cluster
     * version goes into the report; a different version is a note, not a failure.
     */
    public static PerfOpenSearch connectOrSkip() throws IOException {
        int port = TestPorts.configuredOpenSearchPort();
        Decision decision = decide(isReachable("localhost", port), System.getenv());
        if (decision == Decision.FAIL) {
            throw new AssertionError(unreachableMessage(port));
        }
        if (decision == Decision.SKIP) {
            Assumptions.abort("skipped: " + unreachableMessage(port));
        }
        RestClient client = RestClient.builder(new HttpHost("localhost", port, "http")).build();
        PerfOpenSearch os = new PerfOpenSearch(client, port, "?");
        String version = os.call("GET", "/", null).path("version").path("number").asText("?");
        PerfReport.shared().note("opensearch.version", version);
        if (!EXPECTED_VERSION.equals(version)) {
            PerfReport.shared().note("opensearch.versionWarning", "budgets are recorded for " + EXPECTED_VERSION
                    + ", this cluster is " + version);
        }
        return new PerfOpenSearch(client, port, version);
    }

    public int port() {
        return port;
    }

    public String version() {
        return version;
    }

    /** Creates the test index from the production definition, after deleting a leftover one. */
    public void recreateIndex(String index, String indexJson) throws IOException {
        requireTestIndex(index);
        deleteQuietly(index);
        call("PUT", "/" + index, indexJson);
    }

    public void deleteQuietly(String index) {
        requireTestIndex(index);
        try {
            call("DELETE", "/" + index, null);
        } catch (IOException ignored) {
            // not there
        }
    }

    /** JSON in, JSON out, via the low-level REST client. */
    public JsonNode call(String method, String path, String body) throws IOException {
        Request request = new Request(method, path);
        if (body != null) {
            request.setJsonEntity(body);
        }
        return read(request);
    }

    /** Bulk body as NDJSON. */
    public JsonNode bulk(String ndjson) throws IOException {
        Request request = new Request("POST", "/_bulk");
        request.setEntity(new org.apache.http.entity.StringEntity(ndjson, org.apache.http.entity.ContentType.create(
                "application/x-ndjson", StandardCharsets.UTF_8)));
        return read(request);
    }

    private JsonNode read(Request request) throws IOException {
        try {
            Response response = client.performRequest(request);
            return JSON.readTree(response.getEntity().getContent());
        } catch (ResponseException e) {
            throw new IOException(request.getMethod() + " " + request.getEndpoint() + " failed: "
                    + e.getResponse().getStatusLine() + " " + new String(
                    e.getResponse().getEntity().getContent().readAllBytes(), StandardCharsets.UTF_8), e);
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

    @Override
    public void close() throws IOException {
        client.close();
    }
}
