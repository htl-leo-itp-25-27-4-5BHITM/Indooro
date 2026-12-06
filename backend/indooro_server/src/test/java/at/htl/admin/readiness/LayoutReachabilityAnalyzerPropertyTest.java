package at.htl.admin.readiness;

import at.htl.admin.readiness.ReachabilityTestSupport.Rect;
import at.htl.admin.readiness.ReadinessDtos.ReadinessFinding;
import at.htl.admin.readiness.ReadinessDtos.Severity;
import at.htl.testsupport.JsonArbitraries;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.BooleanNode;
import com.fasterxml.jackson.databind.node.DoubleNode;
import com.fasterxml.jackson.databind.node.IntNode;
import com.fasterxml.jackson.databind.node.JsonNodeFactory;
import com.fasterxml.jackson.databind.node.LongNode;
import com.fasterxml.jackson.databind.node.NullNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.fasterxml.jackson.databind.node.TextNode;
import net.jqwik.api.Arbitraries;
import net.jqwik.api.Arbitrary;
import net.jqwik.api.Combinators;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.Provide;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Random;
import java.util.Set;
import java.util.TreeSet;

import static at.htl.admin.readiness.ReachabilityTestSupport.layout;
import static at.htl.admin.readiness.ReachabilityTestSupport.naiveUnreachable;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Property tests of {@link LayoutReachabilityAnalyzer} (OpenSpec change add-backend-property-tests, design
 * decision 5). The oracle is the independent flood fill of {@link ReachabilityTestSupport}.
 */
class LayoutReachabilityAnalyzerPropertyTest {

    /** Documented result order; the strings are the public codes of the report, not reflected constants. */
    private static final List<String> CODE_ORDER = List.of("SHELF_UNREACHABLE", "SHELF_ACCESS_BLOCKED",
            "WALKABLE_DISCONNECTED", "ENTRANCE_NOT_CONNECTED", "CHECKOUT_NOT_CONNECTED", "AISLE_TOO_NARROW",
            "REACHABILITY_NOT_COMPUTED");

    record Grid(int width, int height, List<Rect> rects) {
    }

    record RectSpec(boolean wall, int w, int h, boolean swap, double fx, double fy) {
    }

    // ------------------------------------------------------------------ generators

    @Provide
    Arbitrary<Grid> grids() {
        Arbitrary<RectSpec> spec = Combinators.combine(Arbitraries.of(true, false),
                        Arbitraries.integers().between(1, 8), Arbitraries.integers().between(1, 3),
                        Arbitraries.of(true, false), Arbitraries.doubles().between(0, 1), Arbitraries.doubles().between(0, 1))
                .as(RectSpec::new);
        return Combinators.combine(Arbitraries.integers().between(10, 60), Arbitraries.integers().between(10, 60),
                        Arbitraries.doubles().between(0, 1), spec.list().ofMaxSize(120))
                .as((width, height, fe, specs) -> {
                    List<Rect> rects = new ArrayList<>();
                    rects.add(new Rect("e", "entrance", Math.min(width - 2, (int) Math.floor(fe * (width - 1))), height - 1, 2, 1));
                    int k = 0;
                    for (RectSpec s : specs) {
                        int w = s.wall() ? s.w() : Math.min(s.w(), 5);
                        int h = s.wall() ? s.h() : Math.min(s.h(), 2);
                        if (s.swap()) {
                            int t = w;
                            w = h;
                            h = t;
                        }
                        int x = Math.min(width - w, (int) Math.floor(s.fx() * (width - w + 1)));
                        int y = Math.min(height - h, (int) Math.floor(s.fy() * (height - h + 1)));
                        rects.add(new Rect(String.valueOf(100 + k++), s.wall() ? "wall" : "shelf", x, y, w, h));
                    }
                    return new Grid(width, height, rects);
                });
    }

    private static Set<String> unreachableShelves(JsonNode layout) {
        Set<String> ids = new TreeSet<>();
        for (ReadinessFinding f : LayoutReachabilityAnalyzer.analyze(layout, Set.of()).findings()) {
            if ("SHELF_UNREACHABLE".equals(f.code())) {
                ids.add(f.elementId());
            }
        }
        return ids;
    }

    private static List<String> keys(LayoutReachabilityAnalyzer.Result result) {
        List<String> keys = new ArrayList<>();
        for (ReadinessFinding f : result.findings()) {
            keys.add(f.code() + "|" + f.severity() + "|" + f.elementId() + "|"
                    + (f.location() == null ? "" : f.location().x() + "," + f.location().y() + "," + f.location().componentId()));
        }
        return keys;
    }

    // ------------------------------------------------------------------ 1. oracle

    @Property(tries = 100)
    void unreachableShelvesEqualIndependentFloodFill(@ForAll("grids") Grid grid) {
        Set<String> expected = naiveUnreachable(grid.rects(), grid.width(), grid.height());
        Set<String> actual = unreachableShelves(layout(grid.rects(), grid.width(), grid.height()));
        assertEquals(expected, actual, grid.width() + "x" + grid.height() + " " + grid.rects());
    }

    // ------------------------------------------------------------------ 2. and 3. invariants, determinism

    @Property(tries = 100)
    void resultInvariants(@ForAll("grids") Grid grid) {
        LayoutReachabilityAnalyzer.Result result = LayoutReachabilityAnalyzer.analyze(
                layout(grid.rects(), grid.width(), grid.height()), Set.of());
        assertTrue(result.computed(), "a grid of at most 60 x 60 is always computed");
        int previous = -1;
        for (ReadinessFinding f : result.findings()) {
            int index = CODE_ORDER.indexOf(f.code());
            assertTrue(index >= 0, "unknown code " + f.code());
            assertTrue(index >= previous, "findings are not in code order: " + keys(result));
            previous = index;
            if ("WALKABLE_DISCONNECTED".equals(f.code())) {
                assertEquals(Severity.WARNING, f.severity(), "without target shelves a disconnected region is a warning");
            }
            assertNotNull(f.severity());
            assertNotNull(f.message());
        }
    }

    @Property(tries = 100)
    void sameDocumentGivesSameFindings(@ForAll("grids") Grid grid) {
        JsonNode document = layout(grid.rects(), grid.width(), grid.height());
        assertEquals(keys(LayoutReachabilityAnalyzer.analyze(document, Set.of())),
                keys(LayoutReachabilityAnalyzer.analyze(document, Set.of())));
    }

    @Property(tries = 100)
    void elementOrderDoesNotChangeTheFindings(@ForAll("grids") Grid grid, @ForAll long seed) {
        List<Rect> shuffled = new ArrayList<>(grid.rects());
        Collections.shuffle(shuffled, new Random(seed));
        assertEquals(keys(LayoutReachabilityAnalyzer.analyze(layout(grid.rects(), grid.width(), grid.height()), Set.of())),
                keys(LayoutReachabilityAnalyzer.analyze(layout(shuffled, grid.width(), grid.height()), Set.of())));
    }

    // ------------------------------------------------------------------ 4. empty floor

    @Property
    void emptyFloorHasNoBlockingFinding(@ForAll("gridWidth") int width, @ForAll("gridWidth") int height,
                                        @ForAll("fraction") double fe) {
        List<Rect> rects = List.of(new Rect("e", "entrance", Math.min(width - 2, (int) Math.floor(fe * (width - 1))), height - 1, 2, 1));
        LayoutReachabilityAnalyzer.Result result = LayoutReachabilityAnalyzer.analyze(layout(rects, width, height), Set.of());
        assertTrue(result.computed());
        for (ReadinessFinding f : result.findings()) {
            assertFalse(f.severity() == Severity.BLOCKING, "blocking finding on an empty floor: " + f.code());
        }
    }

    @Provide
    Arbitrary<Integer> gridWidth() {
        return Arbitraries.integers().between(3, 60);
    }

    @Provide
    Arbitrary<Double> fraction() {
        return Arbitraries.doubles().between(0, 1);
    }

    // ------------------------------------------------------------------ 5. fence

    @Property
    void shelfInsideAClosedWallRingIsUnreachable(@ForAll("gridWidth") int extraWidth, @ForAll("gridWidth") int extraHeight,
                                                 @ForAll("fraction") double fx, @ForAll("fraction") double fy,
                                                 @ForAll("fraction") double fe, @ForAll("shelfSize") int w,
                                                 @ForAll("shelfSize") int h) {
        int width = w + 4 + extraWidth;
        int height = h + 4 + 3 + extraHeight; // ring plus entrance rows below
        int sx = 2 + (int) Math.floor(fx * (width - w - 4 + 1));
        int sy = 2 + (int) Math.floor(fy * (height - h - 4 - 3 + 1));
        sx = Math.min(sx, width - w - 2);
        sy = Math.min(sy, height - h - 2 - 3);
        List<Rect> rects = new ArrayList<>();
        rects.add(new Rect("e", "entrance", Math.min(width - 2, (int) Math.floor(fe * (width - 1))), height - 1, 2, 1));
        rects.add(new Rect("shelf", "shelf", sx, sy, w, h));
        rects.add(new Rect("n", "wall", sx - 2, sy - 2, w + 4, 1));
        rects.add(new Rect("s", "wall", sx - 2, sy + h + 1, w + 4, 1));
        rects.add(new Rect("w", "wall", sx - 2, sy - 1, 1, h + 2));
        rects.add(new Rect("o", "wall", sx + w + 1, sy - 1, 1, h + 2));
        Set<String> unreachable = unreachableShelves(layout(rects, width, height));
        assertTrue(unreachable.contains("shelf"), "fenced shelf must be unreachable in " + width + "x" + height + " " + rects);
    }

    @Provide
    Arbitrary<Integer> shelfSize() {
        return Arbitraries.integers().between(1, 5);
    }

    // ------------------------------------------------------------------ 6. forLayoutResponse is total

    private static void assertContained(JsonNode document) {
        ReadinessDtos.ReachabilityResult result = LayoutReachabilityAnalyzer.forLayoutResponse(document);
        assertNotNull(result);
        assertNotNull(result.findings());
        if (!result.computed()) {
            assertEquals(1, result.findings().size(), "not computed: exactly one finding");
            assertEquals("REACHABILITY_NOT_COMPUTED", result.findings().get(0).code());
            assertEquals(Severity.WARNING, result.findings().get(0).severity());
        }
    }

    @Property(tries = 300)
    void arbitraryJsonNeverThrows(@ForAll("anyJson") JsonNode document) {
        assertContained(document);
    }

    @Provide
    Arbitrary<JsonNode> anyJson() {
        return JsonArbitraries.json(4);
    }

    @Property(tries = 300)
    void layoutWithInjectedGarbageNeverThrows(@ForAll("grids") Grid grid, @ForAll("garbage") JsonNode garbage,
                                              @ForAll("fraction") double pick, @ForAll("garbageKey") String key,
                                              @ForAll boolean removeInstead) {
        ObjectNode document = (ObjectNode) layout(grid.rects(), grid.width(), grid.height());
        ArrayNode elements = (ArrayNode) document.get("elements");
        ObjectNode target = (ObjectNode) elements.get((int) Math.min(elements.size() - 1, Math.floor(pick * elements.size())));
        if ("gridSize".equals(key)) {
            document.set("gridSize", garbage);
        } else if ("gridSize.width".equals(key)) {
            ((ObjectNode) document.get("gridSize")).set("width", garbage);
        } else if ("gridSize.height".equals(key)) {
            ((ObjectNode) document.get("gridSize")).set("height", garbage);
        } else if (removeInstead) {
            target.remove(key);
        } else {
            target.set(key, garbage);
        }
        assertContained(document);
    }

    @Provide
    Arbitrary<String> garbageKey() {
        return Arbitraries.of("x", "y", "width", "height", "type", "id", "category", "accessAngle", "rotation",
                "gridSize", "gridSize.width", "gridSize.height");
    }

    @Provide
    Arbitrary<JsonNode> garbage() {
        JsonNodeFactory f = JsonNodeFactory.instance;
        return Arbitraries.<JsonNode>oneOf(
                Arbitraries.<JsonNode>of(IntNode.valueOf(-1), IntNode.valueOf(0), IntNode.valueOf(-1_000_000), DoubleNode.valueOf(-0.5),
                        DoubleNode.valueOf(0.3), DoubleNode.valueOf(1e308), DoubleNode.valueOf(Double.NaN),
                        DoubleNode.valueOf(Double.POSITIVE_INFINITY), DoubleNode.valueOf(Double.NEGATIVE_INFINITY),
                        LongNode.valueOf(Long.MAX_VALUE), LongNode.valueOf(Long.MIN_VALUE), IntNode.valueOf(Integer.MAX_VALUE),
                        IntNode.valueOf(Integer.MIN_VALUE), TextNode.valueOf("shelf"), TextNode.valueOf("unknown-type"),
                        TextNode.valueOf(""), NullNode.getInstance(), BooleanNode.TRUE, f.objectNode(), f.arrayNode()),
                Arbitraries.integers().between(-5, 5).map(i -> (JsonNode) IntNode.valueOf(i)),
                Arbitraries.doubles().map(d -> (JsonNode) DoubleNode.valueOf(d)),
                JsonArbitraries.json(1));
    }
}
