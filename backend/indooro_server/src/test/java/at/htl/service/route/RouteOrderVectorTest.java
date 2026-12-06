package at.htl.service.route;

import at.htl.service.route.RouteOrderDtos.RouteOrderRequest;
import at.htl.service.route.RouteOrderDtos.RouteOrderResponse;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.NullNode;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Iterator;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Executes {@code spatial/vectors/route-order.json} against the route-order computation (spec: shared vectors). */
class RouteOrderVectorTest {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final String[] EXPECTED_FIELDS = {"mode", "fallbackReason", "start", "order", "checkout",
            "totalMeters", "unreachable", "warnings", "budgetExhausted"};

    static Path vectorDir() {
        return Path.of(System.getProperty("spatial.vectors.dir", "../../spatial/vectors"));
    }

    private static JsonNode vectors() throws IOException {
        return JSON.readTree(Files.readString(vectorDir().resolve("route-order.json")));
    }

    @Test
    void ruleBlockEqualsResource() throws IOException {
        JsonNode rule = vectors().get("rule");
        RouteOrderRule resource = RouteOrderRule.DEFAULT;
        assertEquals(resource.maxStops(), rule.get("maxStops").asInt(), "maxStops");
        assertEquals(resource.maxCheckoutCandidates(), rule.get("maxCheckoutCandidates").asInt(), "maxCheckoutCandidates");
        assertEquals(resource.maxPasses(), rule.get("maxPasses").asInt(), "maxPasses");
        assertEquals(resource.minGainMeters(), rule.get("minGainMeters").asDouble(), "minGainMeters");
        assertEquals(resource.nearestTieEpsilon(), rule.get("nearestTieEpsilon").asDouble(), "nearestTieEpsilon");
        assertEquals(resource.maxMoveEvaluations(), rule.get("maxMoveEvaluations").asLong(), "maxMoveEvaluations");
        assertEquals(resource.maxRoutingCells(), rule.get("maxRoutingCells").asLong(), "maxRoutingCells");
        Iterator<String> keys = rule.fieldNames();
        int count = 0;
        while (keys.hasNext()) {
            keys.next();
            count++;
        }
        assertEquals(7, count, "the vector rule block names exactly the keys of the rule resource");
    }

    @Test
    void everyCaseMatchesItsExpectedValues() throws IOException {
        JsonNode vectors = vectors();
        RouteOrderRule base = RouteOrderRule.DEFAULT;
        int cases = 0;
        for (JsonNode vector : vectors.get("cases")) {
            String id = vector.get("id").asText();
            RouteOrderRule rule = base.withOverrides(vector.get("ruleOverride"));
            RouteOrderRequest request = JSON.convertValue(vector.get("request"), RouteOrderRequest.class);
            RouteOrderResponse response = ShoppingRouteOrderService.compute(UUID.randomUUID(), null, "ACTIVE",
                    vector.get("layout"), request, rule);
            JsonNode actual = JSON.valueToTree(response);
            for (String field : EXPECTED_FIELDS) {
                assertEquals(normalise(vector.get("expected").get(field)), normalise(actual.get(field)),
                        id + ": " + field);
            }
            cases++;
        }
        assertTrue(cases >= 12, "at least 12 cases, found " + cases);
    }

    private static JsonNode normalise(JsonNode node) {
        return node == null ? NullNode.getInstance() : node;
    }
}
