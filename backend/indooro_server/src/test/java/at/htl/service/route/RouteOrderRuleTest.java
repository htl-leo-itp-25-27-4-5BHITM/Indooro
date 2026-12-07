package at.htl.service.route;

import org.junit.jupiter.api.Test;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class RouteOrderRuleTest {

    private static final String FULL = "{\"maxStops\":60,\"maxCheckoutCandidates\":8,\"maxPasses\":50,"
            + "\"minGainMeters\":0.01,\"nearestTieEpsilon\":0.0001,\"maxMoveEvaluations\":200000,\"maxRoutingCells\":250000}";

    @Test
    void resourceHasTheDocumentedValues() {
        RouteOrderRule rule = RouteOrderRule.DEFAULT;
        assertEquals(60, rule.maxStops());
        assertEquals(8, rule.maxCheckoutCandidates());
        assertEquals(50, rule.maxPasses());
        assertEquals(0.01, rule.minGainMeters());
        assertEquals(0.0001, rule.nearestTieEpsilon());
        assertEquals(200_000L, rule.maxMoveEvaluations());
        assertEquals(250_000L, rule.maxRoutingCells());
    }

    @Test
    void everyMissingKeyFailsFast() throws IOException {
        for (String key : new String[]{"maxStops", "maxCheckoutCandidates", "maxPasses", "minGainMeters",
                "nearestTieEpsilon", "maxMoveEvaluations", "maxRoutingCells"}) {
            String broken = FULL.replaceAll("\"" + key + "\":[0-9.]+,?", "").replaceAll(",}", "}");
            assertTrue(!broken.contains(key), key);
            IllegalStateException failure = assertThrows(IllegalStateException.class,
                    () -> RouteOrderRule.parse(new ByteArrayInputStream(broken.getBytes(StandardCharsets.UTF_8))), key);
            assertTrue(failure.getMessage().contains(key), failure.getMessage());
        }
    }

    @Test
    void fullDocumentParses() throws IOException {
        RouteOrderRule parsed = RouteOrderRule.parse(new ByteArrayInputStream(FULL.getBytes(StandardCharsets.UTF_8)));
        assertEquals(RouteOrderRule.DEFAULT, parsed);
    }
}
