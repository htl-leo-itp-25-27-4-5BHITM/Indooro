package at.htl.admin.readiness;

import at.htl.admin.readiness.ReachabilityTestSupport.Rect;
import at.htl.admin.readiness.ReadinessDtos.ReadinessFinding;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Random;
import java.util.Set;
import java.util.TreeSet;

import static at.htl.admin.readiness.ReachabilityTestSupport.layout;
import static at.htl.admin.readiness.ReachabilityTestSupport.naiveUnreachable;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Property, order-independence and performance tests of the analyzer (tasks 2.4 and 2.5). */
class LayoutReachabilityAnalyzerTest {

    private static final ObjectMapper JSON = new ObjectMapper();

    @Test
    void randomLayoutsAgreeWithNaiveFloodFillAndAreOrderIndependent() {
        Random random = new Random(20261205L);
        for (int run = 0; run < 200; run++) {
            int width = 10 + random.nextInt(51);
            int height = 10 + random.nextInt(51);
            int count = 5 + random.nextInt(116);
            List<Rect> rects = new ArrayList<>();
            rects.add(new Rect("e", "entrance", random.nextInt(width - 1), height - 1, 2, 1));
            for (int k = 0; k < count; k++) {
                boolean wall = random.nextInt(4) == 0;
                int w = 1 + random.nextInt(wall ? 8 : 5);
                int h = 1 + random.nextInt(wall ? 3 : 2);
                if (random.nextBoolean()) {
                    int t = w;
                    w = h;
                    h = t;
                }
                int x = random.nextInt(Math.max(1, width - w));
                int y = random.nextInt(Math.max(1, height - h));
                rects.add(new Rect(String.valueOf(100 + k), wall ? "wall" : "shelf", x, y, w, h));
            }

            Set<String> expected = naiveUnreachable(rects, width, height);
            Set<String> actual = unreachableShelves(layout(rects, width, height));
            assertEquals(expected, actual, "run " + run + " (" + width + "x" + height + ")");

            List<Rect> shuffled = new ArrayList<>(rects);
            Collections.shuffle(shuffled, random);
            JsonNode first = layout(rects, width, height);
            JsonNode second = layout(shuffled, width, height);
            assertEquals(findingKeys(LayoutReachabilityAnalyzer.analyze(first, Set.of())),
                    findingKeys(LayoutReachabilityAnalyzer.analyze(second, Set.of())), "order independence, run " + run);
        }
    }

    @Test
    void largeGridFinishesWithinBudgetAndOversizedGridReturnsImmediately() {
        Random random = new Random(7);
        List<Rect> rects = new ArrayList<>();
        rects.add(new Rect("e", "entrance", 500, 999, 2, 1));
        for (int k = 0; k < 5000; k++) {
            int w = 1 + random.nextInt(8);
            rects.add(new Rect(String.valueOf(100 + k), k % 5 == 0 ? "wall" : "shelf", random.nextInt(990), random.nextInt(990), w, 1));
        }
        JsonNode large = layout(rects, 1000, 1000);
        long start = System.nanoTime();
        LayoutReachabilityAnalyzer.Result result = LayoutReachabilityAnalyzer.analyze(large, Set.of());
        long millis = (System.nanoTime() - start) / 1_000_000;
        assertTrue(result.computed());
        assertFalse(result.aisleWidthComputed(), "1000 x 1000 m is above the aisle-width area limit");
        assertTrue(millis < 2000, "analysis took " + millis + " ms (budget 2000 ms, provisional)");

        start = System.nanoTime();
        LayoutReachabilityAnalyzer.Result oversized = LayoutReachabilityAnalyzer.analyze(layout(List.of(), 1001, 1000), Set.of());
        assertFalse(oversized.computed());
        assertEquals("REACHABILITY_NOT_COMPUTED", oversized.findings().get(0).code());
        assertTrue((System.nanoTime() - start) / 1_000_000 < 500);
    }

    @Test
    void missingGridIsNotComputed() {
        LayoutReachabilityAnalyzer.Result result = LayoutReachabilityAnalyzer.analyze(JSON.createObjectNode(), Set.of());
        assertFalse(result.computed());
        assertEquals(1, result.findings().size());
    }

    @Test
    void unexpectedFailureIsReportedAsNotComputedWarning() {
        JsonNode broken = org.mockito.Mockito.mock(JsonNode.class);
        org.mockito.Mockito.when(broken.get(org.mockito.ArgumentMatchers.anyString())).thenThrow(new IllegalStateException("boom"));

        ReadinessDtos.ReachabilityResult result = LayoutReachabilityAnalyzer.forLayoutResponse(broken);

        assertFalse(result.computed());
        assertEquals(1, result.findings().size());
        assertEquals("REACHABILITY_NOT_COMPUTED", result.findings().get(0).code());
        assertEquals(ReadinessDtos.Severity.WARNING, result.findings().get(0).severity());
    }

    // ------------------------------------------------------------------ helpers

    private static Set<String> unreachableShelves(JsonNode layout) {
        Set<String> ids = new TreeSet<>();
        for (ReadinessFinding f : LayoutReachabilityAnalyzer.analyze(layout, Set.of()).findings()) {
            if ("SHELF_UNREACHABLE".equals(f.code())) {
                ids.add(f.elementId());
            }
        }
        return ids;
    }

    private static List<String> findingKeys(LayoutReachabilityAnalyzer.Result result) {
        List<String> keys = new ArrayList<>();
        for (ReadinessFinding f : result.findings()) {
            keys.add(f.code() + "|" + f.severity() + "|" + f.elementId() + "|"
                    + (f.location() == null ? "" : f.location().x() + "," + f.location().y() + "," + f.location().componentId()));
        }
        return keys;
    }
}
