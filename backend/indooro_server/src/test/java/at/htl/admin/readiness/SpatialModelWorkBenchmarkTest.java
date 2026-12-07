package at.htl.admin.readiness;

import at.htl.perf.Informational;
import at.htl.perf.PerfBudgets;
import at.htl.perf.PerfReport;
import at.htl.perf.SyntheticLayouts;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Routing substrate work counts of {@link SpatialModel#derive(JsonNode, WorkCounter)} on seeded synthetic layouts.
 * Gates are integer counters compared with {@code perf/budgets.json}; elapsed time is only written to the report
 * as information. Layouts are synthetic; the numbers are no production numbers.
 */
class SpatialModelWorkBenchmarkTest {

    static final long SEED = 20261205L;
    private static final ObjectMapper JSON = new ObjectMapper();
    private static final String[] VECTOR_FILES = {"grid-and-blocking", "footprints", "components-and-access",
            "aisles", "real-layouts"};
    private static final Map<String, Map<String, Long>> RESULTS = new TreeMap<>();

    // ---------------------------------------------------------------- counter hook (pure)

    @Test
    void counterDoesNotChangeTheModelForEveryVectorLayout() throws IOException {
        int layouts = 0;
        for (String file : VECTOR_FILES) {
            JsonNode root = JSON.readTree(Files.readString(SpatialModelVectorTest.vectorDir().resolve(file + ".json")));
            for (JsonNode vector : root.get("cases")) {
                JsonNode layout = vector.get("layout");
                SpatialModel plain = SpatialModel.derive(layout);
                SpatialModel counted = SpatialModel.derive(layout, new WorkCounter());
                String name = file + "/" + vector.get("id").asText();
                assertEquals(plain.cols, counted.cols, name);
                assertEquals(plain.rows, counted.rows, name);
                assertArrayEquals(plain.blockedByElement, counted.blockedByElement, name + " blocked");
                assertArrayEquals(plain.walkable, counted.walkable, name + " walkable");
                assertArrayEquals(plain.componentOf, counted.componentOf, name + " components");
                assertArrayEquals(plain.entranceCells, counted.entranceCells, name + " entrance cells");
                assertEquals(plain.components, counted.components, name + " component list");
                layouts++;
            }
        }
        assertTrue(layouts >= 40, "expected the vector layouts, found " + layouts);
    }

    @Test
    void accessWithCounterEqualsAccessWithout() {
        JsonNode layout = SyntheticLayouts.supermarket(60, 40, SEED);
        SpatialModel model = SpatialModel.derive(layout);
        Set<Integer> entrance = entranceComponents(model);
        for (SpatialModel.Element element : model.elements) {
            if (!"shelf".equals(element.type())) {
                continue;
            }
            SpatialModel.Access plain = model.access(element, entrance);
            SpatialModel.Access counted = model.access(element, entrance, new WorkCounter());
            assertEquals(plain.reachable(), counted.reachable());
            assertEquals(plain.accessCell(), counted.accessCell());
            assertEquals(plain.candidateCount(), counted.candidateCount());
            assertArrayEquals(plain.ring(), counted.ring());
        }
    }

    @Test
    void floodFillVisitsEachWalkableCellOnce() {
        WorkCounter counter = new WorkCounter();
        SpatialModel model = SpatialModel.derive(SyntheticLayouts.supermarket(100, 100, SEED), counter);
        long walkable = 0;
        for (boolean cell : model.walkable) {
            if (cell) {
                walkable++;
            }
        }
        assertTrue(walkable > 0);
        assertEquals(walkable, counter.floodPops);
        assertEquals(4 * walkable, counter.neighbourChecks);
        assertTrue(counter.footprintCells > 0);
        assertEquals((long) model.cellCount() - blockedCells(model), walkable, "boundary is the whole grid here");
    }

    @Test
    void polygonIsTestedOncePerUnblockedCell() {
        WorkCounter counter = new WorkCounter();
        SpatialModel model = SpatialModel.derive(SyntheticLayouts.supermarket(100, 100, SEED), counter);
        assertEquals((long) model.cellCount() - blockedCells(model), counter.polygonTests);
    }

    @Test
    void sameSeedGivesSameCountsInOneJvm() {
        assertEquals(counts(120, 90, SEED), counts(120, 90, SEED));
        assertTrue(!counts(120, 90, SEED).equals(counts(120, 90, SEED + 1)), "another seed changes the layout");
    }

    /** Counts pinned as literals: the same seed gives the same counts in every JVM run, not only twice inside one. */
    @Test
    void sameSeedGivesTheCountsPinnedAsLiterals() {
        assertEquals(new TreeMap<>(Map.of("floodPops", 6324L, "footprintCells", 4476L, "neighbourChecks", 25296L,
                "polygonTests", 6324L, "ringCells", 0L)), new TreeMap<>(counts(120, 90, SEED)));
    }

    @Test
    void layoutWithoutBoundaryHasNoPolygonTests() {
        WorkCounter counter = new WorkCounter();
        com.fasterxml.jackson.databind.node.ObjectNode layout = SyntheticLayouts.supermarket(30, 30, SEED);
        layout.remove("boundary");
        SpatialModel.derive(layout, counter);
        assertEquals(0, counter.polygonTests);
    }

    // ---------------------------------------------------------------- scenarios (gates)

    @Test
    void derive100x100() {
        run("routing.derive.100x100", deriveMetrics(100, 100));
    }

    @Test
    void derive300x300() {
        run("routing.derive.300x300", deriveMetrics(300, 300));
    }

    @Test
    void derive1000x1000() {
        run("routing.derive.1000x1000", deriveMetrics(1000, 1000));
    }

    @Test
    void access100x100() {
        run("routing.access.100x100", accessMetrics(100, 100));
    }

    @Test
    void access300x300() {
        run("routing.access.300x300", accessMetrics(300, 300));
    }

    /** Runs after the scenarios: relative rules need two scenarios of the same JVM run. */
    @AfterAll
    static void relativeRules() {
        PerfBudgets budgets = PerfBudgets.committed();
        budgets.writeProposalIfRequested();
        List<PerfBudgets.RelativeOutcome> outcomes;
        synchronized (RESULTS) {
            outcomes = budgets.checkRelative(new LinkedHashMap<>(RESULTS));
        }
        System.out.println(PerfReport.shared().table());
        outcomes.forEach(o -> System.out.println("relative " + o.id() + " ratio " + o.ratio()));
    }

    // ---------------------------------------------------------------- helpers

    private static void run(String scenario, Map<String, Long> metrics) {
        synchronized (RESULTS) {
            RESULTS.put(scenario, metrics);
        }
        PerfBudgets.committed().check(scenario, metrics);
    }

    static Map<String, Long> deriveMetrics(int cols, int rows) {
        return Informational.timed("routing.derive." + cols + "x" + rows, () -> {
            JsonNode layout = SyntheticLayouts.supermarket(cols, rows, SEED);
            WorkCounter counter = new WorkCounter();
            SpatialModel model = SpatialModel.derive(layout, counter);
            Map<String, Long> metrics = counterMetrics(counter);
            metrics.put("cells", (long) model.cellCount());
            metrics.put("components", (long) model.components.size());
            metrics.put("elements", (long) model.elements.size());
            return metrics;
        });
    }

    static Map<String, Long> accessMetrics(int cols, int rows) {
        return Informational.timed("routing.access." + cols + "x" + rows, () -> {
            JsonNode layout = SyntheticLayouts.supermarket(cols, rows, SEED);
            SpatialModel model = SpatialModel.derive(layout);
            Set<Integer> entrance = entranceComponents(model);
            WorkCounter counter = new WorkCounter();
            long shelves = 0;
            long reachable = 0;
            for (SpatialModel.Element element : model.elements) {
                if ("shelf".equals(element.type())) {
                    shelves++;
                    if (model.access(element, entrance, counter).reachable()) {
                        reachable++;
                    }
                }
            }
            Map<String, Long> metrics = new TreeMap<>();
            metrics.put("ringCells", counter.ringCells);
            metrics.put("shelves", shelves);
            metrics.put("reachableShelves", reachable);
            metrics.put("ringCellsPer100Shelves", shelves == 0 ? 0 : counter.ringCells * 100 / shelves);
            return metrics;
        });
    }

    private static Map<String, Long> counterMetrics(WorkCounter counter) {
        Map<String, Long> metrics = new TreeMap<>();
        metrics.put("footprintCells", counter.footprintCells);
        metrics.put("polygonTests", counter.polygonTests);
        metrics.put("floodPops", counter.floodPops);
        metrics.put("neighbourChecks", counter.neighbourChecks);
        metrics.put("ringCells", counter.ringCells);
        return metrics;
    }

    private static Map<String, Long> counts(int cols, int rows, long seed) {
        WorkCounter counter = new WorkCounter();
        SpatialModel.derive(SyntheticLayouts.supermarket(cols, rows, seed), counter);
        return counterMetrics(counter);
    }

    static Set<Integer> entranceComponents(SpatialModel model) {
        java.util.HashSet<Integer> set = new java.util.HashSet<>();
        for (int cell : model.entranceCells) {
            if (cell >= 0) {
                set.add(model.componentOf[cell]);
            }
        }
        return set;
    }

    private static long blockedCells(SpatialModel model) {
        long blocked = 0;
        for (boolean cell : model.blockedByElement) {
            if (cell) {
                blocked++;
            }
        }
        return blocked;
    }
}
