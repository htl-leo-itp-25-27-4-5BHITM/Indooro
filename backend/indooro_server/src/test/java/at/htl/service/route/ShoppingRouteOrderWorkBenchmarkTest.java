package at.htl.service.route;

import at.htl.perf.Informational;
import at.htl.perf.PerfBudgets;
import at.htl.perf.PerfReport;
import at.htl.perf.SyntheticLayouts;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.TreeMap;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Work counts of the shopping route order planner ({@link ShoppingRouteOrderPlanner.Result#moveEvaluations()} and
 * {@link ShoppingRouteOrderPlanner.Result#cellVisits()}) on a seeded synthetic layout. The gates are integer
 * counts compared with {@code perf/budgets.json}; they replace the 2 second timing assertion of the earlier
 * performance test. Synthetic input, no production numbers.
 */
class ShoppingRouteOrderWorkBenchmarkTest {

    private static final long SEED = 20261205L;
    private static final int SIZE = 200;
    private static final int STOPS = 60;
    private static final Map<String, Map<String, Long>> RESULTS = new TreeMap<>();

    // ---------------------------------------------------------------- counters (pure)

    @Test
    void countersAreDeterministicForTheSameInput() {
        ShoppingRouteOrderPlanner.Result first = plan(STOPS, 8, RouteOrderRule.DEFAULT);
        ShoppingRouteOrderPlanner.Result second = plan(STOPS, 8, RouteOrderRule.DEFAULT);
        assertEquals(first.moveEvaluations(), second.moveEvaluations());
        assertEquals(first.cellVisits(), second.cellVisits());
        assertEquals(first.totalMeters(), second.totalMeters());
    }

    @Test
    void searchesVisitCellsAndTwoOptEvaluatesMoves() {
        ShoppingRouteOrderPlanner.Result result = plan(STOPS, 0, RouteOrderRule.DEFAULT);
        assertEquals(STOPS, result.order().size());
        assertTrue(result.cellVisits() > 0);
        // one search from the start and one per visit, each at most over the whole grid
        assertTrue(result.cellVisits() <= (long) (STOPS + 1) * SIZE * SIZE, "cellVisits " + result.cellVisits());
        assertTrue(result.moveEvaluations() > 0);
        assertTrue(result.moveEvaluations() <= RouteOrderRule.DEFAULT.maxMoveEvaluations());
    }

    @Test
    void moveEvaluationsStopAtTheRuleBudgetAndSaySo() {
        RouteOrderRule small = new RouteOrderRule(60, 8, 50, 0.01, 0.0001, 100, 250_000);
        ShoppingRouteOrderPlanner.Result result = plan(STOPS, 8, small);
        assertEquals(100, result.moveEvaluations());
        assertTrue(result.budgetExhausted());
    }

    @Test
    void unmeasuredFallbackDoesNoSearch() {
        ShoppingRouteOrderPlanner.Input input = new ShoppingRouteOrderPlanner.Input(SIZE, SIZE, null, 0, new int[]{1, 2}, null, true);
        ShoppingRouteOrderPlanner.Result result = ShoppingRouteOrderPlanner.plan(input, RouteOrderRule.DEFAULT);
        assertEquals(0, result.cellVisits());
        assertEquals(0, result.moveEvaluations());
    }

    // ---------------------------------------------------------------- scenarios (gates)

    @Test
    void routeOrder60Stops() {
        String id = "routing.routeOrder.60stops";
        run(id, Informational.timed(id, () -> metrics(plan(STOPS, 0, RouteOrderRule.DEFAULT))));
    }

    @Test
    void routeOrder60Stops8Checkouts() {
        String id = "routing.routeOrder.60stops8checkouts";
        run(id, Informational.timed(id, () -> metrics(plan(STOPS, 8, RouteOrderRule.DEFAULT))));
    }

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

    private static Map<String, Long> metrics(ShoppingRouteOrderPlanner.Result result) {
        Map<String, Long> metrics = new TreeMap<>();
        metrics.put("moveEvaluations", result.moveEvaluations());
        metrics.put("cellVisits", result.cellVisits());
        metrics.put("visits", (long) result.order().size());
        metrics.put("totalMeters", (long) result.totalMeters());
        metrics.put("budgetExhausted", result.budgetExhausted() ? 1L : 0L);
        return metrics;
    }

    /** Plans {@code stops} stops next to shelves of the seeded layout, with {@code checkouts} end candidates. */
    private static ShoppingRouteOrderPlanner.Result plan(int stops, int checkouts, RouteOrderRule rule) {
        JsonNode layout = SyntheticLayouts.supermarket(SIZE, SIZE, SEED);
        boolean[] walkable = new boolean[SIZE * SIZE];
        boolean[] shelf = new boolean[SIZE * SIZE];
        java.util.Arrays.fill(walkable, true);
        int entrance = -1;
        for (JsonNode element : layout.get("elements")) {
            String type = element.get("type").asText();
            int x = element.get("x").asInt();
            int y = element.get("y").asInt();
            int width = element.get("width").asInt();
            int height = element.get("height").asInt();
            if ("entrance".equals(type)) {
                entrance = y * SIZE + x + width / 2;
                continue;
            }
            for (int j = y; j < y + height; j++) {
                for (int i = x; i < x + width; i++) {
                    walkable[j * SIZE + i] = false;
                    shelf[j * SIZE + i] = "shelf".equals(type);
                }
            }
        }
        assertTrue(entrance >= 0 && walkable[entrance], "synthetic layout has a walkable entrance");
        List<Integer> beside = new ArrayList<>();
        for (int j = 1; j < SIZE - 1; j++) {
            for (int i = 1; i < SIZE - 1; i++) {
                int cell = j * SIZE + i;
                if (walkable[cell] && (shelf[cell - 1] || shelf[cell + 1] || shelf[cell - SIZE] || shelf[cell + SIZE])) {
                    beside.add(cell);
                }
            }
        }
        Collections.shuffle(beside, new Random(SEED));
        int[] stopCells = beside.subList(0, stops).stream().mapToInt(Integer::intValue).toArray();
        int[] endCells = new int[checkouts];
        for (int k = 0; k < checkouts; k++) {
            endCells[k] = (SIZE - 2) * SIZE + 5 + k * (SIZE - 10) / Math.max(1, checkouts);
        }
        ShoppingRouteOrderPlanner.Input input = new ShoppingRouteOrderPlanner.Input(SIZE, SIZE, walkable, entrance,
                stopCells, endCells, true);
        ShoppingRouteOrderPlanner.Result result = ShoppingRouteOrderPlanner.plan(input, rule);
        assertEquals(0, result.notConnected().length, "every synthetic stop is connected to the entrance");
        return result;
    }
}
