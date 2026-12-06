package at.htl.service.route;

import at.htl.service.route.ShoppingRouteOrderPlanner.Input;
import at.htl.service.route.ShoppingRouteOrderPlanner.Result;
import at.htl.service.route.ShoppingRouteOrderPlanner.Visit;
import org.junit.jupiter.api.Test;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Random;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** 200 seeded random layouts; the legs are recomputed with an independent breadth-first search per leg. */
class ShoppingRouteOrderPlannerPropertyTest {

    /** Independent distance: queue of points, set of visited points, no shared code with the planner. */
    private static int naiveDistance(boolean[][] free, int[] from, int[] to) {
        if (!free[from[1]][from[0]] || !free[to[1]][to[0]]) {
            return -1;
        }
        Set<Long> seen = new HashSet<>();
        ArrayDeque<int[]> queue = new ArrayDeque<>();
        queue.add(new int[]{from[0], from[1], 0});
        seen.add(key(from[0], from[1]));
        int[][] moves = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}};
        while (!queue.isEmpty()) {
            int[] p = queue.poll();
            if (p[0] == to[0] && p[1] == to[1]) {
                return p[2];
            }
            for (int[] m : moves) {
                int x = p[0] + m[0];
                int y = p[1] + m[1];
                if (y >= 0 && y < free.length && x >= 0 && x < free[0].length && free[y][x] && seen.add(key(x, y))) {
                    queue.add(new int[]{x, y, p[2] + 1});
                }
            }
        }
        return -1;
    }

    private static long key(int x, int y) {
        return ((long) x << 32) | y;
    }

    @Test
    void randomLayoutsKeepTheInvariants() {
        for (int seed = 0; seed < 200; seed++) {
            Random random = new Random(seed);
            int cols = 8 + random.nextInt(53);
            int rows = 8 + random.nextInt(53);
            boolean[][] free = new boolean[rows][cols];
            for (boolean[] row : free) {
                java.util.Arrays.fill(row, true);
            }
            int shelves = random.nextInt(41);
            for (int s = 0; s < shelves; s++) {
                int w = 1 + random.nextInt(6);
                int h = 1 + random.nextInt(3);
                int x0 = random.nextInt(cols);
                int y0 = random.nextInt(rows);
                for (int y = y0; y < Math.min(rows, y0 + h); y++) {
                    for (int x = x0; x < Math.min(cols, x0 + w); x++) {
                        free[y][x] = false;
                    }
                }
            }
            boolean[] walkable = new boolean[cols * rows];
            List<int[]> freeCells = new ArrayList<>();
            for (int y = 0; y < rows; y++) {
                for (int x = 0; x < cols; x++) {
                    walkable[y * cols + x] = free[y][x];
                    if (free[y][x]) {
                        freeCells.add(new int[]{x, y});
                    }
                }
            }
            if (freeCells.isEmpty()) {
                continue;
            }
            int[] start = freeCells.get(random.nextInt(freeCells.size()));
            int stopCount = 1 + random.nextInt(30);
            int[][] stops = new int[stopCount][];
            int[] stopCells = new int[stopCount];
            for (int i = 0; i < stopCount; i++) {
                stops[i] = freeCells.get(random.nextInt(freeCells.size()));
                stopCells[i] = stops[i][1] * cols + stops[i][0];
            }
            int[][] ends = new int[random.nextInt(3)][];
            int[] endCells = new int[ends.length];
            for (int i = 0; i < ends.length; i++) {
                ends[i] = freeCells.get(random.nextInt(freeCells.size()));
                endCells[i] = ends[i][1] * cols + ends[i][0];
            }
            int startCell = start[1] * cols + start[0];
            String label = "seed " + seed;

            Result result = ShoppingRouteOrderPlanner.plan(
                    new Input(cols, rows, walkable, startCell, stopCells, endCells, true), RouteOrderRule.DEFAULT);

            // every stop exactly once: in order or not connected
            Set<Integer> seen = new HashSet<>();
            for (Visit visit : result.order()) {
                for (int stop : visit.stops()) {
                    assertTrue(seen.add(stop), label);
                }
            }
            for (int stop : result.notConnected()) {
                assertTrue(seen.add(stop), label);
                assertEquals(-1, naiveDistance(free, start, stops[stop]), label);
            }
            assertEquals(stopCount, seen.size(), label);

            // legs and total recomputed by the independent search
            int[] previous = start;
            long total = 0;
            List<int[]> visited = new ArrayList<>();
            for (Visit visit : result.order()) {
                int[] cell = {visit.cell() % cols, visit.cell() / cols};
                int expected = naiveDistance(free, previous, cell);
                assertEquals(expected, visit.legMeters(), label);
                total += expected;
                previous = cell;
                visited.add(cell);
            }
            if (result.endCandidate() >= 0) {
                int[] end = ends[result.endCandidate()];
                int expected = naiveDistance(free, previous, end);
                assertEquals(expected, result.endLegMeters(), label);
                total += expected;
            }
            assertEquals(total, result.totalMeters().longValue(), label);

            // nearest neighbour (independent, tie by lower index) is not shorter than the 2-opt result when open
            if (result.endCandidate() < 0) {
                assertTrue(total <= naiveNearestLength(free, start, stops, result), label);
            }
        }
    }

    /** Nearest neighbour over the connected stops, merged by cell, equal distances keep the lower first index. */
    private static long naiveNearestLength(boolean[][] free, int[] start, int[][] stops, Result result) {
        List<int[]> remaining = new ArrayList<>();
        Set<Long> cells = new HashSet<>();
        Set<Integer> skipped = new HashSet<>();
        for (int s : result.notConnected()) {
            skipped.add(s);
        }
        for (int i = 0; i < stops.length; i++) {
            if (!skipped.contains(i) && cells.add(key(stops[i][0], stops[i][1]))) {
                remaining.add(stops[i]);
            }
        }
        long total = 0;
        int[] current = start;
        while (!remaining.isEmpty()) {
            int best = 0;
            int bestDistance = Integer.MAX_VALUE;
            for (int i = 0; i < remaining.size(); i++) {
                int d = naiveDistance(free, current, remaining.get(i));
                if (d < bestDistance) {
                    bestDistance = d;
                    best = i;
                }
            }
            total += bestDistance;
            current = remaining.remove(best);
        }
        return total;
    }
}
