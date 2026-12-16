package at.htl.indooro.mcp;

import java.net.URI;
import java.net.URISyntaxException;
import java.util.Map;
import java.util.Set;

/**
 * Adapter configuration from the environment. Addresses must be loopback literals; secrets are never part of a
 * message or of {@link #toString()}.
 */
public record Settings(URI backendUrl, URI keycloakUrl, String realm, String clientId, String clientSecret,
                       String username, String password, boolean allowPrepare) {

    private static final Set<String> LOOPBACK_HOSTS = Set.of("localhost", "127.0.0.1", "[::1]");

    public static Settings from(Map<String, String> env) {
        return new Settings(
                loopback(env, "INDOORO_MCP_BACKEND_URL", "http://127.0.0.1:8080"),
                loopback(env, "INDOORO_MCP_KEYCLOAK_URL", "http://127.0.0.1:8180"),
                value(env, "INDOORO_MCP_REALM", "indooro"),
                value(env, "INDOORO_MCP_CLIENT_ID", "indooro-admin-web"),
                required(env, "INDOORO_MCP_CLIENT_SECRET"),
                required(env, "INDOORO_MCP_USERNAME"),
                required(env, "INDOORO_MCP_PASSWORD"),
                "true".equalsIgnoreCase(value(env, "INDOORO_MCP_ALLOW_PREPARE", "false")));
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
    private static URI loopback(Map<String, String> env, String name, String fallback) {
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
        return uri;
    }

    private static IllegalStateException rejected(String name) {
        return new IllegalStateException(name + " rejected: this proof of concept accepts only http(s) addresses "
                + "on localhost, 127.0.0.1 or [::1].");
    }

    @Override
    public String toString() {
        return "Settings[backendUrl=" + backendUrl + ", keycloakUrl=" + keycloakUrl + ", realm=" + realm + ", allowPrepare=" + allowPrepare + "]";
    }
}
