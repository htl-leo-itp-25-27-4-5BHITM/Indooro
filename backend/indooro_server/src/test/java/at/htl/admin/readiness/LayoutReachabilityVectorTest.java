package at.htl.admin.readiness;

import at.htl.admin.readiness.ReadinessDtos.ReadinessFinding;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Executes {@code spatial/vectors/reachability.json} against the Java analyzer (task 1.3). */
class LayoutReachabilityVectorTest {

    private static final ObjectMapper JSON = new ObjectMapper();

    private static JsonNode vectors() throws IOException {
        return JSON.readTree(Files.readString(SpatialModelVectorTest.vectorDir().resolve("reachability.json")));
    }

    @Test
    void ruleBlockEqualsResource() throws IOException {
        JsonNode rule = vectors().get("rule");
        ReachabilityRule resource = ReachabilityRule.DEFAULT;
        assertEquals(resource.minIsolatedRegionCells(), rule.get("minIsolatedRegionCells").asInt());
        assertEquals(resource.minAisleWidthM(), rule.get("minAisleWidthM").asDouble());
        assertEquals(resource.aisleCorridorMinLengthM(), rule.get("aisleCorridorMinLengthM").asDouble());
        assertEquals(resource.aisleMinGroupSubCells(), rule.get("aisleMinGroupSubCells").asInt());
        assertEquals(resource.subCellSizeM(), rule.get("subCellSizeM").asDouble());
        assertEquals(resource.maxCells(), rule.get("maxCells").asLong());
        assertEquals(resource.maxAisleGridAreaM2(), rule.get("maxAisleGridAreaM2").asLong());
    }

    @Test
    void everyCaseProducesTheExpectedFindings() throws IOException {
        int cases = 0;
        for (JsonNode vector : vectors().get("cases")) {
            String id = vector.get("id").asText();
            Set<String> targets = new HashSet<>();
            vector.get("targetShelfIds").forEach(t -> targets.add(t.asText()));
            LayoutReachabilityAnalyzer.Result result = LayoutReachabilityAnalyzer.analyze(vector.get("layout"), targets);

            List<String> expected = new ArrayList<>();
            for (JsonNode e : vector.get("expected")) {
                expected.add(key(e.get("code").asText(), e.get("severity").asText(), text(e.get("elementId")),
                        e.get("x").isNull() ? null : e.get("x").asDouble(), e.get("y").isNull() ? null : e.get("y").asDouble(),
                        text(e.get("componentId"))));
            }
            List<String> actual = new ArrayList<>();
            for (ReadinessFinding f : result.findings()) {
                actual.add(key(f.code(), f.severity().name(), f.elementId(),
                        f.location() == null ? null : f.location().x(), f.location() == null ? null : f.location().y(),
                        f.location() == null ? null : f.location().componentId()));
            }
            // Compare as sets (ordering cannot hide a mismatch) and then the documented order.
            assertEquals(new HashSet<>(expected), new HashSet<>(actual), id + ": findings (" + actual + ")");
            assertEquals(expected.size(), actual.size(), id + ": finding count");
            assertEquals(expected, actual, id + ": order (code order, then element id, then component)");

            JsonNode reach = vector.get("expectedReachability");
            assertEquals(reach.get("computed").asBoolean(), result.computed(), id + ": computed");
            if (reach.has("aisleWidthComputed")) {
                assertEquals(reach.get("aisleWidthComputed").asBoolean(), result.aisleWidthComputed(), id + ": aisleWidthComputed");
            }
            assertEquals(reach.get("componentCount").asInt(), result.summary().componentCount(), id + ": componentCount");
            cases++;
        }
        assertTrue(cases >= 12, "expected at least 12 cases, found " + cases);
    }

    private static String text(JsonNode node) {
        return node == null || node.isNull() ? null : node.asText();
    }

    private static String key(String code, String severity, String elementId, Double x, Double y, String componentId) {
        return code + "|" + severity + "|" + elementId + "|" + x + "|" + y + "|" + componentId;
    }
}
