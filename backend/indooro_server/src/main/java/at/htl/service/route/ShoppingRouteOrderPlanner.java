package at.htl.service.route;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Orders stops as a tour on a walkable cell grid (capability {@code shopping-route-order}).
 *
 * <p>Pure: no CDI, no I/O, no clock, no random source. Distances are the lengths of the shortest 4-neighbour paths
 * over walkable cells with unit edge length (one breadth-first search per node). In optimized mode the tour is
 * built by nearest neighbour (a candidate replaces the best one only if it is shorter by more than
 * {@link RouteOrderRule#nearestTieEpsilon()}, so equal distances keep the lower request index) and improved by 2-opt
 * on the open path with fixed start and, when a checkout end is used, fixed end. The work of 2-opt is bounded by a
 * counted budget ({@link RouteOrderRule#maxMoveEvaluations()}), not by time.
 */
public final class ShoppingRouteOrderPlanner {

    private static final int INF = Integer.MAX_VALUE;
    private static final int[][] STEPS = {{1, 0}, {0, 1}, {-1, 0}, {0, -1}};

    private ShoppingRouteOrderPlanner() {
    }

    /** Why the answer is the list order although a tour was possible or requested. */
    public enum Fallback {
        REQUESTED, NO_START, GRID_TOO_LARGE
    }

    /**
     * @param cols      grid width in cells
     * @param rows      grid height in cells
     * @param walkable  walkable mask, {@code cols * rows} long (may be null when the grid exceeds the routing limit)
     * @param startCell start cell id ({@code j * cols + i}) or -1 when there is none
     * @param stopCells per stop in request order: the cell it is visited at, or -1 when the stop cannot be routed
     *                  (the caller reports those). When the grid exceeds the routing limit the values are only
     *                  grouping keys (equal key, one visit)
     * @param endCells  checkout candidate cells in element order (-1 for an unusable candidate); null or empty
     *                  gives an open path
     * @param optimized false for the requested list order
     */
    public record Input(int cols, int rows, boolean[] walkable, int startCell, int[] stopCells, int[] endCells,
                        boolean optimized) {
    }

    /** One visit: the request indexes of its stops, its cell (-1 when unknown) and the leg length (null when unknown). */
    public record Visit(int[] stops, int cell, Integer legMeters) {
    }

    /**
     * @param optimized       true when the order is the result of nearest neighbour and 2-opt
     * @param fallback        null in optimized mode
     * @param order           visits in tour order
     * @param endCandidate    index into {@link Input#endCells()} of the chosen checkout, or -1
     * @param endLegMeters    leg from the last visit (or the start) to the checkout, null without checkout
     * @param totalMeters     length of the tour including the checkout leg, null when distances were not computed
     * @param notConnected    request indexes of stops whose cell is not connected to the start, ascending
     * @param budgetExhausted true when the 2-opt budget ended the improvement
     * @param moveEvaluations 2-opt moves evaluated (0 in list order and in the unmeasured fallbacks)
     * @param cellVisits      cells taken from the breadth-first queues of all searches (work count, no behaviour)
     */
    public record Result(boolean optimized, Fallback fallback, List<Visit> order, int endCandidate,
                         Integer endLegMeters, Integer totalMeters, int[] notConnected, boolean budgetExhausted,
                         long moveEvaluations, long cellVisits) {
    }

    public static Result plan(Input input, RouteOrderRule rule) {
        int[] stopCells = input.stopCells();

        // Visits: stops with the same cell form one visit; visit index order = smallest request index order.
        Map<Integer, List<Integer>> groups = new LinkedHashMap<>();
        for (int i = 0; i < stopCells.length; i++) {
            if (stopCells[i] >= 0) {
                groups.computeIfAbsent(stopCells[i], key -> new ArrayList<>()).add(i);
            }
        }

        if ((long) input.cols() * input.rows() > rule.maxRoutingCells() || input.walkable() == null) {
            return unmeasured(groups, Fallback.GRID_TOO_LARGE, false);
        }
        if (input.startCell() < 0) {
            return unmeasured(groups, Fallback.NO_START, true);
        }

        int cells = input.cols() * input.rows();
        long[] visits = {0};
        int m = groups.size();
        int[] vcell = new int[m];
        int[][] vstops = new int[m][];
        int index = 0;
        for (Map.Entry<Integer, List<Integer>> entry : groups.entrySet()) {
            vcell[index] = entry.getKey();
            vstops[index] = entry.getValue().stream().mapToInt(Integer::intValue).toArray();
            index++;
        }
        int[] ends = input.endCells() == null ? new int[0] : input.endCells();

        // Distances from the start.
        int[] queue = new int[cells];
        int[] dist = new int[cells];
        boolean[] target = new boolean[cells];
        markTargets(target, vcell, ends);
        bfs(input, input.startCell(), dist, queue, target, visits);
        int[] dStart = new int[m];
        List<Integer> reachable = new ArrayList<>();
        List<Integer> disconnected = new ArrayList<>();
        for (int v = 0; v < m; v++) {
            dStart[v] = dist[vcell[v]] < 0 ? INF : dist[vcell[v]];
            if (dStart[v] == INF) {
                disconnected.add(v);
            } else {
                reachable.add(v);
            }
        }
        int[] notConnected = disconnected.stream().flatMapToInt(v -> Arrays.stream(vstops[v])).sorted().toArray();

        // Usable checkout candidates: connected to the start, at most maxCheckoutCandidates, element order.
        List<Integer> candidates = new ArrayList<>();
        List<Integer> candidateStartDistance = new ArrayList<>();
        for (int k = 0; k < ends.length && candidates.size() < rule.maxCheckoutCandidates(); k++) {
            if (ends[k] >= 0 && dist[ends[k]] >= 0) {
                candidates.add(k);
                candidateStartDistance.add(dist[ends[k]]);
            }
        }

        // Distances between visits and to the candidates (one search per reachable visit).
        int r = reachable.size();
        int[] rcell = new int[r];
        int[] rToV = new int[r];
        for (int a = 0; a < r; a++) {
            rToV[a] = reachable.get(a);
            rcell[a] = vcell[rToV[a]];
        }
        int[] dS = new int[r];
        int[][] dm = new int[r][r];
        int[][] dE = new int[candidates.size()][r];
        for (int a = 0; a < r; a++) {
            dS[a] = dStart[rToV[a]];
        }
        Arrays.fill(target, false);
        markTargets(target, rcell, candidates.stream().mapToInt(k -> ends[k]).toArray());
        for (int a = 0; a < r; a++) {
            bfs(input, rcell[a], dist, queue, target, visits);
            for (int b = 0; b < r; b++) {
                dm[a][b] = dist[rcell[b]];
            }
            for (int c = 0; c < candidates.size(); c++) {
                dE[c][a] = dist[ends[candidates.get(c)]];
            }
        }

        int[] path = new int[r];
        int chosenEnd = -1;
        boolean exhausted = false;
        long moveEvaluations = 0;
        if (!input.optimized()) {
            for (int a = 0; a < r; a++) {
                path[a] = a;
            }
            if (!candidates.isEmpty()) {
                int best = Integer.MAX_VALUE;
                for (int c = 0; c < candidates.size(); c++) {
                    int leg = r == 0 ? candidateStartDistance.get(c) : dE[c][path[r - 1]];
                    if (leg < best) {
                        best = leg;
                        chosenEnd = c;
                    }
                }
            }
        } else {
            int[] nearest = nearestNeighbour(r, dS, dm, rule.nearestTieEpsilon());
            long[] budget = {0};
            boolean[] cut = {false};
            if (candidates.isEmpty()) {
                path = nearest;
                twoOpt(path, dS, dm, null, rule, budget, cut);
            } else {
                long bestTotal = Long.MAX_VALUE;
                for (int c = 0; c < candidates.size(); c++) {
                    int[] trial = nearest.clone();
                    twoOpt(trial, dS, dm, dE[c], rule, budget, cut);
                    long total = openLength(trial, dS, dm) + (r == 0 ? candidateStartDistance.get(c) : dE[c][trial[r - 1]]);
                    if (total < bestTotal) { // strict: ties keep the lower element index
                        bestTotal = total;
                        path = trial;
                        chosenEnd = c;
                    }
                }
            }
            exhausted = cut[0];
            moveEvaluations = budget[0];
        }

        List<Visit> order = new ArrayList<>();
        long total = 0;
        for (int t = 0; t < r; t++) {
            int leg = t == 0 ? dS[path[t]] : dm[path[t - 1]][path[t]];
            total += leg;
            int v = rToV[path[t]];
            order.add(new Visit(vstops[v], vcell[v], leg));
        }
        Integer endLeg = null;
        int endCandidate = -1;
        if (chosenEnd >= 0) {
            endLeg = r == 0 ? candidateStartDistance.get(chosenEnd) : dE[chosenEnd][path[r - 1]];
            total += endLeg;
            endCandidate = candidates.get(chosenEnd);
        }
        return new Result(input.optimized(), input.optimized() ? null : Fallback.REQUESTED, order, endCandidate,
                endLeg, (int) total, notConnected, exhausted, moveEvaluations, visits[0]);
    }

    /** List order without distances: grid too large or no start. */
    private static Result unmeasured(Map<Integer, List<Integer>> groups, Fallback fallback, boolean knownCells) {
        List<Visit> order = new ArrayList<>();
        for (Map.Entry<Integer, List<Integer>> entry : groups.entrySet()) {
            order.add(new Visit(entry.getValue().stream().mapToInt(Integer::intValue).toArray(),
                    knownCells ? entry.getKey() : -1, null));
        }
        return new Result(false, fallback, order, -1, null, null, new int[0], false, 0, 0);
    }

    private static void markTargets(boolean[] target, int[] first, int[] second) {
        for (int cell : first) {
            if (cell >= 0) {
                target[cell] = true;
            }
        }
        for (int cell : second) {
            if (cell >= 0) {
                target[cell] = true;
            }
        }
    }

    /**
     * Breadth-first search over walkable cells; {@code dist} holds -1 for cells that were not reached. Stops early
     * when every marked target cell has been reached (cells not reached before that stay -1 only if they are not
     * targets, so target distances are exact).
     */
    private static void bfs(Input input, int source, int[] dist, int[] queue, boolean[] target, long[] visits) {
        int cols = input.cols();
        int rows = input.rows();
        boolean[] walkable = input.walkable();
        Arrays.fill(dist, -1);
        int remaining = 0;
        for (boolean marked : target) {
            if (marked) {
                remaining++;
            }
        }
        if (!walkable[source]) {
            return;
        }
        int head = 0;
        int tail = 0;
        dist[source] = 0;
        queue[tail++] = source;
        if (target[source]) {
            remaining--;
        }
        while (head < tail && remaining > 0) {
            int cell = queue[head++];
            visits[0]++;
            int cx = cell % cols;
            int cy = cell / cols;
            for (int[] step : STEPS) {
                int nx = cx + step[0];
                int ny = cy + step[1];
                if (nx < 0 || ny < 0 || nx >= cols || ny >= rows) {
                    continue;
                }
                int next = ny * cols + nx;
                if (walkable[next] && dist[next] < 0) {
                    dist[next] = dist[cell] + 1;
                    queue[tail++] = next;
                    if (target[next]) {
                        remaining--;
                    }
                }
            }
        }
    }

    private static int[] nearestNeighbour(int r, int[] dS, int[][] dm, double epsilon) {
        int[] path = new int[r];
        boolean[] used = new boolean[r];
        int current = -1;
        for (int t = 0; t < r; t++) {
            int best = -1;
            double bestDistance = Double.POSITIVE_INFINITY;
            for (int c = 0; c < r; c++) {
                if (used[c]) {
                    continue;
                }
                double d = current < 0 ? dS[c] : dm[current][c];
                if (best < 0 || d < bestDistance - epsilon) {
                    best = c;
                    bestDistance = d;
                }
            }
            used[best] = true;
            path[t] = best;
            current = best;
        }
        return path;
    }

    /** 2-opt on the open path; same loop order as the iOS planner. {@code dEnd} is null for a free end. */
    private static void twoOpt(int[] path, int[] dS, int[][] dm, int[] dEnd, RouteOrderRule rule, long[] budget,
                               boolean[] cut) {
        int count = path.length;
        if (count < 2) {
            return;
        }
        for (int pass = 0; pass < rule.maxPasses(); pass++) {
            boolean improved = false;
            for (int i = 0; i < count - 1; i++) {
                for (int j = i + 1; j < count; j++) {
                    if (budget[0] >= rule.maxMoveEvaluations()) {
                        cut[0] = true;
                        return;
                    }
                    budget[0]++;
                    int removed = i == 0 ? dS[path[i]] : dm[path[i - 1]][path[i]];
                    int added = i == 0 ? dS[path[j]] : dm[path[i - 1]][path[j]];
                    if (j < count - 1) {
                        removed += dm[path[j]][path[j + 1]];
                        added += dm[path[i]][path[j + 1]];
                    } else if (dEnd != null) {
                        removed += dEnd[path[j]];
                        added += dEnd[path[i]];
                    }
                    if (removed - added > rule.minGainMeters()) {
                        for (int lo = i, hi = j; lo < hi; lo++, hi--) {
                            int swap = path[lo];
                            path[lo] = path[hi];
                            path[hi] = swap;
                        }
                        improved = true;
                    }
                }
            }
            if (!improved) {
                break;
            }
        }
    }

    private static long openLength(int[] path, int[] dS, int[][] dm) {
        long total = 0;
        for (int t = 0; t < path.length; t++) {
            total += t == 0 ? dS[path[t]] : dm[path[t - 1]][path[t]];
        }
        return total;
    }
}
