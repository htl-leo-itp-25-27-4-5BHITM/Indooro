package at.htl.admin.readiness;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.io.InputStream;

/**
 * Thresholds of the reachability check, loaded from the classpath file {@value #RESOURCE}. The same values
 * are in the {@code rule} block of {@code spatial/vectors/reachability.json}. A missing or invalid file fails
 * fast with an {@link IllegalStateException}. All values are provisional (no real store has been surveyed).
 */
record ReachabilityRule(
        int minIsolatedRegionCells,
        double minAisleWidthM,
        double aisleCorridorMinLengthM,
        int aisleMinGroupSubCells,
        double subCellSizeM,
        long maxCells,
        double maxAisleGridAreaM2
) {

    static final String RESOURCE = "/readiness/reachability-rule.json";

    private static final ObjectMapper JSON = new ObjectMapper();

    static final ReachabilityRule DEFAULT = load();

    ReachabilityRule {
        if (minIsolatedRegionCells < 1) {
            throw new IllegalStateException("Erreichbarkeitsregel: minIsolatedRegionCells muss mindestens 1 sein.");
        }
        if (!(minAisleWidthM > 0) || !(aisleCorridorMinLengthM > 0)) {
            throw new IllegalStateException("Erreichbarkeitsregel: minAisleWidthM und aisleCorridorMinLengthM muessen groesser als 0 sein.");
        }
        if (aisleMinGroupSubCells < 1) {
            throw new IllegalStateException("Erreichbarkeitsregel: aisleMinGroupSubCells muss mindestens 1 sein.");
        }
        if (!(subCellSizeM > 0) || subCellSizeM > 1 || Math.abs(1.0 / subCellSizeM - Math.rint(1.0 / subCellSizeM)) > 1e-9) {
            throw new IllegalStateException("Erreichbarkeitsregel: subCellSizeM muss 1 durch eine ganze Zahl teilen.");
        }
        if (maxCells < 1 || !(maxAisleGridAreaM2 > 0)) {
            throw new IllegalStateException("Erreichbarkeitsregel: maxCells und maxAisleGridAreaM2 muessen groesser als 0 sein.");
        }
    }

    /** Sub-cells per metre edge (4 for 0.25 m). */
    int subdivision() {
        return (int) Math.round(1.0 / subCellSizeM);
    }

    private static ReachabilityRule load() {
        try (InputStream input = ReachabilityRule.class.getResourceAsStream(RESOURCE)) {
            if (input == null) {
                throw new IllegalStateException("Erreichbarkeitsregel fehlt im Classpath: " + RESOURCE);
            }
            return parse(input);
        } catch (IOException unreadable) {
            throw new IllegalStateException("Erreichbarkeitsregel " + RESOURCE + " kann nicht gelesen werden.", unreadable);
        }
    }

    /** Parses and validates a rule document. Throws {@link IllegalStateException} on any problem. */
    static ReachabilityRule parse(InputStream input) {
        JsonNode root;
        try {
            root = JSON.readTree(input);
        } catch (IOException invalidJson) {
            throw new IllegalStateException("Erreichbarkeitsregel ist kein gueltiges JSON: " + invalidJson.getMessage(), invalidJson);
        }
        if (root == null || !root.isObject()) {
            throw new IllegalStateException("Erreichbarkeitsregel muss ein JSON-Objekt sein.");
        }
        return new ReachabilityRule(
                (int) integer(root, "minIsolatedRegionCells"),
                number(root, "minAisleWidthM"),
                number(root, "aisleCorridorMinLengthM"),
                (int) integer(root, "aisleMinGroupSubCells"),
                number(root, "subCellSizeM"),
                integer(root, "maxCells"),
                number(root, "maxAisleGridAreaM2"));
    }

    private static double number(JsonNode root, String field) {
        JsonNode value = root.get(field);
        if (value == null || !value.isNumber()) {
            throw new IllegalStateException("Erreichbarkeitsregel: Feld '" + field + "' fehlt oder ist keine Zahl.");
        }
        return value.doubleValue();
    }

    private static long integer(JsonNode root, String field) {
        JsonNode value = root.get(field);
        if (value == null || !value.isIntegralNumber() || !value.canConvertToLong()) {
            throw new IllegalStateException("Erreichbarkeitsregel: Feld '" + field + "' fehlt oder ist keine ganze Zahl.");
        }
        return value.longValue();
    }
}
