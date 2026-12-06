package at.htl.testsupport;

import java.io.IOException;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.util.List;
import java.util.Map;

/**
 * Port choices for backend tests, so that concurrent runs on one machine do not collide.
 * The HTTP test port is random through {@code %test.quarkus.http.test-port=0}; stub servers take
 * {@link #freePort()}; every test that needs a real OpenSearch resolves its port with
 * {@link #configuredOpenSearchPort()}.
 */
public final class TestPorts {

    public static final String ENV_SEARCH_QUALITY_PORT = "SEARCH_QUALITY_PORT";
    public static final String ENV_STORE_ISOLATION_PORT = "STORE_ISOLATION_OPENSEARCH_PORT";
    /** Not 9200, so that a developer's own OpenSearch is never touched by tests that create and delete indices. */
    private static final int DEFAULT_OPENSEARCH_PORT = 9201;

    private TestPorts() {
    }

    /** Asks the OS for a free loopback port. Small race between close and the caller's bind (milliseconds). */
    public static int freePort() throws IOException {
        try (ServerSocket socket = new ServerSocket(0, 1, InetAddress.getLoopbackAddress())) {
            return socket.getLocalPort();
        }
    }

    /**
     * Free port that stays the same for a given key within the JVM, also across class loaders. Needed where a
     * {@code QuarkusTestProfile} and the test class both read the port: Quarkus loads the profile and the test
     * class in different class loaders, so a plain static initialiser would run twice and yield two ports.
     */
    public static synchronized int sharedFreePort(String key) throws IOException {
        String property = "indooro.test.port." + key;
        String existing = System.getProperty(property);
        if (existing != null) {
            return Integer.parseInt(existing);
        }
        int port = freePort();
        System.setProperty(property, String.valueOf(port));
        return port;
    }

    /**
     * OpenSearch port: {@code SEARCH_QUALITY_PORT}, then {@code STORE_ISOLATION_OPENSEARCH_PORT}, then 9201.
     * Blank values are ignored; a value that is not a number from 1 to 65535 fails with the variable name.
     */
    public static int openSearchPort(Map<String, String> env) {
        for (String key : List.of(ENV_SEARCH_QUALITY_PORT, ENV_STORE_ISOLATION_PORT)) {
            String raw = env.get(key);
            if (raw != null && !raw.isBlank()) {
                return parse(key, raw.trim());
            }
        }
        return DEFAULT_OPENSEARCH_PORT;
    }

    /** Environment first, then system properties of the same names. */
    public static int configuredOpenSearchPort() {
        java.util.HashMap<String, String> merged = new java.util.HashMap<>();
        for (String key : List.of(ENV_SEARCH_QUALITY_PORT, ENV_STORE_ISOLATION_PORT)) {
            String value = System.getenv(key);
            if (value == null || value.isBlank()) value = System.getProperty(key);
            if (value != null) merged.put(key, value);
        }
        return openSearchPort(merged);
    }

    private static int parse(String name, String value) {
        int port;
        try {
            port = Integer.parseInt(value);
        } catch (NumberFormatException e) {
            throw new IllegalArgumentException(name + " must be a port number, got '" + value + "'");
        }
        if (port < 1 || port > 65535) {
            throw new IllegalArgumentException(name + " must be a port number from 1 to 65535, got '" + value + "'");
        }
        return port;
    }
}
