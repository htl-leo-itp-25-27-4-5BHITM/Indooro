package at.htl.perf;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class SyntheticCatalogueTest {

    @Test
    void sameSeedSameCatalogue() {
        assertEquals(SyntheticCatalogue.generate(500, 7), SyntheticCatalogue.generate(500, 7));
        assertNotEquals(SyntheticCatalogue.generate(500, 7), SyntheticCatalogue.generate(500, 8));
    }

    @Test
    void idsAreUniqueAndStartAt100000() {
        List<SyntheticCatalogue.Product> products = SyntheticCatalogue.generate(2000, 20261205L);
        assertEquals(2000, products.size());
        Set<Integer> ids = new HashSet<>();
        products.forEach(p -> ids.add(p.id()));
        assertEquals(2000, ids.size());
        assertEquals(100_000, products.get(0).id());
    }

    @Test
    void layoutCodeHasTheShelfFormat() {
        for (SyntheticCatalogue.Product p : SyntheticCatalogue.generate(300, 1)) {
            assertTrue(p.layoutCode().matches("\\d{3}/\\d+/\\d+/\\d+"), p.layoutCode());
        }
    }

    @Test
    void noNameEqualsADemoCatalogueName() throws IOException {
        Set<String> demo = new HashSet<>();
        for (String line : Files.readAllLines(Path.of("../../demoproducts.ndjson"))) {
            JsonNode node = new ObjectMapper().readTree(line);
            if (node.has("name")) {
                demo.add(node.get("name").asText().toLowerCase());
            }
        }
        assertTrue(demo.size() > 100, "demo catalogue read: " + demo.size());
        for (SyntheticCatalogue.Product p : SyntheticCatalogue.generate(10_000, 20261205L)) {
            assertFalse(demo.contains(p.name().toLowerCase()), p.name());
        }
    }

    @Test
    void bulkBodyHasOneActionLinePerProduct() {
        String body = SyntheticCatalogue.bulkBody("idx", SyntheticCatalogue.generate(3, 1));
        assertEquals(6, body.lines().count());
        assertTrue(body.endsWith("\n"));
    }
}
