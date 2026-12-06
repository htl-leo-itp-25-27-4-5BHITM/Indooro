package at.htl.admin.readiness;

import com.fasterxml.jackson.databind.JsonNode;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;

/**
 * Read-only view of the Java spatial model ({@link SpatialModel}) for code outside this package, namely the
 * shopping route order. It adds no rule of its own: blocked cells, components, entrance cells and the access
 * cell of a shelf are the ones of {@link SpatialModel}; the only addition is the checkout end cell
 * (ring cell in a given component nearest to the checkout centre, ties by smaller cell id).
 *
 * <p>Cell id {@code j * cols + i}; 1 unit = 1 m. Pure, no CDI, no I/O.
 */
public final class WalkableGrid {

    /** A shelf element (type {@code shelf}, valid geometry) in element order. */
    public record ShelfRef(String id, String category, Integer meter, int elementIndex) {
    }

    /** A checkout element in element order. */
    public record CheckoutRef(String id, int elementIndex) {
    }

    private final SpatialModel model;
    private final List<ShelfRef> shelves = new ArrayList<>();
    private final List<CheckoutRef> checkouts = new ArrayList<>();

    private WalkableGrid(SpatialModel model, JsonNode layout) {
        this.model = model;
        JsonNode raw = layout == null ? null : layout.get("elements");
        for (SpatialModel.Element element : model.elements) {
            if (!element.valid()) {
                continue;
            }
            if ("shelf".equals(element.type())) {
                JsonNode node = raw.get(element.index());
                JsonNode meterNode = node.get("meter");
                Integer meter = meterNode != null && meterNode.isIntegralNumber() ? Integer.valueOf(meterNode.intValue())
                        : ShelfMatching.parseMeter(element.category());
                shelves.add(new ShelfRef(element.id(), element.category(), meter, element.index()));
            } else if ("checkout".equals(element.type())) {
                checkouts.add(new CheckoutRef(element.id(), element.index()));
            }
        }
    }

    /** Number of grid cells of the layout document (0 without a usable grid). Cheap, derives nothing. */
    public static long cellCount(JsonNode layout) {
        JsonNode grid = layout == null ? null : layout.get("gridSize");
        if (grid == null) {
            return 0;
        }
        long cols = SpatialModel.gridDimension(grid.get("width"));
        long rows = SpatialModel.gridDimension(grid.get("height"));
        return cols < 1 || rows < 1 ? 0 : cols * rows;
    }

    /**
     * Elements only: the shelves and checkouts of the layout without deriving any cell (the grid is replaced by a
     * 1 x 1 grid). For layouts above the routing limit; every grid accessor of the result is meaningless.
     */
    public static WalkableGrid elementsOnly(JsonNode layout) {
        com.fasterxml.jackson.databind.node.ObjectNode copy = layout != null && layout.isObject()
                ? ((com.fasterxml.jackson.databind.node.ObjectNode) layout.deepCopy())
                : com.fasterxml.jackson.databind.node.JsonNodeFactory.instance.objectNode();
        com.fasterxml.jackson.databind.node.ObjectNode grid = copy.putObject("gridSize");
        grid.put("width", 1);
        grid.put("height", 1);
        copy.remove("boundary");
        return new WalkableGrid(SpatialModel.derive(copy), copy);
    }

    /** Derives the model. The caller checks {@link #cellCount(JsonNode)} against its own limit first. */
    public static WalkableGrid derive(JsonNode layout) {
        return new WalkableGrid(SpatialModel.derive(layout), layout);
    }

    public int cols() {
        return model.cols;
    }

    public int rows() {
        return model.rows;
    }

    /** Walkable mask, shared with the model: do not modify. */
    public boolean[] walkable() {
        return model.walkable;
    }

    /** Component number of a cell, -1 for cells that are not walkable. */
    public int componentOf(int cell) {
        return cell < 0 || cell >= model.cellCount() ? -1 : model.componentOf[cell];
    }

    /** Entrance cell per entrance element in element order, -1 where an entrance has none. */
    public int[] entranceCells() {
        return model.entranceCells.clone();
    }

    public List<ShelfRef> shelves() {
        return shelves;
    }

    public List<CheckoutRef> checkouts() {
        return checkouts;
    }

    /**
     * Access cell of a shelf as the spatial model defines it, preferring the given component ({@code -1}: no
     * preference). Returns -1 when the shelf has no walkable neighbour cell. The cell may lie in another component
     * than the preferred one; then the shelf is not connected to it.
     */
    public int accessCell(ShelfRef shelf, int preferredComponent) {
        Set<Integer> preferred = preferredComponent < 0 ? Set.of() : Set.of(preferredComponent);
        return model.access(model.elements.get(shelf.elementIndex()), preferred).accessCell();
    }

    /** End cell of a checkout inside a component: nearest ring cell to the checkout centre, or -1. */
    public int endCell(CheckoutRef checkout, int component) {
        SpatialModel.Element element = model.elements.get(checkout.elementIndex());
        int best = -1;
        double bestDistance = Double.POSITIVE_INFINITY;
        for (int cell : model.access(element, Set.of()).ring()) { // ascending ids: the first minimum wins ties
            if (model.componentOf[cell] != component) {
                continue;
            }
            double d = Math.hypot(cell % model.cols + 0.5 - element.centreX(), cell / model.cols + 0.5 - element.centreY());
            if (d < bestDistance) {
                bestDistance = d;
                best = cell;
            }
        }
        return best;
    }
}
