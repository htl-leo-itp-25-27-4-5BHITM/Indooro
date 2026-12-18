package at.htl.indooro.mcp;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.JsonNodeFactory;
import com.fasterxml.jackson.databind.node.ObjectNode;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Pattern;

/**
 * The read tools, independent of the MCP transport. They join and filter backend answers; verdicts and finding codes
 * come from the backend.
 */
public class ReadTools {

    static final int MAX_STORES = 50;
    static final int MAX_PRODUCTS = 50;
    static final int DEFAULT_PRODUCTS = 20;
    static final int MAX_FINDINGS = 50;
    static final int MAX_SHELVES = 150;
    static final int MAX_BEACONS = 100;
    static final int MAX_UNROUTABLE = 25;
    private static final int NAME_LENGTH = 120;
    private static final int MESSAGE_LENGTH = 240;
    private static final int CITY_LENGTH = 60;
    /** 32 hex characters, major and minor: longer than an ordinary code. */
    private static final int IDENTITY_KEY_LENGTH = 48;

    private static final Pattern UUID_PATTERN =
            Pattern.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

    /** Where a finding is fixed in the admin panel. A pointer, not a verdict; unknown codes get none. */
    private static final Map<String, String> NEXT_STEPS = Map.of(
            "NO_ACTIVE_LAYOUT", "Create and publish a layout for the store.",
            "PRODUCT_NO_SHELF", "Call find_unroutable_products, then correct the layout code or the shelf.",
            "TARGET_SHELF_WITHOUT_LABEL", "Give the shelf a label in the layout editor.",
            "SHELF_WITHOUT_PRODUCTS", "Check whether products are missing or the shelf code is wrong.",
            "LOW_BEACON_COVERAGE", "Call check_beacon_configuration and review beacon placement.",
            "NO_BEACONS", "Assign beacons to the store and place them in the layout.",
            "BEACON_ASSIGNED_NOT_PLACED", "Place the assigned beacon in the layout or remove the assignment.",
            "LAYOUT_BEACON_NOT_REGISTERED", "Register the beacon or remove it from the layout.",
            "BEACON_IDENTITY_MISMATCH", "Compare the placed beacon with its registration.",
            "BEACON_IDENTITY_DUPLICATE", "Give every beacon a unique UUID, major and minor.");

    private final BackendClient backend;
    private final JsonNodeFactory json = JsonNodeFactory.instance;

    public ReadTools(BackendClient backend) {
        this.backend = backend;
    }

    public ToolResult listStores(String query) {
        JsonNode page = backend.stores(query, MAX_STORES);
        ObjectNode data = json.objectNode();
        ArrayNode stores = data.putArray("stores");
        for (JsonNode store : page.path("content")) {
            ObjectNode entry = stores.addObject();
            copy(store, entry, "id", "storeCode", "status", "activeBeaconCount", "hasActiveLayout", "released");
            entry.put("name", Text.limit(store.path("name").asText(), NAME_LENGTH));
            if (store.hasNonNull("city")) {
                entry.put("city", Text.limit(store.path("city").asText(), CITY_LENGTH));
            }
        }
        long total = page.path("totalElements").asLong(stores.size());
        cut(data, total, stores.size());
        return new ToolResult(total + " store(s) visible to the signed-in user.", data);
    }

    public ToolResult checkStoreReadiness(String store) {
        UUID storeId = storeId(store);
        JsonNode report = backend.readiness(storeId);
        ObjectNode data = json.objectNode();
        copy(report, data, "storeId", "layoutId", "layoutVersionNo", "status", "blockingCount", "warningCount",
                "radius", "profile", "coverageComputed");
        numbers(report.path("counts"), data.putObject("counts"));

        Map<String, Integer> byCode = new LinkedHashMap<>();
        for (JsonNode finding : report.path("findings")) {
            byCode.merge(Text.code(finding.path("code").asText()), 1, Integer::sum);
        }
        ObjectNode codes = data.putObject("findingsByCode");
        byCode.forEach(codes::put);
        findings(data.putArray("findings"), report, code -> true, MAX_FINDINGS);
        cut(data, report.path("findings").size(), data.path("findings").size());
        ObjectNode steps = data.putObject("nextSteps");
        byCode.keySet().forEach(code -> {
            if (NEXT_STEPS.containsKey(code)) {
                steps.put(code, NEXT_STEPS.get(code));
            }
        });
        return new ToolResult("Readiness " + Text.code(report.path("status").asText()) + ": "
                + report.path("blockingCount").asInt() + " blocking, "
                + report.path("warningCount").asInt() + " warning(s).", data);
    }

    public ToolResult searchStoreProducts(String store, String query, Boolean routable, Integer page, Integer limit) {
        UUID storeId = storeId(store);
        int size = limit == null ? DEFAULT_PRODUCTS : Math.max(1, Math.min(limit, MAX_PRODUCTS));
        int pageNo = page == null ? 0 : Math.max(0, page);
        JsonNode result = backend.products(storeId, query, routable, pageNo, size);
        ObjectNode data = json.objectNode();
        data.put("storeId", storeId.toString());
        ArrayNode products = data.putArray("products");
        for (JsonNode product : result.path("content")) {
            ObjectNode entry = products.addObject();
            copy(product, entry, "id", "price", "layoutCode", "availability");
            entry.put("name", Text.limit(product.path("name").asText(), NAME_LENGTH));
        }
        long total = result.path("totalElements").asLong(products.size());
        data.put("page", pageNo);
        data.put("totalElements", total);
        data.put("truncated", (long) pageNo * size + products.size() < total);
        return new ToolResult(total + " product(s) match; " + products.size() + " on page " + pageNo + ".", data);
    }

    public ToolResult analyzeStoreLayout(String store) {
        UUID storeId = storeId(store);
        JsonNode response = backend.currentLayout(storeId);
        ObjectNode data = json.objectNode();
        data.put("storeId", storeId.toString());
        if (!hasActiveLayout(response)) {
            data.put("hasActiveLayout", false);
            return new ToolResult("The store has no active layout.", data);
        }
        data.put("hasActiveLayout", true);
        copy(response, data, "layoutId", "versionNo", "status", "activatedAt");
        JsonNode layout = response.path("layout");
        numbers(layout.path("gridSize"), data.putObject("gridSize"));

        Map<String, Integer> types = new LinkedHashMap<>();
        ArrayNode shelves = data.putArray("shelves");
        ArrayNode entrances = data.putArray("entrances");
        ArrayNode beacons = data.putArray("beacons");
        for (JsonNode element : layout.path("elements")) {
            String type = element.path("type").asText();
            types.merge(type, 1, Integer::sum);
            if ("shelf".equals(type) && shelves.size() < MAX_SHELVES) {
                ObjectNode shelf = shelves.addObject();
                shelf.put("code", Text.code(element.path("category").asText(null)));
                shelf.put("label", Text.limit(element.path("label").asText(null), NAME_LENGTH));
                copy(element, shelf, "meter", "x", "y", "width", "height");
            } else if ("entrance".equals(type) && entrances.size() < MAX_SHELVES) {
                copy(element, entrances.addObject(), "x", "y", "width", "height");
            } else if ("beacon".equals(type) && beacons.size() < MAX_BEACONS) {
                copy(element, beacons.addObject(), "beaconId", "identityKey", "x", "y");
            }
        }
        ObjectNode counts = data.putObject("elementCounts");
        types.forEach(counts::put);
        data.put("truncated", shelves.size() < types.getOrDefault("shelf", 0)
                || beacons.size() < types.getOrDefault("beacon", 0));
        return new ToolResult("Active layout version " + response.path("versionNo").asInt() + ": "
                + types.getOrDefault("shelf", 0) + " shelves, " + types.getOrDefault("entrance", 0)
                + " entrance(s), " + types.getOrDefault("beacon", 0) + " beacon(s).", data);
    }

    public ToolResult checkBeaconConfiguration(String store) {
        UUID storeId = storeId(store);
        JsonNode assignments = backend.beacons(storeId);
        JsonNode response = backend.currentLayout(storeId);
        JsonNode report = backend.readiness(storeId);
        boolean active = hasActiveLayout(response);

        Map<String, String> registered = new LinkedHashMap<>();
        for (JsonNode assignment : assignments) {
            if (assignment.path("isActive").asBoolean(true)) {
                registered.put(assignment.path("identityKey").asText(), assignment.path("beaconCode").asText());
            }
        }
        Map<String, JsonNode> placed = new LinkedHashMap<>();
        int placedWithoutIdentity = 0;
        if (active) {
            for (JsonNode element : response.path("layout").path("elements")) {
                if ("beacon".equals(element.path("type").asText())) {
                    String key = element.path("identityKey").asText("");
                    if (key.isEmpty()) {
                        placedWithoutIdentity++;
                    } else {
                        placed.put(key, element);
                    }
                }
            }
        }

        ObjectNode data = json.objectNode();
        data.put("storeId", storeId.toString());
        data.put("hasActiveLayout", active);
        data.put("registeredCount", registered.size());
        data.put("placedCount", placed.size() + placedWithoutIdentity);
        data.put("placedWithoutIdentityCount", placedWithoutIdentity);
        ArrayNode matched = data.putArray("registeredAndPlaced");
        ArrayNode notPlaced = data.putArray("registeredNotPlaced");
        registered.forEach((key, code) -> {
            ArrayNode target = placed.containsKey(key) ? matched : notPlaced;
            if (target.size() < MAX_BEACONS) {
                target.addObject().put("beaconCode", Text.code(code))
                        .put("identityKey", Text.code(key, IDENTITY_KEY_LENGTH));
            }
        });
        ArrayNode notRegistered = data.putArray("placedNotRegistered");
        placed.forEach((key, element) -> {
            if (!registered.containsKey(key) && notRegistered.size() < MAX_BEACONS) {
                copy(element, notRegistered.addObject(), "beaconId", "identityKey", "x", "y");
            }
        });
        findings(data.putArray("findings"), report,
                code -> code.contains("BEACON"), MAX_FINDINGS);
        data.put("truncated", registered.size() > MAX_BEACONS || placed.size() > MAX_BEACONS);
        return new ToolResult(registered.size() + " registered, " + (placed.size() + placedWithoutIdentity)
                + " placed, " + data.path("findings").size() + " beacon finding(s)"
                + (active ? "." : "; no active layout."), data);
    }

    public ToolResult findUnroutableProducts(String store) {
        UUID storeId = storeId(store);
        JsonNode report = backend.readiness(storeId);
        JsonNode response = backend.currentLayout(storeId);
        ObjectNode data = json.objectNode();
        data.put("storeId", storeId.toString());
        data.put("readinessStatus", Text.code(report.path("status").asText()));
        boolean active = hasActiveLayout(response);
        data.put("hasActiveLayout", active);
        ArrayNode products = data.putArray("products");
        if (!active) {
            data.put("totalElements", 0);
            data.put("truncated", false);
            return new ToolResult("The store has no active layout, so no product can be checked against shelves.",
                    data);
        }

        Set<String> shelfCodes = new LinkedHashSet<>();
        for (JsonNode element : response.path("layout").path("elements")) {
            if ("shelf".equals(element.path("type").asText()) && element.hasNonNull("category")) {
                String code = Text.code(element.path("category").asText());
                if (!Text.INVALID.equals(code)) {
                    shelfCodes.add(code);
                }
            }
        }
        List<JsonNode> affected = new ArrayList<>();
        for (JsonNode finding : report.path("findings")) {
            if ("PRODUCT_NO_SHELF".equals(finding.path("code").asText())) {
                affected.add(finding);
            }
        }
        for (JsonNode finding : affected.subList(0, Math.min(affected.size(), MAX_UNROUTABLE))) {
            ObjectNode entry = products.addObject();
            entry.put("code", "PRODUCT_NO_SHELF");
            int productId = finding.path("productId").asInt();
            entry.put("productId", productId);
            entry.put("name", productName(storeId, productId));
            String layoutCode = Text.code(finding.path("layoutCode").asText(""));
            entry.put("layoutCode", layoutCode);
            ArrayNode candidates = entry.putArray("candidateShelfCodes");
            String segment = layoutCode.split("/", 2)[0];
            shelfCodes.stream()
                    .filter(code -> !segment.isBlank() && code.split("/", 2)[0].equals(segment))
                    .sorted()
                    .limit(20)
                    .forEach(candidates::add);
            if (candidates.isEmpty()) {
                entry.put("note", "No shelf of the active layout shares the leading segment.");
            }
        }
        cut(data, affected.size(), products.size());
        return new ToolResult(affected.size() + " product(s) match no shelf of the active layout. Candidate codes are "
                + "facts about the layout, not a statement where a product stands.", data);
    }

    private String productName(UUID storeId, int productId) {
        try {
            return Text.limit(backend.product(storeId, productId).path("name").asText(null), NAME_LENGTH);
        } catch (BackendException exception) {
            if (exception.status() == 404) {
                return null;
            }
            throw exception;
        }
    }

    private void findings(ArrayNode target, JsonNode report, java.util.function.Predicate<String> wanted, int max) {
        for (JsonNode finding : report.path("findings")) {
            if (target.size() >= max) {
                return;
            }
            if (!wanted.test(finding.path("code").asText())) {
                continue;
            }
            ObjectNode entry = target.addObject();
            copy(finding, entry, "severity", "code", "productId", "layoutCode", "beaconCode", "elementId");
            entry.put("message", Text.limit(finding.path("message").asText(), MESSAGE_LENGTH));
        }
    }

    /** A UUID goes to the backend as it is (which checks access); a store code is looked up among visible stores. */
    private UUID storeId(String store) {
        String value = store == null ? "" : store.strip();
        if (UUID_PATTERN.matcher(value).matches()) {
            return UUID.fromString(value);
        }
        if (value.isEmpty()) {
            throw new BackendException(400, "Name a store by id or store code (see list_stores).");
        }
        for (JsonNode candidate : backend.stores(value, MAX_STORES).path("content")) {
            if (value.equalsIgnoreCase(candidate.path("storeCode").asText())) {
                return UUID.fromString(candidate.path("id").asText());
            }
        }
        throw new BackendException(404, "No store with code " + Text.limit(value, 60)
                + " is visible to the signed-in user (see list_stores).");
    }

    private static boolean hasActiveLayout(JsonNode layoutResponse) {
        // Without a published version the backend returns a default layout with a null layoutId.
        return layoutResponse.hasNonNull("layoutId");
    }

    private static void cut(ObjectNode data, long total, int shown) {
        data.put("totalElements", total);
        data.put("truncated", shown < total);
    }

    /**
     * Copies scalar values. Numbers and booleans as they are; text must have the shape of a code, else it is
     * replaced by {@link Text#INVALID}. Objects and arrays are not copied.
     */
    private static void copy(JsonNode source, ObjectNode target, String... fields) {
        for (String field : fields) {
            JsonNode value = source.get(field);
            if (value == null || value.isNull()) {
                continue;
            }
            if (value.isTextual()) {
                target.put(field, Text.code(value.asText(), "identityKey".equals(field) ? IDENTITY_KEY_LENGTH
                        : Text.CODE_LENGTH));
            } else if (value.isNumber() || value.isBoolean()) {
                target.set(field, value);
            }
        }
    }

    /** Copies the numeric members of a small object (counts, sizes); keys must have the shape of a code. */
    static void numbers(JsonNode source, ObjectNode target) {
        source.fields().forEachRemaining(entry -> {
            if (entry.getValue().isNumber() && !Text.INVALID.equals(Text.code(entry.getKey()))) {
                target.set(entry.getKey(), entry.getValue());
            }
        });
    }
}
