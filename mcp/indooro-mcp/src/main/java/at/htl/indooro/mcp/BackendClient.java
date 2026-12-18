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
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

/**
 * The endpoints of the backend that the tools use. Reads are GET; writes are POST, PUT, PATCH and DELETE of the
 * admin API. Path parts are typed (UUID, int), so a model-supplied value cannot change the path.
 */
public class BackendClient {

    private static final Pattern ERROR_CODE = Pattern.compile("[A-Z][A-Z0-9_]{1,59}");
    private static final Pattern DETAIL_CODE = Pattern.compile("^([A-Z][A-Z0-9_]{3,59}): ");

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

    /** Import session: stores a plan and changes no product. */
    public JsonNode createImportSession(UUID storeId, JsonNode body) {
        return send("POST", "/api/stores/" + storeId + "/catalog/import-sessions", Map.of(), body.toString());
    }

    public JsonNode importRows(UUID storeId, String sessionId, int size) {
        return get("/api/stores/" + storeId + "/catalog/import-sessions/" + UUID.fromString(sessionId) + "/rows",
                Map.of("size", size));
    }

    // ---- reads used by the write tools -----------------------------------------------------------------------

    public JsonNode store(UUID storeId) {
        return get("/api/stores/" + storeId, Map.of());
    }

    public JsonNode regions() {
        return get("/api/regions", Map.of());
    }

    public JsonNode beaconsList(String query) {
        Map<String, Object> params = new LinkedHashMap<>();
        params.put("query", query);
        return get("/api/beacons", params);
    }

    public JsonNode beacon(UUID beaconId) {
        return get("/api/beacons/" + beaconId, Map.of());
    }

    public JsonNode layoutVersions(UUID storeId) {
        return get("/api/stores/" + storeId + "/layout/versions", Map.of());
    }

    public JsonNode layoutVersion(UUID storeId, UUID layoutId) {
        return get("/api/stores/" + storeId + "/layout/versions/" + layoutId, Map.of());
    }

    public JsonNode importSession(UUID storeId, UUID sessionId) {
        return get("/api/stores/" + storeId + "/catalog/import-sessions/" + sessionId, Map.of());
    }

    public JsonNode offers(UUID storeId, int page, int size) {
        return get("/api/stores/" + storeId + "/offers", Map.of("state", "all", "page", page, "size", size));
    }

    public JsonNode category(int code) {
        return get("/api/categories/" + code, Map.of());
    }

    // ---- writes -------------------------------------------------------------------------------------------------

    /** What a write returned: the status, the JSON body (empty object for 201/204 without body) and the Location. */
    public record Written(int status, JsonNode body, String location) {

        /** The last path segment of Location, or null. Callers validate its shape. */
        public String locationId() {
            if (location == null) {
                return null;
            }
            String path = location.split("[?#]", 2)[0];
            return path.substring(path.lastIndexOf('/') + 1);
        }
    }

    public Written createStore(JsonNode body) {
        return write("POST", "/api/stores", Map.of(), body);
    }

    public Written updateStore(UUID storeId, JsonNode body) {
        return write("PUT", "/api/stores/" + storeId, Map.of(), body);
    }

    /** {@code action} is one of release, withdraw, archive. */
    public Written storeAction(UUID storeId, String action) {
        return write("PATCH", "/api/stores/" + storeId + "/" + action, Map.of(), null);
    }

    public Written upsertProduct(JsonNode body) {
        return write("POST", "/api/admin/products", Map.of(), body);
    }

    public Written deleteProduct(UUID storeId, int productId) {
        return write("DELETE", "/api/admin/products/" + productId, Map.of("storeId", storeId), null);
    }

    public Written applyImportSession(UUID storeId, UUID sessionId, JsonNode body) {
        return write("POST", "/api/stores/" + storeId + "/catalog/import-sessions/" + sessionId + "/apply",
                Map.of(), body);
    }

    public Written rollbackImportSession(UUID storeId, UUID sessionId) {
        return write("POST", "/api/stores/" + storeId + "/catalog/import-sessions/" + sessionId + "/rollback",
                Map.of(), null);
    }

    public Written discardImportSession(UUID storeId, UUID sessionId) {
        return write("DELETE", "/api/stores/" + storeId + "/catalog/import-sessions/" + sessionId, Map.of(), null);
    }

    public Written createBeacon(JsonNode body) {
        return write("POST", "/api/beacons", Map.of(), body);
    }

    public Written updateBeacon(UUID beaconId, JsonNode body) {
        return write("PUT", "/api/beacons/" + beaconId, Map.of(), body);
    }

    public Written assignBeacon(UUID beaconId, UUID storeId) {
        return write("POST", "/api/beacons/" + beaconId + "/assign", Map.of(),
                mapper.createObjectNode().put("storeId", storeId.toString()));
    }

    public Written releaseBeacon(UUID beaconId) {
        return write("POST", "/api/beacons/" + beaconId + "/release", Map.of(), null);
    }

    public Written archiveBeacon(UUID beaconId) {
        return write("PATCH", "/api/beacons/" + beaconId + "/archive", Map.of(), null);
    }

    public Written saveLayoutVersion(UUID storeId, JsonNode body) {
        return write("POST", "/api/stores/" + storeId + "/layout/versions", Map.of(), body);
    }

    public Written activateLayoutVersion(UUID storeId, UUID layoutId, JsonNode body) {
        return write("POST", "/api/stores/" + storeId + "/layout/versions/" + layoutId + "/activate", Map.of(), body);
    }

    public Written restoreLayoutVersion(UUID storeId, UUID layoutId, JsonNode body) {
        return write("POST", "/api/stores/" + storeId + "/layout/versions/" + layoutId + "/restore", Map.of(), body);
    }

    public Written createCategory(JsonNode body) {
        return write("POST", "/api/categories", Map.of("createOnly", true), body);
    }

    public Written updateCategory(int code, JsonNode body) {
        return write("PUT", "/api/categories/" + code, Map.of(), body);
    }

    public Written createOffer(UUID storeId, JsonNode body) {
        return write("POST", "/api/stores/" + storeId + "/offers", Map.of(), body);
    }

    public Written updateOffer(UUID storeId, UUID offerId, JsonNode body) {
        return write("PUT", "/api/stores/" + storeId + "/offers/" + offerId, Map.of(), body);
    }

    public Written withdrawOffer(UUID storeId, UUID offerId) {
        return write("POST", "/api/stores/" + storeId + "/offers/" + offerId + "/withdraw", Map.of(), null);
    }

    private JsonNode get(String path, Map<String, Object> params) {
        return send("GET", path, params, null);
    }

    private JsonNode send(String method, String path, Map<String, Object> params, String body) {
        Http.Reply response = exchange(method, path, params, body);
        int status = response.statusCode();
        if (status != 200 && !(status == 201 && body != null)) {
            throw new BackendException(status, describe(status, response.body()));
        }
        return parse(status, response.body());
    }

    /** A write: any 2xx counts; 201 and 204 may have no body. Other statuses become errors without backend text. */
    private Written write(String method, String path, Map<String, Object> params, JsonNode body) {
        Http.Reply response = exchange(method, path, params, body == null ? null : body.toString());
        int status = response.statusCode();
        if (status < 200 || status > 299) {
            throw new BackendException(status, describe(status, response.body()));
        }
        JsonNode parsed = response.body().isBlank() ? mapper.createObjectNode() : parse(status, response.body());
        return new Written(status, parsed, response.location());
    }

    private Http.Reply exchange(String method, String path, Map<String, Object> params, String body) {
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
        return response;
    }

    private JsonNode parse(int status, String body) {
        try {
            return mapper.readTree(body);
        } catch (JsonProcessingException exception) {
            throw new BackendException(status, "The backend returned an unreadable answer.");
        }
    }

    private Http.Reply send(String method, URI uri, String body) {
        HttpRequest.Builder builder = HttpRequest.newBuilder(uri)
                .timeout(Http.TIMEOUT)
                .header("Accept", "application/json")
                .header("Authorization", "Bearer " + tokens.accessToken());
        if (body != null) {
            builder.header("Content-Type", "application/json");
        }
        HttpRequest request = builder.method(method, body == null ? HttpRequest.BodyPublishers.noBody()
                : HttpRequest.BodyPublishers.ofString(body, StandardCharsets.UTF_8)).build();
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
            case 404 -> "Not found (404): the target does not exist or is not visible." + code(body);
            case 409 -> "Conflict (409): the backend refused the change in the current state." + code(body);
            case 422 -> "The backend rejected the content (422)." + code(body);
            default -> status >= 500
                    ? "The backend failed (" + status + "). See the backend log."
                    : "Unexpected backend answer (" + status + ").";
        };
    }

    /**
     * The backend's plain codes: {@code code} (such as CONFLICT) and, for import conflicts, the code the detail text
     * starts with (such as REJECTED_ROWS_PRESENT). Only text of the shape of a code is passed on.
     */
    private String code(String body) {
        try {
            JsonNode node = mapper.readTree(body);
            String code = node.path("code").asText("");
            StringBuilder out = new StringBuilder();
            if (ERROR_CODE.matcher(code).matches()) {
                out.append(" Backend code: ").append(code).append('.');
            }
            Matcher lead = DETAIL_CODE.matcher(node.path("detail").asText(""));
            if (lead.find()) {
                out.append(" Reason code: ").append(lead.group(1)).append('.');
            }
            return out.toString();
        } catch (JsonProcessingException exception) {
            return "";
        }
    }
}
