package at.htl.indooro.mcp;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpRequest;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

/** The endpoints of the backend that the tools use: GET, and one POST (import session). Path parts are typed. */
public class BackendClient {

    private static final Pattern ERROR_CODE = Pattern.compile("[A-Z][A-Z0-9_]{1,59}");

    private final Settings settings;
    private final TokenProvider tokens;
    private final Http http = new Http();
    private final ObjectMapper mapper = new ObjectMapper();

    public BackendClient(Settings settings, TokenProvider tokens) {
        this.settings = settings;
        this.tokens = tokens;
    }

    public JsonNode stores(String query, int size) {
        Map<String, Object> params = new LinkedHashMap<>();
        params.put("query", query);
        params.put("page", 0);
        params.put("size", size);
        return get("/api/stores", params);
    }

    public JsonNode readiness(UUID storeId) {
        return get("/api/stores/" + storeId + "/readiness", Map.of());
    }

    public JsonNode currentLayout(UUID storeId) {
        return get("/api/stores/" + storeId + "/layout/current", Map.of());
    }

    public JsonNode beacons(UUID storeId) {
        return get("/api/stores/" + storeId + "/beacons", Map.of());
    }

    public JsonNode products(UUID storeId, String query, Boolean routable, int page, int size) {
        Map<String, Object> params = new LinkedHashMap<>();
        params.put("storeId", storeId);
        params.put("q", query);
        params.put("routable", routable);
        params.put("page", page);
        params.put("size", size);
        return get("/api/admin/products", params);
    }

    public JsonNode product(UUID storeId, int productId) {
        return get("/api/admin/products/" + productId, Map.of("storeId", storeId));
    }

    /** The only write the adapter can make: an import session. It stores a plan and changes no product. */
    public JsonNode createImportSession(UUID storeId, JsonNode body) {
        return send("POST", "/api/stores/" + storeId + "/catalog/import-sessions", Map.of(), body.toString());
    }

    public JsonNode importRows(UUID storeId, String sessionId, int size) {
        return get("/api/stores/" + storeId + "/catalog/import-sessions/" + UUID.fromString(sessionId) + "/rows",
                Map.of("size", size));
    }

    private JsonNode get(String path, Map<String, Object> params) {
        return send("GET", path, params, null);
    }

    private JsonNode send(String method, String path, Map<String, Object> params, String body) {
        String query = params.entrySet().stream()
                .filter(e -> e.getValue() != null && !e.getValue().toString().isBlank())
                .map(e -> e.getKey() + "=" + URLEncoder.encode(e.getValue().toString(), StandardCharsets.UTF_8))
                .collect(Collectors.joining("&"));
        URI uri = URI.create(settings.backendUrl() + path + (query.isEmpty() ? "" : "?" + query));
        Http.Reply response = send(method, uri, body);
        if (response.statusCode() == 401) {
            tokens.invalidate();
            response = send(method, uri, body);
        }
        int status = response.statusCode();
        if (status != 200 && !(status == 201 && body != null)) {
            throw new BackendException(status, describe(status, response.body()));
        }
        try {
            return mapper.readTree(response.body());
        } catch (JsonProcessingException exception) {
            throw new BackendException(status, "The backend returned an unreadable answer.");
        }
    }

    private Http.Reply send(String method, URI uri, String body) {
        HttpRequest.Builder builder = HttpRequest.newBuilder(uri)
                .timeout(Http.TIMEOUT)
                .header("Accept", "application/json")
                .header("Authorization", "Bearer " + tokens.accessToken());
        HttpRequest request = (body == null ? builder.GET()
                : builder.header("Content-Type", "application/json")
                        .POST(HttpRequest.BodyPublishers.ofString(body, StandardCharsets.UTF_8))).build();
        return http.send(request, "The backend");
    }

    /**
     * Fixed texts only. The backend's free text ({@code detail}) is never passed on: it can contain names from the
     * database. The status and, if it is a plain code such as {@code VALIDATION_FAILED}, the backend error code stay.
     */
    private String describe(int status, String body) {
        return switch (status) {
            case 400 -> "The backend rejected the request (400)." + code(body);
            case 401 -> "The backend does not accept the sign-in of the configured user (401).";
            case 403 -> "Access denied (403): the signed-in user has no rights for this." + code(body);
            case 404 -> "Not found (404): the store, product or session does not exist or is not visible." + code(body);
            default -> status >= 500
                    ? "The backend failed (" + status + "). See the backend log."
                    : "Unexpected backend answer (" + status + ").";
        };
    }

    private String code(String body) {
        try {
            String code = mapper.readTree(body).path("code").asText("");
            return ERROR_CODE.matcher(code).matches() ? " Backend code: " + code + "." : "";
        } catch (JsonProcessingException exception) {
            return "";
        }
    }
}
