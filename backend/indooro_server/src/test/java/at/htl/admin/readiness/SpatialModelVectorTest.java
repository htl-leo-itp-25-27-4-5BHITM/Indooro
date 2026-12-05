package at.htl.admin.readiness;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashSet;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * The Java derivation of the spatial store model must reproduce the conformance vectors of
 * {@code spatial/vectors/*.json} (grid, blocked cells, components, entrance cells, target access cells). Aisle
 * segments are not derived in Java and not compared.
 */
class SpatialModelVectorTest {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final String[] FILES = {"grid-and-blocking", "footprints", "components-and-access", "aisles", "real-layouts"};

    static Path vectorDir() {
        return Path.of(System.getProperty("spatial.vectors.dir", "../../spatial/vectors"));
    }

    @Test
    void javaDerivationMatchesEveryVectorCase() throws IOException {
        int cases = 0;
        for (String file : FILES) {
            JsonNode root = JSON.readTree(Files.readString(vectorDir().resolve(file + ".json")));
            assertEquals("indooro-spatial-vectors/1", root.get("schema").asText());
            assertEquals(SpatialModel.ENTRANCE_SNAP_MAX_METERS, root.get("params").get("entranceSnapMaxMeters").asDouble());
            for (JsonNode vector : root.get("cases")) {
                check(file + "/" + vector.get("id").asText(), vector.get("layout"), vector.get("expected"));
                cases++;
            }
        }
        assertTrue(cases >= 40, "expected the 46 vector cases, found " + cases);
    }

    private static void check(String name, JsonNode layout, JsonNode expected) {
        SpatialModel model = SpatialModel.derive(layout);
        assertEquals(expected.get("grid").get("cols").asInt(), model.cols, name + " cols");
        assertEquals(expected.get("grid").get("rows").asInt(), model.rows, name + " rows");

        for (int j = 0; j < model.rows; j++) {
            StringBuilder row = new StringBuilder();
            for (int i = 0; i < model.cols; i++) {
                row.append(model.walkable[j * model.cols + i] ? '.' : '#');
            }
            assertEquals(expected.get("blockedRows").get(j).asText(), row.toString(), name + " blockedRows[" + j + "]");
        }

        JsonNode components = expected.get("components");
        assertEquals(components.size(), model.components.size(), name + " component count");
        for (int k = 0; k < components.size(); k++) {
            SpatialModel.Component component = model.components.get(k);
            assertEquals("k" + k, components.get(k).get("id").asText(), name);
            assertEquals(components.get(k).get("size").asInt(), component.size(), name + " size of k" + k);
            assertEquals(components.get(k).get("firstCell").get(0).asInt(), component.firstCell() % model.cols, name);
            assertEquals(components.get(k).get("firstCell").get(1).asInt(), component.firstCell() / model.cols, name);
        }

        JsonNode entrances = expected.get("entrances");
        assertEquals(entrances.size(), model.entranceElements.size(), name + " entrance count");
        Set<Integer> entranceComponents = new HashSet<>();
        for (int k = 0; k < entrances.size(); k++) {
            JsonNode want = entrances.get(k);
            assertEquals(want.get("index").asInt(), model.entranceElements.get(k).index(), name);
            int cell = model.entranceCells[k];
            if (want.get("cell").isNull()) {
                assertEquals(-1, cell, name + " entrance cell");
                assertTrue(want.get("componentId").isNull(), name);
            } else {
                assertEquals(want.get("cell").get(0).asInt(), cell % model.cols, name + " entrance x");
                assertEquals(want.get("cell").get(1).asInt(), cell / model.cols, name + " entrance y");
                assertEquals(want.get("componentId").asText(), "k" + model.componentOf[cell], name);
                entranceComponents.add(model.componentOf[cell]);
            }
        }

        JsonNode targets = expected.get("targets");
        int t = 0;
        for (SpatialModel.Element element : model.elements) {
            if (!element.blocks() || !SpatialModel.isTarget(element)) {
                continue;
            }
            JsonNode want = targets.get(t++);
            String label = name + " target[" + element.index() + "]";
            assertEquals(want.get("index").asInt(), element.index(), label);
            SpatialModel.Access access = model.access(element, entranceComponents);
            assertEquals(want.get("reachable").asBoolean(), access.reachable(), label + " reachable");
            assertEquals(want.get("candidateCount").asInt(), access.candidateCount(), label + " candidateCount");
            if (want.get("accessCell").isNull()) {
                assertEquals(-1, access.accessCell(), label + " accessCell");
            } else {
                assertEquals(want.get("accessCell").get(0).asInt(), access.accessCell() % model.cols, label + " access x");
                assertEquals(want.get("accessCell").get(1).asInt(), access.accessCell() / model.cols, label + " access y");
                assertEquals(want.get("accessComponentId").asText(), "k" + model.componentOf[access.accessCell()], label);
            }
        }
        assertEquals(targets.size(), t, name + " target count");
    }
}
