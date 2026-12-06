package at.htl.perf;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;

import java.util.Random;

/**
 * Seeded synthetic supermarket layouts for the routing benchmarks. Generated in memory, never written to the
 * repository, no store data. Axis-aligned elements only (rotation 0, integer geometry), so footprints use exact
 * integer arithmetic and the counts do not depend on the platform's trigonometry.
 */
public final class SyntheticLayouts {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final int SHELF_WIDTH = 8;
    private static final int SHELF_HEIGHT = 2;
    private static final int AISLE = 2;
    /** Every tenth shelf row slot is left out: a wide cross aisle. */
    private static final int CROSS_AISLE_EVERY = 10;
    private static final int WALL_PERCENT = 5;

    private SyntheticLayouts() {
    }

    /**
     * Rectangular store of {@code cols x rows} cells: boundary polygon, perimeter walls with an entrance gap in
     * the bottom wall, rows of 8 x 2 shelf blocks with 2 m aisles between the rows and 1 m between the blocks,
     * and about 5 percent of the blocks replaced by 8 x 1 wall blocks (drawn from {@code seed}).
     */
    public static ObjectNode supermarket(int cols, int rows, long seed) {
        Random random = new Random(seed);
        ObjectNode layout = JSON.createObjectNode();
        ObjectNode grid = layout.putObject("gridSize");
        grid.put("width", cols);
        grid.put("height", rows);
        ArrayNode boundary = layout.putArray("boundary");
        for (int[] vertex : new int[][]{{0, 0}, {cols, 0}, {cols, rows}, {0, rows}}) {
            boundary.addArray().add(vertex[0]).add(vertex[1]);
        }
        ArrayNode elements = layout.putArray("elements");
        int gap = Math.max(2, Math.min(4, cols / 10));
        int gapX = cols / 2 - gap / 2;
        add(elements, "wall-top", "wall", 0, 0, cols, 1);
        add(elements, "wall-left", "wall", 0, 1, 1, rows - 1);
        add(elements, "wall-right", "wall", cols - 1, 1, 1, rows - 1);
        add(elements, "wall-bottom-left", "wall", 1, rows - 1, gapX - 1, 1);
        add(elements, "wall-bottom-right", "wall", gapX + gap, rows - 1, cols - gapX - gap - 1, 1);
        add(elements, "entrance", "entrance", gapX, rows - 1, gap, 1);

        int slot = 0;
        int id = 100;
        for (int y = 3; y + SHELF_HEIGHT + 2 < rows; y += SHELF_HEIGHT + AISLE, slot++) {
            if (slot % CROSS_AISLE_EVERY == CROSS_AISLE_EVERY - 1) {
                y += AISLE; // wider aisle
            }
            for (int x = 2; x + SHELF_WIDTH + 2 <= cols; x += SHELF_WIDTH + 1) {
                boolean wall = random.nextInt(100) < WALL_PERCENT;
                // a wall block is one cell thinner than a shelf, so that the seed changes the footprint
                add(elements, String.valueOf(id++), wall ? "wall" : "shelf", x, y, SHELF_WIDTH,
                        wall ? SHELF_HEIGHT - 1 : SHELF_HEIGHT);
            }
        }
        return layout;
    }

    private static void add(ArrayNode elements, String id, String type, int x, int y, int width, int height) {
        if (width < 1 || height < 1) {
            return;
        }
        ObjectNode element = elements.addObject();
        element.put("id", id);
        element.put("type", type);
        element.put("x", x);
        element.put("y", y);
        element.put("width", width);
        element.put("height", height);
        element.put("rotation", 0);
    }
}
