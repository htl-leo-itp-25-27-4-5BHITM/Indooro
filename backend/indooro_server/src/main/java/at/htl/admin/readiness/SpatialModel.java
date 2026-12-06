package at.htl.admin.readiness;

import com.fasterxml.jackson.databind.JsonNode;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Set;
import java.util.function.IntConsumer;

/**
 * Java adoption of the capability {@code spatial-store-model} (reference: {@code spatial/reference/spatial_model.py},
 * rule text in {@code spatial/README.md}, conformance vectors in {@code spatial/vectors/*.json}). It derives the
 * blocked mask, the connected components, the entrance cells and the access cells of shelves from a layout
 * document on a 1 m cell grid. Aisle segments are not part of this class (the reachability check measures
 * corridor width on its own sub-raster).
 *
 * <p>Pure, no CDI, no I/O. Frame: 1 unit = 1 m, origin top left, y down, rotation in degrees clockwise on
 * screen about the element centre. Cell {@code (i, j)} covers {@code [i, i+1) x [j, j+1)} and has the id
 * {@code j * cols + i}.
 */
final class SpatialModel {

    /** Entrance snapping distance of the vector files (provisional, Team decision open). */
    static final double ENTRANCE_SNAP_MAX_METERS = 2.0;

    private static final Set<String> NON_BLOCKING_TYPES = Set.of("beacon", "entrance", "anchor", "poi");
    private static final double OVERLAP_EPSILON = 1e-6;
    private static final double SNAP_TOLERANCE = 1e-9;
    private static final int[][] STEPS = {{1, 0}, {0, 1}, {-1, 0}, {0, -1}};
    /** Offset from a ring cell back to the footprint, by side (0 top, 1 right, 2 bottom, 3 left). */
    private static final int[][] SIDE_STEP = {{0, 1}, {-1, 0}, {0, -1}, {1, 0}};

    /** One layout element after validation. {@code index} is the position in the {@code elements} array. */
    record Element(int index, String id, String type, double x, double y, double w, double h, double rotation,
                   Double accessAngle, String category, boolean valid) {

        boolean blocks() {
            return valid && !NON_BLOCKING_TYPES.contains(type);
        }

        double centreX() {
            return x + w / 2;
        }

        double centreY() {
            return y + h / 2;
        }
    }

    record Component(int number, int size, int firstCell) {
    }

    /** Access of one element: ring cells (walkable 4-neighbours of the footprint), the routing cell or -1. */
    record Access(boolean reachable, int accessCell, int candidateCount, int[] ring, int[] footprint) {
    }

    final int cols;
    final int rows;
    final List<Element> elements;
    /** True for cells covered by a blocking element. */
    final boolean[] blockedByElement;
    /** True for cells that are neither blocked nor outside the outline polygon. */
    final boolean[] walkable;
    /** Component number per cell, -1 for cells that are not walkable. */
    final int[] componentOf;
    final List<Component> components;
    /** Entrance cell per entrance element (same order as {@link #entranceElements}), -1 when none. */
    final List<Element> entranceElements = new ArrayList<>();
    final int[] entranceCells;
    /** Outline polygon of the layout or null. */
    final double[][] polygon;

    private SpatialModel(int cols, int rows, List<Element> elements, boolean[] blockedByElement, boolean[] walkable,
                         int[] componentOf, List<Component> components, int[] entranceCells,
                         double[][] polygon) {
        this.cols = cols;
        this.rows = rows;
        this.elements = elements;
        this.blockedByElement = blockedByElement;
        this.walkable = walkable;
        this.componentOf = componentOf;
        this.components = components;
        this.entranceCells = entranceCells;
        this.polygon = polygon;
        for (Element element : elements) {
            if ("entrance".equals(element.type())) {
                entranceElements.add(element);
            }
        }
    }

    /** Grid edge in cells: floor of the value, 0 below 1 or when not a finite number. */
    static int gridDimension(JsonNode value) {
        if (value == null || !value.isNumber() || !Double.isFinite(value.doubleValue())) {
            return 0;
        }
        double number = value.doubleValue();
        if (number < 1) {
            return 0;
        }
        return (int) Math.min(Math.floor(number), Integer.MAX_VALUE);
    }

    /**
     * Derives the model. The caller must have checked that {@code cols * rows} is within its cell limit; a layout
     * without a usable grid yields a model without cells.
     */
    static SpatialModel derive(JsonNode layout) {
        return derive(layout, null);
    }

    /**
     * Same as {@link #derive(JsonNode)}; when {@code counter} is not null, the work of the loops is added to it
     * (locals are summed once after the loops, the derived model is identical).
     */
    static SpatialModel derive(JsonNode layout, WorkCounter counter) {
        JsonNode grid = layout == null ? null : layout.get("gridSize");
        int cols = grid == null ? 0 : gridDimension(grid.get("width"));
        int rows = grid == null ? 0 : gridDimension(grid.get("height"));
        if (cols < 1 || rows < 1) {
            cols = 0;
            rows = 0;
        }
        List<Element> elements = new ArrayList<>();
        JsonNode raw = layout == null ? null : layout.get("elements");
        if (raw != null && raw.isArray()) {
            int index = 0;
            for (JsonNode node : raw) {
                elements.add(parse(index++, node));
            }
        }
        int cells = cols * rows;
        boolean[] blocked = new boolean[cells];
        long[] marked = {0};
        IntConsumer mark = counter == null ? cell -> blocked[cell] = true : cell -> {
            blocked[cell] = true;
            marked[0]++;
        };
        for (Element element : elements) {
            if (element.blocks()) {
                forEachFootprintCell(element, cols, rows, mark);
            }
        }
        double[][] polygon = boundary(layout);
        boolean[] walkable = new boolean[cells];
        long polygonTests = 0;
        for (int j = 0; j < rows; j++) {
            for (int i = 0; i < cols; i++) {
                int cell = j * cols + i;
                if (blocked[cell]) {
                    continue;
                }
                if (polygon == null) {
                    walkable[cell] = true;
                } else {
                    polygonTests++;
                    walkable[cell] = inPolygon(i + 0.5, j + 0.5, polygon);
                }
            }
        }

        int[] componentOf = new int[cells];
        Arrays.fill(componentOf, -1);
        List<Component> components = new ArrayList<>();
        int[] queue = new int[cells];
        long pops = 0;
        long neighbourChecks = 0;
        for (int start = 0; start < cells; start++) {
            if (!walkable[start] || componentOf[start] >= 0) {
                continue;
            }
            int number = components.size();
            componentOf[start] = number;
            int head = 0;
            int tail = 0;
            queue[tail++] = start;
            while (head < tail) {
                int cell = queue[head++];
                pops++;
                int cx = cell % cols;
                int cy = cell / cols;
                for (int[] step : STEPS) {
                    neighbourChecks++;
                    int nx = cx + step[0];
                    int ny = cy + step[1];
                    if (nx < 0 || ny < 0 || nx >= cols || ny >= rows) {
                        continue;
                    }
                    int next = ny * cols + nx;
                    if (walkable[next] && componentOf[next] < 0) {
                        componentOf[next] = number;
                        queue[tail++] = next;
                    }
                }
            }
            components.add(new Component(number, tail, start));
        }

        if (counter != null) {
            counter.footprintCells += marked[0];
            counter.polygonTests += polygonTests;
            counter.floodPops += pops;
            counter.neighbourChecks += neighbourChecks;
        }

        List<Integer> entranceCells = new ArrayList<>();
        for (Element element : elements) {
            if ("entrance".equals(element.type())) {
                entranceCells.add(element.valid() ? nearestWalkable(element, walkable, cols, rows) : -1);
            }
        }
        return new SpatialModel(cols, rows, elements, blocked, walkable, componentOf, components,
                entranceCells.stream().mapToInt(Integer::intValue).toArray(), polygon);
    }

    int cellCount() {
        return cols * rows;
    }

    /** Footprint cells of an element (clipped to the grid), ascending, without duplicates. */
    int[] footprint(Element element) {
        List<Integer> cells = new ArrayList<>();
        forEachFootprintCell(element, cols, rows, cells::add);
        return cells.stream().mapToInt(Integer::intValue).distinct().sorted().toArray();
    }

    /**
     * Access of an element as the vectors define it: ring of walkable 4-neighbours, preferring cells of the given
     * components (the entrance components); among them the side given by {@code accessAngle}, else the long
     * sides, else all; nearest to the element centre, ties by cell id.
     */
    Access access(Element element, Set<Integer> preferredComponents) {
        return access(element, preferredComponents, null);
    }

    /** As {@link #access(Element, Set)}; a non-null counter receives {@code ringCells}. */
    Access access(Element element, Set<Integer> preferredComponents, WorkCounter counter) {
        int[] footprint = footprint(element);
        return access(element, footprint, preferredComponents, counter);
    }

    Access access(Element element, int[] footprint, Set<Integer> preferredComponents) {
        return access(element, footprint, preferredComponents, null);
    }

    Access access(Element element, int[] footprint, Set<Integer> preferredComponents, WorkCounter counter) {
        long examined = 0;
        java.util.TreeSet<Integer> ringSet = new java.util.TreeSet<>();
        java.util.HashSet<Integer> footprintSet = new java.util.HashSet<>();
        for (int cell : footprint) {
            footprintSet.add(cell);
        }
        for (int cell : footprint) {
            int cx = cell % cols;
            int cy = cell / cols;
            for (int[] step : STEPS) {
                int nx = cx + step[0];
                int ny = cy + step[1];
                if (nx < 0 || ny < 0 || nx >= cols || ny >= rows) {
                    continue;
                }
                examined++;
                int next = ny * cols + nx;
                if (walkable[next] && !footprintSet.contains(next)) {
                    ringSet.add(next);
                }
            }
        }
        if (counter != null) {
            counter.ringCells += examined;
        }
        int[] ring = ringSet.stream().mapToInt(Integer::intValue).toArray();
        boolean reachable = false;
        java.util.TreeSet<Integer> inPreferred = new java.util.TreeSet<>();
        for (int cell : ring) {
            if (preferredComponents.contains(componentOf[cell])) {
                reachable = true;
                inPreferred.add(cell);
            }
        }
        java.util.TreeSet<Integer> pool = inPreferred.isEmpty() ? ringSet : inPreferred;
        java.util.TreeSet<Integer> preferred = new java.util.TreeSet<>();
        if (!pool.isEmpty()) {
            if (element.accessAngle() != null) {
                preferred.addAll(sideCells(designatedSide(element), footprintSet, pool));
            }
            if (preferred.isEmpty()) {
                int minX = Integer.MAX_VALUE;
                int maxX = Integer.MIN_VALUE;
                int minY = Integer.MAX_VALUE;
                int maxY = Integer.MIN_VALUE;
                for (int cell : footprint) {
                    minX = Math.min(minX, cell % cols);
                    maxX = Math.max(maxX, cell % cols);
                    minY = Math.min(minY, cell / cols);
                    maxY = Math.max(maxY, cell / cols);
                }
                int fw = maxX - minX + 1;
                int fh = maxY - minY + 1;
                int[] sides = fw == fh ? new int[]{0, 1, 2, 3} : fw > fh ? new int[]{0, 2} : new int[]{1, 3};
                for (int side : sides) {
                    preferred.addAll(sideCells(side, footprintSet, pool));
                }
            }
            if (preferred.isEmpty()) {
                preferred.addAll(pool);
            }
        }
        int accessCell = -1;
        if (!preferred.isEmpty()) {
            double ex = element.centreX();
            double ey = element.centreY();
            double best = Double.POSITIVE_INFINITY;
            for (int cell : preferred) { // ascending ids: the first minimum wins ties
                double d = Math.hypot(cell % cols + 0.5 - ex, cell / cols + 0.5 - ey);
                if (d < best) {
                    best = d;
                    accessCell = cell;
                }
            }
        }
        return new Access(reachable, accessCell, preferred.size(), ring, footprint);
    }

    /** Side (0 top, 1 right, 2 bottom, 3 left) designated by {@code accessAngle}, or -1 without an angle. */
    static int designatedSide(Element element) {
        if (element.accessAngle() == null) {
            return -1;
        }
        double angle = ((element.accessAngle() % 360.0) + 360.0) % 360.0;
        return Math.floorMod((int) Math.floor(angle / 90.0 + 0.5), 4);
    }

    /** Ring cells on one side of the footprint (0 top, 1 right, 2 bottom, 3 left) out of the given pool. */
    java.util.TreeSet<Integer> sideCells(int side, Set<Integer> footprintSet, Set<Integer> pool) {
        int dx = SIDE_STEP[side][0];
        int dy = SIDE_STEP[side][1];
        java.util.TreeSet<Integer> result = new java.util.TreeSet<>();
        for (int cell : pool) {
            int nx = cell % cols + dx;
            int ny = cell / cols + dy;
            if (nx >= 0 && ny >= 0 && nx < cols && ny < rows && footprintSet.contains(ny * cols + nx)) {
                result.add(cell);
            }
        }
        return result;
    }

    /** True for the elements the vectors call targets: type shelf, or not a wall with a category base. */
    static boolean isTarget(Element element) {
        if ("shelf".equals(element.type())) {
            return true;
        }
        if ("wall".equals(element.type())) {
            return false;
        }
        String category = element.category();
        int slash = category.indexOf('/');
        String base = slash < 0 ? category : category.substring(0, slash);
        return !base.strip().isEmpty();
    }

    // ------------------------------------------------------------------ parsing

    private static Element parse(int index, JsonNode node) {
        JsonNode object = node != null && node.isObject() ? node : null;
        String id = null;
        JsonNode idNode = object == null ? null : object.get("id");
        if (idNode != null && idNode.isValueNode() && !idNode.isNull()) {
            String text = idNode.asText().trim();
            id = text.isEmpty() ? null : text;
        }
        JsonNode typeNode = object == null ? null : object.get("type");
        String type = typeNode != null && typeNode.isTextual() ? typeNode.asText() : "";
        Double x = number(object, "x");
        Double y = number(object, "y");
        boolean valid = x != null && y != null;
        double[] size = {1.0, 1.0};
        String[] keys = {"width", "height"};
        for (int k = 0; k < 2; k++) {
            JsonNode raw = object == null ? null : object.get(keys[k]);
            if (raw == null || raw.isNull()) {
                continue; // missing size counts as 1
            }
            Double value = number(object, keys[k]);
            if (value == null || value <= 0) {
                valid = false;
            } else {
                size[k] = value;
            }
        }
        Double rotation = number(object, "rotation");
        Double accessAngle = number(object, "accessAngle");
        JsonNode categoryNode = object == null ? null : object.get("category");
        String category = categoryNode != null && categoryNode.isTextual() ? categoryNode.asText() : "";
        return new Element(index, id, type, x == null ? Double.NaN : x, y == null ? Double.NaN : y, size[0], size[1],
                rotation == null ? 0.0 : rotation, accessAngle, category, valid);
    }

    private static Double number(JsonNode object, String field) {
        JsonNode value = object == null ? null : object.get(field);
        if (value == null || !value.isNumber() || !Double.isFinite(value.doubleValue())) {
            return null;
        }
        return value.doubleValue();
    }

    // ---------------------------------------------------------------- footprint

    /** Calls the consumer for every cell of the 1 m grid covered by the element footprint. */
    static void forEachFootprintCell(Element e, int cols, int rows, IntConsumer consumer) {
        forEachFootprintCell(e, cols, rows, 1, consumer);
    }

    /**
     * Footprint on a finer raster of {@code scale} cells per metre ({@code cols} and {@code rows} count raster
     * cells): the same rule with the cell size 1 / scale. Scale 1 is the rule of the vectors.
     */
    static void forEachFootprintCell(Element e, int cols, int rows, int scale, IntConsumer consumer) {
        if (cols < 1 || rows < 1) {
            return;
        }
        double size = 1.0 / scale;
        if (e.rotation() % 360.0 == 0.0) {
            long x0 = (long) Math.floor(clamp(e.x()) * scale);
            long y0 = (long) Math.floor(clamp(e.y()) * scale);
            long x1 = x0 + Math.max(1L, (long) Math.ceil(clamp(e.w()) * scale));
            long y1 = y0 + Math.max(1L, (long) Math.ceil(clamp(e.h()) * scale));
            for (long j = Math.max(0, y0); j < Math.min(rows, y1); j++) {
                for (long i = Math.max(0, x0); i < Math.min(cols, x1); i++) {
                    consumer.accept((int) (j * cols + i));
                }
            }
            return;
        }
        double[][] corners = rotatedCorners(e);
        double[][] axes = axes(corners);
        if (axes == null) {
            return;
        }
        double minX = Double.POSITIVE_INFINITY;
        double maxX = Double.NEGATIVE_INFINITY;
        double minY = Double.POSITIVE_INFINITY;
        double maxY = Double.NEGATIVE_INFINITY;
        for (double[] corner : corners) {
            minX = Math.min(minX, corner[0]);
            maxX = Math.max(maxX, corner[0]);
            minY = Math.min(minY, corner[1]);
            maxY = Math.max(maxY, corner[1]);
        }
        long x0 = Math.max(0L, (long) Math.floor(minX * scale));
        long x1 = Math.min(cols, (long) Math.ceil(maxX * scale));
        long y0 = Math.max(0L, (long) Math.floor(minY * scale));
        long y1 = Math.min(rows, (long) Math.ceil(maxY * scale));
        for (long j = y0; j < y1; j++) {
            for (long i = x0; i < x1; i++) {
                if (overlaps(i, j, size, corners, axes)) {
                    consumer.accept((int) (j * cols + i));
                }
            }
        }
    }

    private static double clamp(double value) {
        return Math.max(-1e9, Math.min(1e9, value));
    }

    /** Corners of the rotated rectangle in order top left, top right, bottom right, bottom left (before rotation). */
    static double[][] rotatedCorners(Element e) {
        double cx = e.centreX();
        double cy = e.centreY();
        double hw = e.w() / 2;
        double hh = e.h() / 2;
        double radians = Math.toRadians(e.rotation());
        double cos = Math.cos(radians);
        double sin = Math.sin(radians);
        double[][] local = {{-hw, -hh}, {hw, -hh}, {hw, hh}, {-hw, hh}};
        double[][] corners = new double[4][2];
        for (int k = 0; k < 4; k++) {
            corners[k][0] = cx + local[k][0] * cos - local[k][1] * sin;
            corners[k][1] = cy + local[k][0] * sin + local[k][1] * cos;
        }
        return corners;
    }

    /** The four separating axes (grid axes plus the two edge directions), or null for a degenerate rectangle. */
    static double[][] axes(double[][] corners) {
        double ax = corners[1][0] - corners[0][0];
        double ay = corners[1][1] - corners[0][1];
        double bx = corners[3][0] - corners[0][0];
        double by = corners[3][1] - corners[0][1];
        double la = Math.hypot(ax, ay);
        double lb = Math.hypot(bx, by);
        if (!(la > 0 && lb > 0)) {
            return null;
        }
        return new double[][]{{1.0, 0.0}, {0.0, 1.0}, {ax / la, ay / la}, {bx / lb, by / lb}};
    }

    /** True when the rotated rectangle overlaps the cell interior by more than 1e-6 m on all four axes. */
    static boolean overlaps(long i, long j, double size, double[][] corners, double[][] axes) {
        double x0 = i * size;
        double y0 = j * size;
        double x1 = (i + 1) * size;
        double y1 = (j + 1) * size;
        double[][] cell = {{x0, y0}, {x1, y0}, {x1, y1}, {x0, y1}};
        for (double[] axis : axes) {
            double cLo = Double.POSITIVE_INFINITY;
            double cHi = Double.NEGATIVE_INFINITY;
            double rLo = Double.POSITIVE_INFINITY;
            double rHi = Double.NEGATIVE_INFINITY;
            for (double[] p : cell) {
                double v = p[0] * axis[0] + p[1] * axis[1];
                cLo = Math.min(cLo, v);
                cHi = Math.max(cHi, v);
            }
            for (double[] p : corners) {
                double v = p[0] * axis[0] + p[1] * axis[1];
                rLo = Math.min(rLo, v);
                rHi = Math.max(rHi, v);
            }
            if (Math.min(cHi, rHi) - Math.max(cLo, rLo) <= OVERLAP_EPSILON) {
                return false;
            }
        }
        return true;
    }

    // ------------------------------------------------------------------ outline

    /** Outline polygon of the layout or null when absent or malformed (then the whole grid counts as inside). */
    static double[][] boundary(JsonNode layout) {
        JsonNode raw = layout == null ? null : layout.get("boundary");
        if (raw == null || !raw.isArray() || raw.size() < 3) {
            return null;
        }
        double[][] points = new double[raw.size()][2];
        int k = 0;
        for (JsonNode vertex : raw) {
            if (!vertex.isArray() || vertex.size() != 2 || !vertex.get(0).isNumber() || !vertex.get(1).isNumber()
                    || !Double.isFinite(vertex.get(0).doubleValue()) || !Double.isFinite(vertex.get(1).doubleValue())) {
                return null;
            }
            points[k][0] = vertex.get(0).doubleValue();
            points[k][1] = vertex.get(1).doubleValue();
            k++;
        }
        return points;
    }

    /** Point inside or on the polygon (ray casting; the boundary counts as inside). */
    static boolean inPolygon(double px, double py, double[][] poly) {
        boolean inside = false;
        int n = poly.length;
        for (int k = 0; k < n; k++) {
            double ax = poly[k][0];
            double ay = poly[k][1];
            double bx = poly[(k + 1) % n][0];
            double by = poly[(k + 1) % n][1];
            double cross = (bx - ax) * (py - ay) - (by - ay) * (px - ax);
            if (Math.abs(cross) <= 1e-9 && Math.min(ax, bx) - 1e-9 <= px && px <= Math.max(ax, bx) + 1e-9
                    && Math.min(ay, by) - 1e-9 <= py && py <= Math.max(ay, by) + 1e-9) {
                return true;
            }
            if ((ay > py) != (by > py) && px < (bx - ax) * (py - ay) / (by - ay) + ax) {
                inside = !inside;
            }
        }
        return inside;
    }

    // ---------------------------------------------------------------- entrances

    private static int nearestWalkable(Element e, boolean[] walkable, int cols, int rows) {
        double px = e.centreX();
        double py = e.centreY();
        int i0 = (int) Math.max(0, Math.floor(px - ENTRANCE_SNAP_MAX_METERS - 1));
        int i1 = (int) Math.min(cols - 1, Math.ceil(px + ENTRANCE_SNAP_MAX_METERS + 1));
        int j0 = (int) Math.max(0, Math.floor(py - ENTRANCE_SNAP_MAX_METERS - 1));
        int j1 = (int) Math.min(rows - 1, Math.ceil(py + ENTRANCE_SNAP_MAX_METERS + 1));
        double best = Double.POSITIVE_INFINITY;
        int bestCell = -1;
        for (int j = j0; j <= j1; j++) {
            for (int i = i0; i <= i1; i++) {
                int cell = j * cols + i;
                if (!walkable[cell]) {
                    continue;
                }
                double d = Math.hypot(i + 0.5 - px, j + 0.5 - py);
                if (d < best) { // ascending ids per row-major scan: strict < keeps the smaller id on ties
                    best = d;
                    bestCell = cell;
                }
            }
        }
        return bestCell >= 0 && best <= ENTRANCE_SNAP_MAX_METERS + SNAP_TOLERANCE ? bestCell : -1;
    }
}
