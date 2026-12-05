package at.htl.admin.readiness;

import at.htl.admin.readiness.ReadinessDtos.ProductRef;
import at.htl.admin.readiness.ReadinessDtos.ReadinessFinding;
import at.htl.admin.readiness.ReadinessDtos.ReadinessInput;
import at.htl.admin.readiness.ReadinessDtos.ReadinessReport;
import at.htl.admin.readiness.ReadinessDtos.Severity;
import at.htl.admin.readiness.ReadinessDtos.Status;
import com.fasterxml.jackson.databind.DeserializationFeature;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Wiring of the reachability analysis into {@link StoreReadinessEvaluator} (target shelves, status, summary, JSON shape). */
class StoreReadinessReachabilityTest {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final StoreReadinessEvaluator EVALUATOR = new StoreReadinessEvaluator();

    /** 20 x 20 m, wall at x = 10, entrance and shelf 110/1 on the left, shelf 120/1 on the right. */
    private static JsonNode splitLayout() {
        ObjectNode layout = JSON.createObjectNode();
        layout.putObject("gridSize").put("width", 20).put("height", 20);
        ArrayNode elements = layout.putArray("elements");
        elements.add(element("entrance", "e1", 2, 19, 2, 1, null));
        elements.add(element("wall", "w1", 10, 0, 1, 20, null));
        elements.add(element("shelf", "s-left", 2, 3, 4, 1, "110/1"));
        elements.add(element("shelf", "s-right", 14, 3, 4, 1, "120/1"));
        return layout;
    }

    private static ObjectNode element(String type, String id, double x, double y, double w, double h, String category) {
        ObjectNode node = JSON.createObjectNode();
        node.put("type", type).put("id", id).put("x", x).put("y", y).put("width", w).put("height", h);
        node.put("label", id);
        if (category != null) {
            node.put("category", category);
        }
        return node;
    }

    private static ReadinessReport evaluate(JsonNode layout, List<ProductRef> products) {
        return EVALUATOR.evaluate(new ReadinessInput(UUID.randomUUID(), UUID.randomUUID(), 1, layout, products, false, List.of(), 8.0));
    }

    private static ReadinessFinding region(ReadinessReport report) {
        return report.findings().stream().filter(f -> "WALKABLE_DISCONNECTED".equals(f.code())).findFirst().orElseThrow();
    }

    @Test
    void productMatchedShelfMakesTheIsolatedRegionBlockingAndTheReportRed() {
        ReadinessReport report = evaluate(splitLayout(), List.of(new ProductRef(1, "Milch", "120/1/1/1")));

        assertEquals(Severity.BLOCKING, region(report).severity(), "hit[] must reach the analyzer as target shelf ids");
        assertEquals(Status.RED, report.status());
        assertTrue(report.findings().stream().anyMatch(f -> "SHELF_UNREACHABLE".equals(f.code()) && "s-right".equals(f.elementId())));
        assertNotNull(report.reachability());
        assertTrue(report.reachability().computed());
        assertEquals(2, report.reachability().componentCount());
        assertEquals(1, report.reachability().isolatedRegions().size());
        assertTrue(report.reachability().isolatedRegions().get(0).containsShelves());
    }

    @Test
    void withoutAMatchingProductTheRegionIsOnlyAWarning() {
        ReadinessReport report = evaluate(splitLayout(), List.of(new ProductRef(1, "Chips", "110/1/1/1")));

        assertEquals(Severity.WARNING, region(report).severity());
    }

    @Test
    void openLayoutHasASummaryAndNoReachabilityFindings() {
        ObjectNode layout = JSON.createObjectNode();
        layout.putObject("gridSize").put("width", 20).put("height", 20);
        ArrayNode elements = layout.putArray("elements");
        elements.add(element("entrance", "e1", 2, 19, 2, 1, null));
        elements.add(element("shelf", "s1", 2, 3, 4, 1, "110/1"));
        ReadinessReport report = evaluate(layout, List.of(new ProductRef(1, "Chips", "110/1/1/1")));

        assertNotNull(report.reachability());
        assertTrue(report.reachability().computed());
        assertEquals(0, report.reachability().isolatedRegions().size());
        assertFalse(report.findings().stream().anyMatch(f -> f.location() != null));
    }

    @Test
    void missingActiveLayoutHasNoReachabilitySummary() {
        ReadinessReport report = evaluate(null, List.of());

        assertNull(report.reachability());
    }

    @Test
    void jsonKeepsOldFieldsAndOldClientsCanReadIt() throws Exception {
        ReadinessReport report = evaluate(splitLayout(), List.of(new ProductRef(1, "Milch", "120/1/1/1")));
        JsonNode json = JSON.readTree(JSON.writeValueAsString(report));

        assertTrue(json.has("reachability"));
        JsonNode shelfFinding = null;
        JsonNode oldStyleFinding = null;
        for (JsonNode f : json.get("findings")) {
            if ("SHELF_UNREACHABLE".equals(f.get("code").asText())) {
                shelfFinding = f;
            } else if (!f.has("location")) {
                oldStyleFinding = f;
            }
        }
        assertNotNull(shelfFinding);
        assertTrue(shelfFinding.get("location").has("bounds"));
        assertEquals("s-right", shelfFinding.get("elementId").asText());

        // A client that only knows the seven old finding fields ignores location and reachability.
        record OldFinding(String severity, String code, String message, String elementId, Integer productId,
                          String layoutCode, String beaconCode) {
        }
        ObjectMapper tolerant = new ObjectMapper().configure(DeserializationFeature.FAIL_ON_UNKNOWN_PROPERTIES, false);
        OldFinding old = tolerant.treeToValue(shelfFinding, OldFinding.class);
        assertEquals("SHELF_UNREACHABLE", old.code());
        assertEquals("BLOCKING", old.severity());

        // New clients accept a response without the new fields.
        ObjectNode legacy = ((ObjectNode) JSON.readTree(shelfFinding.toString()));
        legacy.remove("location");
        ReadinessFinding parsed = JSON.treeToValue(legacy, ReadinessFinding.class);
        assertNull(parsed.location());
        assertTrue(oldStyleFinding == null || !oldStyleFinding.has("location"), "findings without location omit the field");
    }
}
