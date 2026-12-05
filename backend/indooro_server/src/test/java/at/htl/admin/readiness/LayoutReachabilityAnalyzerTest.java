package at.htl.admin.readiness;

import at.htl.admin.readiness.ReadinessDtos.ReadinessFinding;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import org.junit.jupiter.api.Test;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Random;
import java.util.Set;
import java.util.TreeSet;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Property, order-independence and performance tests of the analyzer (tasks 2.4 and 2.5). */
class LayoutReachabilityAnalyzerTest {

    private static final ObjectMapper JSON = new ObjectMapper();

    private record Rect(String id, String type, int x, int y, int w, int h) {
    }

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

    /** Independent flood fill over integer rectangles: reference set = components with a walkable cell within one cell of the entrance. */
    private static Set<String> naiveUnreachable(List<Rect> rects, int width, int height) {
        boolean[][] blocked = new boolean[height][width];
        for (Rect r : rects) {
            if (r.type().equals("entrance")) {
                continue;
            }
            for (int y = r.y(); y < r.y() + r.h(); y++) {
                for (int x = r.x(); x < r.x() + r.w(); x++) {
                    blocked[y][x] = true;
                }
            }
        }
        boolean[][] reached = new boolean[height][width];
        ArrayDeque<int[]> queue = new ArrayDeque<>();
        Rect entrance = rects.get(0);
        for (int y = entrance.y() - 1; y <= entrance.y() + entrance.h(); y++) {
            for (int x = entrance.x() - 1; x <= entrance.x() + entrance.w(); x++) {
                if (x >= 0 && y >= 0 && x < width && y < height && !blocked[y][x] && !reached[y][x]) {
                    reached[y][x] = true;
                    queue.add(new int[]{x, y});
                }
            }
        }
        int[][] steps = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}};
        while (!queue.isEmpty()) {
            int[] c = queue.poll();
            for (int[] s : steps) {
                int nx = c[0] + s[0];
                int ny = c[1] + s[1];
                if (nx >= 0 && ny >= 0 && nx < width && ny < height && !blocked[ny][nx] && !reached[ny][nx]) {
                    reached[ny][nx] = true;
                    queue.add(new int[]{nx, ny});
                }
            }
        }
        Set<String> unreachable = new TreeSet<>();
        for (Rect r : rects) {
            if (!r.type().equals("shelf")) {
                continue;
            }
            boolean ok = false;
            for (int y = r.y() - 1; y <= r.y() + r.h() && !ok; y++) {
                for (int x = r.x() - 1; x <= r.x() + r.w() && !ok; x++) {
                    boolean inside = x >= r.x() && x < r.x() + r.w() && y >= r.y() && y < r.y() + r.h();
                    boolean corner = (x < r.x() || x >= r.x() + r.w()) && (y < r.y() || y >= r.y() + r.h());
                    if (!inside && !corner && x >= 0 && y >= 0 && x < width && y < height && reached[y][x]) {
                        ok = true;
                    }
                }
            }
            if (!ok) {
                unreachable.add(r.id());
            }
        }
        return unreachable;
    }

    private static JsonNode layout(List<Rect> rects, int width, int height) {
        ObjectNode root = JSON.createObjectNode();
        ObjectNode grid = root.putObject("gridSize");
        grid.put("width", width);
        grid.put("height", height);
        ArrayNode elements = root.putArray("elements");
        for (Rect r : rects) {
            ObjectNode e = elements.addObject();
            e.put("id", r.id());
            e.put("type", r.type());
            if (r.type().equals("shelf")) {
                e.put("category", "110/1");
            }
            e.put("x", r.x());
            e.put("y", r.y());
            e.put("width", r.w());
            e.put("height", r.h());
        }
        return root;
    }
}
