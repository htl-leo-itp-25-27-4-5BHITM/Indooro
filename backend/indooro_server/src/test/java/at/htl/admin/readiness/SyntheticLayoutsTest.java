package at.htl.admin.readiness;

import at.htl.perf.SyntheticLayouts;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** The synthetic supermarket generator: deterministic, axis-aligned, one walkable component. */
class SyntheticLayoutsTest {

    @Test
    void sameSeedGivesIdenticalJson() {
        assertEquals(SyntheticLayouts.supermarket(100, 100, 5).toString(), SyntheticLayouts.supermarket(100, 100, 5).toString());
        assertNotEquals(SyntheticLayouts.supermarket(100, 100, 5).toString(), SyntheticLayouts.supermarket(100, 100, 6).toString());
    }

    @Test
    void layoutDerivesToOneComponentWithAnEntrance() {
        for (int size : new int[]{40, 100, 300}) {
            SpatialModel model = SpatialModel.derive(SyntheticLayouts.supermarket(size, size, 20261205L));
            assertEquals(size, model.cols);
            assertEquals(size, model.rows);
            assertEquals(1, model.components.size(), "size " + size);
            assertEquals(1, model.entranceElements.size());
            assertTrue(model.entranceCells[0] >= 0, "entrance snaps to a walkable cell");
            assertEquals(0, model.componentOf[model.entranceCells[0]]);
        }
    }

    @Test
    void walkableCellCountIsStableForTheSeed() {
        SpatialModel model = SpatialModel.derive(SyntheticLayouts.supermarket(100, 100, 20261205L));
        assertEquals(model.components.get(0).size(), SyntheticLayoutsTest.walkable(model));
        assertEquals(PINNED_WALKABLE_100, walkable(model));
    }

    /** Walkable cells of the 100 x 100 layout with seed 20261205 (pinned from the first run, see budgets.json). */
    private static final int PINNED_WALKABLE_100 = 6024;

    static int walkable(SpatialModel model) {
        int n = 0;
        for (boolean cell : model.walkable) {
            if (cell) {
                n++;
            }
        }
        return n;
    }

    @Test
    void onlyAxisAlignedElementsWithIntegerGeometry() {
        JsonNode layout = SyntheticLayouts.supermarket(100, 100, 3);
        int shelves = 0;
        int walls = 0;
        for (JsonNode element : layout.get("elements")) {
            assertEquals(0, element.get("rotation").asInt());
            assertTrue(element.get("x").isInt() && element.get("y").isInt());
            assertTrue(element.get("width").isInt() && element.get("height").isInt());
            switch (element.get("type").asText()) {
                case "shelf" -> shelves++;
                case "wall" -> walls++;
                default -> { }
            }
        }
        assertTrue(shelves > 50 && walls > 4);
        assertFalse(layout.get("boundary").isEmpty());
    }
}
