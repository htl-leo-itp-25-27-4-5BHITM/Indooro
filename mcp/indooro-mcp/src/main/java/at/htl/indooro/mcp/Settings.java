package at.htl.indooro.mcp;

import java.net.InetAddress;
import java.net.URI;
import java.net.URISyntaxException;
import java.net.UnknownHostException;
import java.util.Map;
import java.util.Set;

/**
 * Adapter configuration from the environment. Addresses must be loopback names or literals and must resolve to
 * loopback addresses only; secrets are never part of a message or of {@link #toString()}.
 */
public record Settings(URI backendUrl, URI keycloakUrl, String realm, String clientId, String clientSecret,
                       String username, String password, boolean allowPrepare, int prepareLimit,
                       WriteLevel writeLevel) {

    /** How many prepared import sessions one adapter start may create (the backend keeps only 3 open per store). */
    static final int DEFAULT_PREPARE_LIMIT = 1;
    static final int MAX_PREPARE_LIMIT = 3;
    static final String PREPARE_TOOL = "prepare_product_import";

    private static final Set<String> LOOPBACK_HOSTS = Set.of("localhost", "127.0.0.1", "[::1]");

    /** Resolves a host name to all its addresses; replaceable in tests. */
    @FunctionalInterface
    interface Resolver {
        InetAddress[] resolve(String host) throws UnknownHostException;
    }

    public static Settings from(Map<String, String> env) {
        return from(env, InetAddress::getAllByName);
    }

    static Settings from(Map<String, String> env, Resolver resolver) {
        return new Settings(
                loopback(env, "INDOORO_MCP_BACKEND_URL", "http://127.0.0.1:8080", resolver),
                loopback(env, "INDOORO_MCP_KEYCLOAK_URL", "http://127.0.0.1:8180", resolver),
                value(env, "INDOORO_MCP_REALM", "indooro"),
                value(env, "INDOORO_MCP_CLIENT_ID", "indooro-admin-web"),
                required(env, "INDOORO_MCP_CLIENT_SECRET"),
                required(env, "INDOORO_MCP_USERNAME"),
                required(env, "INDOORO_MCP_PASSWORD"),
                "true".equalsIgnoreCase(value(env, "INDOORO_MCP_ALLOW_PREPARE", "false")),
                prepareLimit(env),
                WriteLevel.parse(env.get("INDOORO_MCP_WRITE_LEVEL")));
    }

    /** Invalid values fall back to the default; values above the maximum are cut to 3. */
    private static int prepareLimit(Map<String, String> env) {
        String raw = value(env, "INDOORO_MCP_PREPARE_LIMIT", Integer.toString(DEFAULT_PREPARE_LIMIT));
        try {
            return Math.max(1, Math.min(Integer.parseInt(raw), MAX_PREPARE_LIMIT));
        } catch (NumberFormatException exception) {
            return DEFAULT_PREPARE_LIMIT;
        }
    }

    /**
     * Whether a tool is available. Read tools always are. A write tool needs its level; {@code prepare_product_import}
     * is also available with the older switch {@code INDOORO_MCP_ALLOW_PREPARE=true} when the level is off.
     */
    public boolean permits(String tool) {
        WriteLevel required = WriteLevel.REQUIRED.get(tool);
        if (required == null) {
            return true;
        }
        if (PREPARE_TOOL.equals(tool) && allowPrepare) {
            return true;
        }
        return writeLevel.atLeast(required);
    }

    private static String value(Map<String, String> env, String name, String fallback) {
        String value = env.get(name);
        return value == null || value.isBlank() ? fallback : value.strip();
    }

    private static String required(Map<String, String> env, String name) {
        String value = env.get(name);
        if (value == null || value.isBlank()) {
            throw new IllegalStateException("Environment variable " + name + " is required.");
        }
        return value;
    }

    /** The message names the variable only: a URL can carry credentials. */
    private static URI loopback(Map<String, String> env, String name, String fallback, Resolver resolver) {
        String raw = value(env, name, fallback);
        URI uri;
        try {
            uri = new URI(raw.endsWith("/") ? raw.substring(0, raw.length() - 1) : raw);
        } catch (URISyntaxException exception) {
            throw rejected(name);
        }
        boolean http = "http".equals(uri.getScheme()) || "https".equals(uri.getScheme());
        if (!http || uri.getUserInfo() != null || uri.getQuery() != null || uri.getFragment() != null
                || uri.getHost() == null || !LOOPBACK_HOSTS.contains(uri.getHost())) {
            throw rejected(name);
        }
        // The name check is not enough: a name from the allowlist (localhost) could be made to resolve elsewhere.
        try {
            InetAddress[] addresses = resolver.resolve(uri.getHost());
            if (addresses.length == 0) {
                throw rejected(name);
            }
            for (InetAddress address : addresses) {
                if (!address.isLoopbackAddress()) {
                    throw rejected(name);
                }
            }
        } catch (UnknownHostException exception) {
            throw rejected(name);
        }
        return uri;
    }

    private static IllegalStateException rejected(String name) {
        return new IllegalStateException(name + " rejected: this proof of concept accepts only http(s) addresses "
                + "on localhost, 127.0.0.1 or [::1].");
    }

    @Override
    public String toString() {
        return "Settings[backendUrl=" + backendUrl + ", keycloakUrl=" + keycloakUrl + ", realm=" + realm + ", allowPrepare=" + allowPrepare
                + ", prepareLimit=" + prepareLimit + ", writeLevel=" + writeLevel + "]";
    }
}
