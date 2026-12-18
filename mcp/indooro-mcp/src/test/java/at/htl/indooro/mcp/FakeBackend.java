package at.htl.indooro.mcp;

import com.sun.net.httpserver.HttpServer;

import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/** Backend and Keycloak on one loopback port, answering with recorded responses. */
final class FakeBackend implements AutoCloseable {

    static final String MITTE = "e68af088-6931-45f7-abb0-c3e6368f6440";
    static final String LEER = "e9dc2ea4-dac9-425b-87e9-3fb42a5f83b1";

    record Answer(int status, String body, String location) {
        Answer(int status, String body) {
            this(status, body, null);
        }
    }

    final Map<String, Answer> answers = new ConcurrentHashMap<>();
    final List<String> requests = new ArrayList<>();
    final List<String> postBodies = new ArrayList<>();
    /** Every non-GET call to the API as {@code METHOD path body}. */
    final List<String> writes = new ArrayList<>();
    private final HttpServer server;

    FakeBackend() throws IOException {
        server = HttpServer.create(new InetSocketAddress(InetAddress.getByName("127.0.0.1"), 0), 0);
        server.createContext("/", exchange -> {
            String path = exchange.getRequestURI().getPath();
            String sent = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
            synchronized (requests) {
                requests.add(exchange.getRequestMethod() + " " + exchange.getRequestURI());
                if ("POST".equals(exchange.getRequestMethod()) && !path.contains("/protocol/")) {
                    postBodies.add(sent);
                }
                if (!"GET".equals(exchange.getRequestMethod()) && !path.contains("/protocol/")) {
                    writes.add(exchange.getRequestMethod() + " " + path + " " + sent);
                }
            }
            Answer answer = answers.get(exchange.getRequestMethod() + " " + path);
            if (answer == null) {
                answer = answers.getOrDefault(path, new Answer(404, "{\"detail\":\"unknown path\"}"));
            }
            byte[] body = answer.body().getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().add("Content-Type", "application/json");
            if (answer.location() != null) {
                exchange.getResponseHeaders().add("Location", answer.location());
            }
            exchange.sendResponseHeaders(answer.status(), body.length == 0 ? -1 : body.length);
            if (body.length > 0) {
                exchange.getResponseBody().write(body);
            }
            exchange.close();
        });
        server.start();
        ok("/realms/indooro/protocol/openid-connect/token",
                "{\"access_token\":\"token-1\",\"refresh_token\":\"refresh-1\",\"expires_in\":300}");
        ok("/api/stores", recorded("stores"));
        ok("/api/stores/" + MITTE + "/readiness", recorded("readiness-mitte"));
        ok("/api/stores/" + MITTE + "/layout/current", recorded("layout-mitte"));
        ok("/api/stores/" + MITTE + "/beacons", recorded("beacons-mitte"));
        ok("/api/stores/" + LEER + "/readiness", recorded("readiness-leer"));
        ok("/api/stores/" + LEER + "/layout/current", recorded("layout-leer"));
        ok("/api/stores/" + LEER + "/beacons", "[]");
        ok("/api/admin/products", recorded("products-mitte"));
        ok("/api/admin/products/9100011", recorded("product-mitte-9100011"));
        String sessions = "/api/stores/" + MITTE + "/catalog/import-sessions";
        answers.put(sessions, new Answer(201, recorded("import-session-created")));
        ok(sessions + "/5c0f3a9e-1b7d-4e55-9a41-2d6f8e3b7c10/rows", recorded("import-session-rows"));
    }

    /** An answer for one method and path, for example {@code answer("PATCH", path, 200, body)}. */
    void answer(String method, String path, int status, String body, String location) {
        answers.put(method + " " + path, new Answer(status, body, location));
    }

    void ok(String path, String body) {
        answers.put(path, new Answer(200, body));
    }

    String url() {
        return "http://127.0.0.1:" + server.getAddress().getPort();
    }

    Map<String, String> environment() {
        return Map.of("INDOORO_MCP_BACKEND_URL", url(), "INDOORO_MCP_KEYCLOAK_URL", url(),
                "INDOORO_MCP_CLIENT_SECRET", "test-client-secret",
                "INDOORO_MCP_USERNAME", "test-user", "INDOORO_MCP_PASSWORD", "test-password");
    }

    static String recorded(String name) {
        try (InputStream in = FakeBackend.class.getResourceAsStream("/recorded/" + name + ".json")) {
            return new String(in.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException exception) {
            throw new UncheckedIOException(exception);
        }
    }

    @Override
    public void close() {
        server.stop(0);
    }
}
