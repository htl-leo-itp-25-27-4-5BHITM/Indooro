package at.htl.service.route;

import at.htl.service.route.ShoppingRouteOrderPlanner.Fallback;
import at.htl.service.route.ShoppingRouteOrderPlanner.Input;
import at.htl.service.route.ShoppingRouteOrderPlanner.Result;
import at.htl.service.route.ShoppingRouteOrderPlanner.Visit;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Hand-derived cases on small grids: '#' blocked, '.' walkable. Cell id = y * cols + x. */
class ShoppingRouteOrderPlannerTest {

    private static final RouteOrderRule RULE = RouteOrderRule.DEFAULT;

    static boolean[] mask(String... rows) {
        boolean[] walkable = new boolean[rows.length * rows[0].length()];
        for (int y = 0; y < rows.length; y++) {
            for (int x = 0; x < rows[0].length(); x++) {
                walkable[y * rows[0].length() + x] = rows[y].charAt(x) != '#';
            }
        }
        return walkable;
    }

    static int cell(int cols, int x, int y) {
        return y * cols + x;
    }

    static String[] open(int cols, int rows) {
        String[] result = new String[rows];
        java.util.Arrays.fill(result, ".".repeat(cols));
        return result;
    }

    static Input input(String[] rows, int[] start, int[][] stops, int[][] ends, boolean optimized) {
        int cols = rows[0].length();
        int[] stopCells = new int[stops.length];
        for (int i = 0; i < stops.length; i++) {
            stopCells[i] = stops[i] == null ? -1 : cell(cols, stops[i][0], stops[i][1]);
        }
        int[] endCells = new int[ends.length];
        for (int i = 0; i < ends.length; i++) {
            endCells[i] = cell(cols, ends[i][0], ends[i][1]);
        }
        return new Input(cols, rows.length, mask(rows), start == null ? -1 : cell(cols, start[0], start[1]),
                stopCells, endCells, optimized);
    }

    static List<List<Integer>> stopLists(Result result) {
        List<List<Integer>> lists = new ArrayList<>();
        for (Visit visit : result.order()) {
            List<Integer> ids = new ArrayList<>();
            for (int s : visit.stops()) {
                ids.add(s);
            }
            lists.add(ids);
        }
        return lists;
    }

    static List<Integer> legs(Result result) {
        return result.order().stream().map(Visit::legMeters).toList();
    }

    @Test
    void distanceInAnOpenRoomIsTheManhattanLength() {
        Result result = ShoppingRouteOrderPlanner.plan(
                input(open(8, 6), new int[]{0, 0}, new int[][]{{3, 2}}, new int[0][], true), RULE);
        assertEquals(List.of(5), legs(result));
        assertEquals(5, result.totalMeters());
        assertTrue(result.optimized());
        assertNull(result.fallback());
    }

    @Test
    void aWallForcesTheDetour() {
        String[] rows = {
                "...#..",
                "...#..",
                "...#..",
                "......"};
        Result result = ShoppingRouteOrderPlanner.plan(input(rows, new int[]{0, 0}, new int[][]{{4, 0}}, new int[0][], true), RULE);
        // (0,0) to (3,3) is 6, (3,3) to (4,0) is 4.
        assertEquals(List.of(10), legs(result));
    }

    @Test
    void aDisconnectedPocketIsReportedNotConnectedAndDoesNotChangeTheRest() {
        String[] rows = {
                "..#..",
                "..#..",
                "..#.."};
        Result with = ShoppingRouteOrderPlanner.plan(
                input(rows, new int[]{0, 0}, new int[][]{{1, 2}, {4, 0}, {0, 2}}, new int[0][], true), RULE);
        Result without = ShoppingRouteOrderPlanner.plan(
                input(rows, new int[]{0, 0}, new int[][]{{1, 2}, null, {0, 2}}, new int[0][], true), RULE);
        assertArrayEquals(new int[]{1}, with.notConnected());
        assertEquals(stopLists(without), stopLists(with));
        assertEquals(without.totalMeters(), with.totalMeters());
    }

    @Test
    void equalDistancesKeepTheLowerRequestIndex() {
        // start (2,0); q (index 0) at (4,0) and p (index 1) at (0,0) are both 2 away
        Result result = ShoppingRouteOrderPlanner.plan(
                input(open(5, 1), new int[]{2, 0}, new int[][]{{4, 0}, {0, 0}}, new int[0][], true), RULE);
        assertEquals(List.of(List.of(0), List.of(1)), stopLists(result));
        assertEquals(List.of(2, 4), legs(result));
    }

    @Test
    void stopsOnTheSameCellAreOneVisit() {
        Result result = ShoppingRouteOrderPlanner.plan(
                input(open(6, 3), new int[]{0, 0}, new int[][]{{4, 1}, {1, 0}, {4, 1}}, new int[0][], true), RULE);
        assertEquals(List.of(List.of(1), List.of(0, 2)), stopLists(result));
        assertEquals(List.of(1, 4), legs(result));
    }

    @Test
    void twoOptRemovesTheCrossingOfNearestNeighbour() {
        // start (0,0); a (4,0), b (4,1), c (2,1), d (1,2). Nearest neighbour: c (3), b (2, tie with d, lower index),
        // a (1), d (5) = 11. 2-opt reverses the whole path: d (3), c (2), b (2), a (1) = 8.
        int[][] stops = {{4, 0}, {4, 1}, {2, 1}, {1, 2}};
        Result result = ShoppingRouteOrderPlanner.plan(
                input(open(7, 4), new int[]{0, 0}, stops, new int[0][], true), RULE);
        assertEquals(List.of(List.of(3), List.of(2), List.of(1), List.of(0)), stopLists(result));
        assertEquals(List.of(3, 2, 2, 1), legs(result));
        assertEquals(8, result.totalMeters());
        assertFalse(result.budgetExhausted());
    }

    @Test
    void theFixedEndChangesTheOrder() {
        // start (0,0); a (5,0), b (4,1), c (1,2); end (0,2). Open: c, b, a = 3 + 4 + 2 = 9.
        // With the end: a, b, c, end = 5 + 2 + 4 + 1 = 12 beats c, b, a, end = 9 + 7 = 16.
        int[][] stops = {{5, 0}, {4, 1}, {1, 2}};
        Result open = ShoppingRouteOrderPlanner.plan(input(open(7, 4), new int[]{0, 0}, stops, new int[0][], true), RULE);
        assertEquals(List.of(List.of(2), List.of(1), List.of(0)), stopLists(open));
        assertEquals(9, open.totalMeters());
        assertEquals(-1, open.endCandidate());

        Result ended = ShoppingRouteOrderPlanner.plan(
                input(open(7, 4), new int[]{0, 0}, stops, new int[][]{{0, 2}}, true), RULE);
        assertEquals(List.of(List.of(0), List.of(1), List.of(2)), stopLists(ended));
        assertEquals(12, ended.totalMeters());
        assertEquals(0, ended.endCandidate());
        assertEquals(1, ended.endLegMeters());
    }

    @Test
    void theNearerSensibleCheckoutWinsAndTiesKeepTheLowerIndex() {
        int[][] stops = {{2, 0}};
        // start (0,0); stop (2,0); ends: far (6,3) index 0, near (2,1) index 1, same as near (2,1) index 2
        Result result = ShoppingRouteOrderPlanner.plan(
                input(open(7, 4), new int[]{0, 0}, stops, new int[][]{{6, 3}, {2, 1}, {2, 1}}, true), RULE);
        assertEquals(1, result.endCandidate());
        assertEquals(1, result.endLegMeters());
        assertEquals(3, result.totalMeters());
    }

    @Test
    void anUnconnectedCheckoutCandidateIsIgnored() {
        String[] rows = {
                "..#..",
                "..#.."};
        Result result = ShoppingRouteOrderPlanner.plan(
                input(rows, new int[]{0, 0}, new int[][]{{1, 1}}, new int[][]{{4, 0}}, true), RULE);
        assertEquals(-1, result.endCandidate());
        assertNull(result.endLegMeters());
    }

    @Test
    void listOrderKeepsTheRequestOrderAndStillReportsTheCheckoutLeg() {
        int[][] stops = {{4, 0}, {1, 0}};
        Result result = ShoppingRouteOrderPlanner.plan(
                input(open(5, 2), new int[]{0, 0}, stops, new int[][]{{0, 1}, {4, 1}}, false), RULE);
        assertFalse(result.optimized());
        assertEquals(Fallback.REQUESTED, result.fallback());
        assertEquals(List.of(List.of(0), List.of(1)), stopLists(result));
        assertEquals(List.of(4, 3), legs(result));
        assertEquals(0, result.endCandidate() == 0 ? 0 : -1); // last stop (1,0): (0,1) is 2 away, (4,1) is 4
        assertEquals(2, result.endLegMeters());
        assertEquals(9, result.totalMeters());
    }

    @Test
    void anExhaustedBudgetReturnsAValidOrderAndSaysSo() {
        int[][] stops = {{4, 0}, {4, 1}, {2, 1}, {1, 2}};
        RouteOrderRule tight = new RouteOrderRule(60, 8, 50, 0.01, 0.0001, 1, 250_000);
        Result result = ShoppingRouteOrderPlanner.plan(
                input(open(7, 4), new int[]{0, 0}, stops, new int[0][], true), tight);
        assertTrue(result.budgetExhausted());
        assertEquals(List.of(List.of(2), List.of(1), List.of(0), List.of(3)), stopLists(result)); // nearest neighbour
        assertEquals(11, result.totalMeters());
    }

    @Test
    void aGridAboveTheLimitGivesTheRequestOrderWithoutDistances() {
        RouteOrderRule small = new RouteOrderRule(60, 8, 50, 0.01, 0.0001, 200_000, 10);
        Result result = ShoppingRouteOrderPlanner.plan(
                input(open(5, 4), new int[]{0, 0}, new int[][]{{4, 0}, {1, 0}}, new int[0][], true), small);
        assertEquals(Fallback.GRID_TOO_LARGE, result.fallback());
        assertFalse(result.optimized());
        assertEquals(List.of(List.of(0), List.of(1)), stopLists(result));
        assertNull(result.totalMeters());
        assertNull(result.order().get(0).legMeters());
    }

    @Test
    void withoutAStartTheListOrderIsReturned() {
        Result result = ShoppingRouteOrderPlanner.plan(
                input(open(5, 2), null, new int[][]{{4, 0}, {1, 0}}, new int[0][], true), RULE);
        assertEquals(Fallback.NO_START, result.fallback());
        assertEquals(List.of(List.of(0), List.of(1)), stopLists(result));
        assertNull(result.totalMeters());
    }

    @Test
    void noStopsStillRoutesStartToCheckout() {
        Result result = ShoppingRouteOrderPlanner.plan(
                input(open(5, 2), new int[]{0, 0}, new int[][]{}, new int[][]{{3, 1}}, true), RULE);
        assertTrue(result.order().isEmpty());
        assertEquals(4, result.totalMeters());
        assertEquals(4, result.endLegMeters());
    }

    @Test
    void theSameInputGivesTheSameOutput() {
        int[][] stops = {{4, 0}, {4, 1}, {2, 1}, {1, 2}, {6, 3}};
        Result first = ShoppingRouteOrderPlanner.plan(
                input(open(7, 4), new int[]{0, 0}, stops, new int[][]{{0, 3}, {6, 0}}, true), RULE);
        Result second = ShoppingRouteOrderPlanner.plan(
                input(open(7, 4), new int[]{0, 0}, stops, new int[][]{{0, 3}, {6, 0}}, true), RULE);
        assertEquals(stopLists(first), stopLists(second));
        assertEquals(legs(first), legs(second));
        assertEquals(first.totalMeters(), second.totalMeters());
        assertEquals(first.endCandidate(), second.endCandidate());
    }
}
