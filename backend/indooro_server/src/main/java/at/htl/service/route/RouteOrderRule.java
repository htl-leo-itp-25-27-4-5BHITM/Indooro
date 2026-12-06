package at.htl.service.route;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.io.InputStream;

/**
 * Limits and constants of the shopping route order (capability {@code shopping-route-order}).
 *
 * <p>Single source of truth: the classpath file {@value #RESOURCE}, repeated by {@code spatial/vectors/route-order.json}.
 * It is read once; a missing file or key fails fast with an {@link IllegalStateException}.
 */
public record RouteOrderRule(
        int maxStops,
        int maxCheckoutCandidates,
        int maxPasses,
        double minGainMeters,
        double nearestTieEpsilon,
        long maxMoveEvaluations,
        long maxRoutingCells
) {

    public static final String RESOURCE = "/routing/route-order-rule.json";

    private static final ObjectMapper JSON = new ObjectMapper();

    /** Values of the classpath resource. Declared after {@link #JSON}, which {@link #load()} needs. */
    public static final RouteOrderRule DEFAULT = load();

    public RouteOrderRule {
        if (maxStops < 1 || maxCheckoutCandidates < 1 || maxPasses < 1 || maxMoveEvaluations < 0 || maxRoutingCells < 1) {
            throw new IllegalStateException("Routenregel: Grenzwerte muessen positiv sein.");
        }
        if (!(minGainMeters >= 0) || !(nearestTieEpsilon >= 0)) {
            throw new IllegalStateException("Routenregel: minGainMeters und nearestTieEpsilon duerfen nicht negativ sein.");
        }
    }

    /** Copy with the keys of {@code overrides} replaced (test cases of the vector file). Null or empty keeps all. */
    public RouteOrderRule withOverrides(JsonNode overrides) {
        if (overrides == null || overrides.isNull() || overrides.isEmpty()) {
            return this;
        }
        return new RouteOrderRule(
                overrides.has("maxStops") ? overrides.get("maxStops").asInt() : maxStops,
                overrides.has("maxCheckoutCandidates") ? overrides.get("maxCheckoutCandidates").asInt() : maxCheckoutCandidates,
                overrides.has("maxPasses") ? overrides.get("maxPasses").asInt() : maxPasses,
                overrides.has("minGainMeters") ? overrides.get("minGainMeters").asDouble() : minGainMeters,
                overrides.has("nearestTieEpsilon") ? overrides.get("nearestTieEpsilon").asDouble() : nearestTieEpsilon,
                overrides.has("maxMoveEvaluations") ? overrides.get("maxMoveEvaluations").asLong() : maxMoveEvaluations,
                overrides.has("maxRoutingCells") ? overrides.get("maxRoutingCells").asLong() : maxRoutingCells);
    }

    private static RouteOrderRule load() {
        try (InputStream input = RouteOrderRule.class.getResourceAsStream(RESOURCE)) {
            if (input == null) {
                throw new IllegalStateException("Routenregel fehlt im Classpath: " + RESOURCE);
            }
            return parse(input);
        } catch (IOException unreadable) {
            throw new IllegalStateException("Routenregel " + RESOURCE + " kann nicht gelesen werden.", unreadable);
        }
    }

    /** Parses a rule document; every key is required. */
    static RouteOrderRule parse(InputStream input) throws IOException {
        JsonNode root = JSON.readTree(input);
        if (root == null || !root.isObject()) {
            throw new IllegalStateException("Routenregel: JSON-Objekt erwartet.");
        }
        return new RouteOrderRule(
                (int) integer(root, "maxStops"),
                (int) integer(root, "maxCheckoutCandidates"),
                (int) integer(root, "maxPasses"),
                number(root, "minGainMeters"),
                number(root, "nearestTieEpsilon"),
                integer(root, "maxMoveEvaluations"),
                integer(root, "maxRoutingCells"));
    }

    private static double number(JsonNode root, String key) {
        JsonNode value = root.get(key);
        if (value == null || !value.isNumber()) {
            throw new IllegalStateException("Routenregel: Schluessel " + key + " fehlt oder ist keine Zahl.");
        }
        return value.doubleValue();
    }

    private static long integer(JsonNode root, String key) {
        JsonNode value = root.get(key);
        if (value == null || !value.isIntegralNumber()) {
            throw new IllegalStateException("Routenregel: Schluessel " + key + " fehlt oder ist keine ganze Zahl.");
        }
        return value.longValue();
    }
}
