package at.htl.admin.readiness;

import at.htl.admin.readiness.ReadinessDtos.Bounds;
import at.htl.admin.readiness.ReadinessDtos.FindingLocation;
import at.htl.admin.readiness.ReadinessDtos.IsolatedRegion;
import at.htl.admin.readiness.ReadinessDtos.ReachabilitySummary;
import at.htl.admin.readiness.ReadinessDtos.ReadinessFinding;
import at.htl.admin.readiness.ReadinessDtos.Severity;
import com.fasterxml.jackson.databind.JsonNode;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;

/**
 * Can a customer walk from the entrance to every shelf? Pure analysis of a layout document on the 1 m cell grid
 * of the spatial store model, plus a 0.25 m sub-raster pass for corridor width. No CDI, no I/O.
 *
 * <p>Rules (OpenSpec change {@code add-layout-reachability-validation}, design decisions 2 to 4):
 * <ul>
 *   <li>Components are labelled by breadth-first search over 4-connected walkable cells ({@link SpatialModel}).</li>
 *   <li>Reference set R: components that own a walkable cell in an entrance footprint expanded by one cell; the
 *       largest component (lowest id on ties) when the layout has no entrance.</li>
 *   <li>Time and memory are linear in the cell count; the analysis runs only for 1 to 1 000 000 cells.</li>
 * </ul>
 * The result does not depend on the order of the elements in the layout.
 */
public final class LayoutReachabilityAnalyzer {

    private static final org.jboss.logging.Logger LOG = org.jboss.logging.Logger.getLogger(LayoutReachabilityAnalyzer.class);

    static final String SHELF_UNREACHABLE = "SHELF_UNREACHABLE";
    static final String SHELF_ACCESS_BLOCKED = "SHELF_ACCESS_BLOCKED";
    static final String WALKABLE_DISCONNECTED = "WALKABLE_DISCONNECTED";
    static final String ENTRANCE_NOT_CONNECTED = "ENTRANCE_NOT_CONNECTED";
    static final String CHECKOUT_NOT_CONNECTED = "CHECKOUT_NOT_CONNECTED";
    static final String AISLE_TOO_NARROW = "AISLE_TOO_NARROW";
    static final String REACHABILITY_NOT_COMPUTED = "REACHABILITY_NOT_COMPUTED";

    /** Order of the codes inside the result; the report sorts BLOCKING before WARNING on top of it. */
    private static final List<String> CODE_ORDER = List.of(SHELF_UNREACHABLE, SHELF_ACCESS_BLOCKED,
            WALKABLE_DISCONNECTED, ENTRANCE_NOT_CONNECTED, CHECKOUT_NOT_CONNECTED, AISLE_TOO_NARROW,
            REACHABILITY_NOT_COMPUTED);
    private static final int MAX_ELEMENT_IDS = 10;
    private static final double TOUCH_EPSILON = 0.25; // one sub-cell: footprints are rounded to the sub-raster
    private static final int[][] STEPS = {{1, 0}, {0, 1}, {-1, 0}, {0, -1}};

    /** Findings and summary. {@code findings} is ordered by code, element id, component id. */
    record Result(boolean computed, boolean aisleWidthComputed, List<ReadinessFinding> findings,
                  ReachabilitySummary summary) {
    }

    private LayoutReachabilityAnalyzer() {
    }

    /**
     * Findings of a saved or activated layout version: no product list, so no target shelves and
     * {@code WALKABLE_DISCONNECTED} is always WARNING. Never throws; an unexpected failure is reported as
     * "not computed" so that saving and activation are never blocked by the analysis.
     */
    public static ReadinessDtos.ReachabilityResult forLayoutResponse(JsonNode layout) {
        try {
            Result result = analyze(layout, Set.of());
            return new ReadinessDtos.ReachabilityResult(result.computed(), result.findings());
        } catch (RuntimeException failure) {
            LOG.warn("Reachability analysis failed; reporting REACHABILITY_NOT_COMPUTED", failure);
            return new ReadinessDtos.ReachabilityResult(false, List.of(new ReadinessFinding(Severity.WARNING,
                    REACHABILITY_NOT_COMPUTED, "Die Erreichbarkeit wurde nicht berechnet: interner Fehler bei der Analyse.",
                    null, null, null, null)));
        }
    }

    static Result analyze(JsonNode layout, Set<String> targetShelfIds) {
        return analyze(layout, targetShelfIds, ReachabilityRule.DEFAULT);
    }

    /**
     * @param layout         layout document (gridSize, elements, optional boundary)
     * @param targetShelfIds ids of the shelves a product points to; empty when no product list is available
     */
    static Result analyze(JsonNode layout, Set<String> targetShelfIds, ReachabilityRule rule) {
        JsonNode grid = layout == null ? null : layout.get("gridSize");
        int cols = grid == null ? 0 : SpatialModel.gridDimension(grid.get("width"));
        int rows = grid == null ? 0 : SpatialModel.gridDimension(grid.get("height"));
        if (cols < 1 || rows < 1 || (long) cols * rows > rule.maxCells()) {
            ReadinessFinding notComputed = new ReadinessFinding(Severity.WARNING, REACHABILITY_NOT_COMPUTED,
                    "Die Erreichbarkeit wurde nicht berechnet: Das Gitter fehlt, ist kleiner als 1 m oder hat mehr als "
                            + rule.maxCells() + " Zellen.", null, null, null, null);
            return new Result(false, false, List.of(notComputed),
                    new ReachabilitySummary(false, false, 1.0, 0, List.of(), List.of()));
        }

        SpatialModel model = SpatialModel.derive(layout);
        int componentCount = model.components.size();
        List<ReadinessFinding> findings = new ArrayList<>();

        // Reference set: components next to an entrance, or the largest component without entrance.
        Set<Integer> reference = new TreeSet<>();
        List<SpatialModel.Element> entrances = new ArrayList<>();
        for (SpatialModel.Element element : model.elements) {
            if ("entrance".equals(element.type()) && element.valid()) {
                entrances.add(element);
            }
        }
        Map<Integer, Set<Integer>> entranceComponents = new HashMap<>();
        for (SpatialModel.Element entrance : entrances) {
            Set<Integer> own = new TreeSet<>();
            for (int cell : expandedFootprint(model, entrance)) {
                if (model.walkable[cell]) {
                    own.add(model.componentOf[cell]);
                }
            }
            entranceComponents.put(entrance.index(), own);
            reference.addAll(own);
        }
        if (entrances.isEmpty() && componentCount > 0) {
            int largest = 0;
            for (SpatialModel.Component component : model.components) {
                if (component.size() > model.components.get(largest).size()) {
                    largest = component.number();
                }
            }
            reference.add(largest);
        }

        // Shelves and checkouts.
        List<SpatialModel.Element> shelves = new ArrayList<>();
        List<SpatialModel.Element> checkouts = new ArrayList<>();
        for (SpatialModel.Element element : model.elements) {
            if (!element.blocks()) {
                continue;
            }
            if ("checkout".equals(element.type())) {
                checkouts.add(element);
            } else if (ShelfMatching.categoryBase(element.category()) != null) {
                shelves.add(element);
            }
        }

        Set<Integer> shelfRingComponents = new HashSet<>();
        Set<Integer> targetAccessComponents = new HashSet<>();
        Map<Integer, TreeSet<String>> shelfIdsByComponent = new HashMap<>();
        for (SpatialModel.Element shelf : shelves) {
            int[] footprint = model.footprint(shelf);
            SpatialModel.Access access = model.access(shelf, footprint, reference);
            Set<Integer> ringComponents = new TreeSet<>();
            for (int cell : access.ring()) {
                ringComponents.add(model.componentOf[cell]);
            }
            shelfRingComponents.addAll(ringComponents);
            for (int component : ringComponents) {
                if (shelf.id() != null && !reference.contains(component)) {
                    shelfIdsByComponent.computeIfAbsent(component, key -> new TreeSet<>(ELEMENT_ID_ORDER)).add(shelf.id());
                }
            }
            if (!access.reachable()) {
                if (access.accessCell() >= 0 && shelf.id() != null && targetShelfIds.contains(shelf.id())) {
                    targetAccessComponents.add(model.componentOf[access.accessCell()]);
                }
                findings.add(shelfFinding(Severity.BLOCKING, SHELF_UNREACHABLE, shelf,
                        "Regal " + label(shelf) + " ist vom Eingang nicht erreichbar."));
            } else if (shelf.accessAngle() != null) {
                Set<Integer> footprintSet = new HashSet<>();
                for (int cell : footprint) {
                    footprintSet.add(cell);
                }
                Set<Integer> pool = new HashSet<>();
                for (int cell : access.ring()) {
                    if (reference.contains(model.componentOf[cell])) {
                        pool.add(cell);
                    }
                }
                if (model.sideCells(SpatialModel.designatedSide(shelf), footprintSet, pool).isEmpty()) {
                    findings.add(shelfFinding(Severity.WARNING, SHELF_ACCESS_BLOCKED, shelf,
                            "Regal " + label(shelf) + ": Die vorgesehene Zugangsseite ist blockiert; die App wuerde zu einer "
                                    + "anderen Seite routen."));
                }
            }
        }

        for (SpatialModel.Element checkout : checkouts) {
            SpatialModel.Access access = model.access(checkout, reference);
            if (!access.reachable()) {
                findings.add(shelfFinding(Severity.WARNING, CHECKOUT_NOT_CONNECTED, checkout,
                        "Die Kasse" + (checkout.id() == null ? "" : " " + checkout.id()) + " ist vom Eingang nicht erreichbar."));
            }
        }

        // Entrances.
        for (SpatialModel.Element entrance : entrances) {
            Set<Integer> own = entranceComponents.get(entrance.index());
            boolean noFloor = own.isEmpty();
            boolean cutOff = !noFloor && !shelfRingComponents.isEmpty() && Collections.disjoint(own, shelfRingComponents);
            if (noFloor || cutOff) {
                findings.add(boundsFinding(Severity.BLOCKING, ENTRANCE_NOT_CONNECTED, entrance,
                        noFloor ? "Der Eingang ist von Regalen oder Waenden zugestellt: Neben ihm gibt es keine begehbare Zelle."
                                : "Der Eingang liegt in einem Bereich ohne Regalzugang; die Regale sind von dort nicht erreichbar.",
                        null));
            }
        }

        // Isolated regions.
        int[] size = new int[componentCount];
        int[] minX = new int[componentCount];
        int[] minY = new int[componentCount];
        int[] maxX = new int[componentCount];
        int[] maxY = new int[componentCount];
        long[] sumX = new long[componentCount];
        long[] sumY = new long[componentCount];
        Arrays.fill(minX, Integer.MAX_VALUE);
        Arrays.fill(minY, Integer.MAX_VALUE);
        Arrays.fill(maxX, -1);
        Arrays.fill(maxY, -1);
        for (int cell = 0; cell < model.cellCount(); cell++) {
            int component = model.componentOf[cell];
            if (component < 0 || reference.contains(component)) {
                continue;
            }
            int x = cell % cols;
            int y = cell / cols;
            size[component]++;
            sumX[component] += x;
            sumY[component] += y;
            minX[component] = Math.min(minX[component], x);
            maxX[component] = Math.max(maxX[component], x);
            minY[component] = Math.min(minY[component], y);
            maxY[component] = Math.max(maxY[component], y);
        }
        List<IsolatedRegion> regions = new ArrayList<>();
        for (int component = 0; component < componentCount; component++) {
            if (reference.contains(component) || size[component] < rule.minIsolatedRegionCells()) {
                continue;
            }
            String id = componentId(component);
            Bounds bounds = new Bounds(round(minX[component]), round(minY[component]),
                    round(maxX[component] + 1.0), round(maxY[component] + 1.0));
            boolean containsShelves = shelfRingComponents.contains(component);
            boolean blocking = targetAccessComponents.contains(component);
            regions.add(new IsolatedRegion(id, size[component], bounds, containsShelves));
            List<String> ids = shelfIdsByComponent.containsKey(component)
                    ? shelfIdsByComponent.get(component).stream().limit(MAX_ELEMENT_IDS).toList() : List.of();
            double cx = round((double) sumX[component] / size[component] + 0.5);
            double cy = round((double) sumY[component] / size[component] + 0.5);
            findings.add(new ReadinessFinding(blocking ? Severity.BLOCKING : Severity.WARNING, WALKABLE_DISCONNECTED,
                    "Begehbarer Bereich " + id + " (" + size[component] + " Zellen, x " + fmt(bounds.minX()) + " bis "
                            + fmt(bounds.maxX()) + " m, y " + fmt(bounds.minY()) + " bis " + fmt(bounds.maxY())
                            + " m) ist vom Eingang nicht erreichbar"
                            + (blocking ? " und enthaelt ein Regal, zu dem Produkte fuehren." : "."),
                    null, null, null, null, new FindingLocation(cx, cy, bounds, ids, id)));
        }

        // Corridor width.
        boolean aisleWidthComputed = (long) cols * rows <= rule.maxAisleGridAreaM2();
        if (aisleWidthComputed) {
            findings.addAll(narrowAisles(model, reference, rule));
        }

        findings.sort(FINDING_ORDER);
        List<String> referenceIds = new ArrayList<>();
        for (int component : reference) {
            referenceIds.add(componentId(component));
        }
        return new Result(true, aisleWidthComputed, List.copyOf(findings),
                new ReachabilitySummary(true, aisleWidthComputed, 1.0, componentCount, referenceIds, regions));
    }

    // ---------------------------------------------------------------- aisle width

    private static List<ReadinessFinding> narrowAisles(SpatialModel model, Set<Integer> reference, ReachabilityRule rule) {
        int scale = rule.subdivision();
        double sub = rule.subCellSizeM();
        int sw = model.cols * scale;
        int sh = model.rows * scale;
        boolean[] solid = new boolean[sw * sh];
        for (SpatialModel.Element element : model.elements) {
            if (element.blocks()) {
                SpatialModel.forEachFootprintCell(element, sw, sh, scale, cell -> solid[cell] = true);
            }
        }
        applyOutline(model, solid, scale, sw, sh);

        int[] runX = new int[sw * sh];
        for (int y = 0; y < sh; y++) {
            int x = 0;
            while (x < sw) {
                if (solid[y * sw + x]) {
                    x++;
                    continue;
                }
                int end = x;
                while (end < sw && !solid[y * sw + end]) {
                    end++;
                }
                for (int k = x; k < end; k++) {
                    runX[y * sw + k] = end - x;
                }
                x = end;
            }
        }
        boolean[] narrow = new boolean[sw * sh];
        for (int x = 0; x < sw; x++) {
            int y = 0;
            while (y < sh) {
                if (solid[y * sw + x]) {
                    y++;
                    continue;
                }
                int end = y;
                while (end < sh && !solid[end * sw + x]) {
                    end++;
                }
                int runY = end - y;
                for (int k = y; k < end; k++) {
                    int rx = runX[k * sw + x];
                    int clearance = Math.min(rx, runY);
                    int length = Math.max(rx, runY);
                    narrow[k * sw + x] = clearance * sub < rule.minAisleWidthM() && length * sub >= rule.aisleCorridorMinLengthM();
                }
                y = end;
            }
        }

        // Axis-aligned bounds of the blocking elements, for the "touching element" list.
        List<SpatialModel.Element> blockers = new ArrayList<>();
        List<double[]> blockerBounds = new ArrayList<>();
        for (SpatialModel.Element element : model.elements) {
            if (element.blocks() && element.id() != null) {
                blockers.add(element);
                blockerBounds.add(elementBounds(element));
            }
        }

        List<ReadinessFinding> result = new ArrayList<>();
        boolean[] seen = new boolean[sw * sh];
        int[] queue = new int[sw * sh];
        for (int start = 0; start < narrow.length; start++) {
            if (!narrow[start] || seen[start]) {
                continue;
            }
            int head = 0;
            int tail = 0;
            queue[tail++] = start;
            seen[start] = true;
            int gMinX = Integer.MAX_VALUE;
            int gMinY = Integer.MAX_VALUE;
            int gMaxX = -1;
            int gMaxY = -1;
            long gSumX = 0;
            long gSumY = 0;
            boolean inReference = false;
            while (head < tail) {
                int cell = queue[head++];
                int x = cell % sw;
                int y = cell / sw;
                gMinX = Math.min(gMinX, x);
                gMaxX = Math.max(gMaxX, x);
                gMinY = Math.min(gMinY, y);
                gMaxY = Math.max(gMaxY, y);
                gSumX += x;
                gSumY += y;
                if (!inReference) {
                    // Sub-cells between two blocks lie in a 1 m cell that the 1 m raster treats as blocked (it rounds
                    // footprints up), so the parent cell or one of its four neighbours must be in R.
                    int px = x / scale;
                    int py = y / scale;
                    inReference = inReference(model, reference, px, py)
                            || inReference(model, reference, px + 1, py) || inReference(model, reference, px - 1, py)
                            || inReference(model, reference, px, py + 1) || inReference(model, reference, px, py - 1);
                }
                for (int[] step : STEPS) {
                    int nx = x + step[0];
                    int ny = y + step[1];
                    if (nx < 0 || ny < 0 || nx >= sw || ny >= sh) {
                        continue;
                    }
                    int next = ny * sw + nx;
                    if (narrow[next] && !seen[next]) {
                        seen[next] = true;
                        queue[tail++] = next;
                    }
                }
            }
            if (tail < rule.aisleMinGroupSubCells() || !inReference) {
                continue;
            }
            Bounds bounds = new Bounds(round(gMinX * sub), round(gMinY * sub), round((gMaxX + 1) * sub), round((gMaxY + 1) * sub));
            double cx = round(((double) gSumX / tail + 0.5) * sub);
            double cy = round(((double) gSumY / tail + 0.5) * sub);
            TreeSet<String> touching = new TreeSet<>(ELEMENT_ID_ORDER);
            double lowX = gMinX * sub - TOUCH_EPSILON;
            double lowY = gMinY * sub - TOUCH_EPSILON;
            double highX = (gMaxX + 1) * sub + TOUCH_EPSILON;
            double highY = (gMaxY + 1) * sub + TOUCH_EPSILON;
            for (int k = 0; k < blockers.size(); k++) {
                double[] b = blockerBounds.get(k);
                if (b[0] <= highX && b[1] >= lowX && b[2] <= highY && b[3] >= lowY) {
                    touching.add(blockers.get(k).id());
                }
            }
            result.add(new ReadinessFinding(Severity.WARNING, AISLE_TOO_NARROW,
                    "Gang bei x " + fmt(cx) + " m, y " + fmt(cy) + " m ist schmaler als " + fmt(rule.minAisleWidthM())
                            + " m (" + tail + " Teilzellen zu 0,25 m).",
                    null, null, null, null,
                    new FindingLocation(cx, cy, bounds, touching.stream().limit(MAX_ELEMENT_IDS).toList(), null)));
        }
        return result;
    }

    private static boolean inReference(SpatialModel model, Set<Integer> reference, int x, int y) {
        if (x < 0 || y < 0 || x >= model.cols || y >= model.rows) {
            return false;
        }
        int component = model.componentOf[y * model.cols + x];
        return component >= 0 && reference.contains(component);
    }

    /** Marks sub-cells whose centre lies outside the outline polygon as solid. */
    private static void applyOutline(SpatialModel model, boolean[] solid, int scale, int sw, int sh) {
        double[][] polygon = model.polygon;
        if (polygon == null) {
            return;
        }
        double sub = 1.0 / scale;
        for (int y = 0; y < sh; y++) {
            for (int x = 0; x < sw; x++) {
                if (!solid[y * sw + x] && !SpatialModel.inPolygon((x + 0.5) * sub, (y + 0.5) * sub, polygon)) {
                    solid[y * sw + x] = true;
                }
            }
        }
    }

    // ------------------------------------------------------------------ helpers

    /** The footprint cells of an element expanded by one cell in every direction (bounding rectangle), clipped. */
    private static int[] expandedFootprint(SpatialModel model, SpatialModel.Element element) {
        int[] footprint = model.footprint(element);
        if (footprint.length == 0) {
            return new int[0];
        }
        int minX = Integer.MAX_VALUE;
        int maxX = Integer.MIN_VALUE;
        int minY = Integer.MAX_VALUE;
        int maxY = Integer.MIN_VALUE;
        for (int cell : footprint) {
            minX = Math.min(minX, cell % model.cols);
            maxX = Math.max(maxX, cell % model.cols);
            minY = Math.min(minY, cell / model.cols);
            maxY = Math.max(maxY, cell / model.cols);
        }
        List<Integer> cells = new ArrayList<>();
        for (int y = Math.max(0, minY - 1); y <= Math.min(model.rows - 1, maxY + 1); y++) {
            for (int x = Math.max(0, minX - 1); x <= Math.min(model.cols - 1, maxX + 1); x++) {
                cells.add(y * model.cols + x);
            }
        }
        return cells.stream().mapToInt(Integer::intValue).toArray();
    }

    /** Axis-aligned bounds {minX, maxX, minY, maxY} of the (rotated) element rectangle. */
    private static double[] elementBounds(SpatialModel.Element element) {
        if (element.rotation() % 360.0 == 0.0) {
            return new double[]{element.x(), element.x() + element.w(), element.y(), element.y() + element.h()};
        }
        double[] bounds = {Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY};
        for (double[] corner : SpatialModel.rotatedCorners(element)) {
            bounds[0] = Math.min(bounds[0], corner[0]);
            bounds[1] = Math.max(bounds[1], corner[0]);
            bounds[2] = Math.min(bounds[2], corner[1]);
            bounds[3] = Math.max(bounds[3], corner[1]);
        }
        return bounds;
    }

    private static ReadinessFinding shelfFinding(Severity severity, String code, SpatialModel.Element element, String message) {
        return boundsFinding(severity, code, element, message,
                element.category().isEmpty() ? null : element.category());
    }

    private static ReadinessFinding boundsFinding(Severity severity, String code, SpatialModel.Element element,
                                                  String message, String layoutCode) {
        double[] b = elementBounds(element);
        FindingLocation location = new FindingLocation(round((b[0] + b[1]) / 2), round((b[2] + b[3]) / 2),
                new Bounds(round(b[0]), round(b[2]), round(b[1]), round(b[3])),
                element.id() == null ? List.of() : List.of(element.id()), null);
        return new ReadinessFinding(severity, code, message, element.id(), null, layoutCode, null, location);
    }

    private static String label(SpatialModel.Element element) {
        return element.category().isEmpty() ? (element.id() == null ? "ohne Id" : element.id()) : element.category();
    }

    private static String componentId(int component) {
        return "C" + (component + 1);
    }

    /** Rounds to 0.1 (half up), the precision of every location value. */
    static double round(double value) {
        return Math.floor(value * 10 + 0.5) / 10;
    }

    private static String fmt(double value) {
        return String.format(Locale.ROOT, "%.1f", value);
    }

    /** Numeric ids ascending first, then text ids; an element without id sorts last. */
    static final Comparator<String> ELEMENT_ID_ORDER = (a, b) -> {
        if (a == null || b == null) {
            return a == null ? (b == null ? 0 : 1) : -1;
        }
        boolean na = a.matches("[0-9]{1,18}");
        boolean nb = b.matches("[0-9]{1,18}");
        if (na && nb) {
            int c = Long.compare(Long.parseLong(a), Long.parseLong(b));
            return c != 0 ? c : a.compareTo(b);
        }
        if (na != nb) {
            return na ? -1 : 1;
        }
        return a.compareTo(b);
    };

    private static final Comparator<ReadinessFinding> FINDING_ORDER = Comparator
            .comparingInt((ReadinessFinding f) -> CODE_ORDER.indexOf(f.code()))
            .thenComparing(ReadinessFinding::elementId, ELEMENT_ID_ORDER)
            .thenComparing(f -> f.location() == null || f.location().componentId() == null ? "" : f.location().componentId(),
                    Comparator.comparingInt((String id) -> id.isEmpty() ? 0 : Integer.parseInt(id.substring(1))))
            .thenComparingDouble(f -> f.location() == null ? 0 : f.location().x())
            .thenComparingDouble(f -> f.location() == null ? 0 : f.location().y());
}
