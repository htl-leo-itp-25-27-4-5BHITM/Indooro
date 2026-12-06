package at.htl.config;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * The classpath seed under {@code src/main/resources/demo} and the pilot kit {@code docs/pilot-readiness/kit/demo}
 * are one logical dataset. Documented label substitutions applied to the kit before comparing:
 * <ul>
 *   <li>layout {@code shopName} "Demo-Markt Sprint-Review" becomes "SYNTHETISCH Demo-Markt (keine echte Filiale)"</li>
 *   <li>layout beacon codes {@code DEMO-B1..B4} become {@code SYNTH-B1..B4} (same UUID, major, minor in dataset.json)</li>
 *   <li>real brand names in product names are dropped (SPAR, Vöslauer, Barilla), the seed carries generic names</li>
 *   <li>store code, names, address and coordinates of dataset.json are replaced by the synthetic ones (checked for
 *       beacons and products only; the store block differs on purpose)</li>
 * </ul>
 */
class DemoSeedKitDriftTest {

    private static final ObjectMapper MAPPER = new ObjectMapper();
    private static final Path KIT = Path.of("../../docs/pilot-readiness/kit/demo");
    private static final Path SEED = Path.of("src/main/resources/demo");

    @Test
    void layoutEqualsKitAfterLabelSubstitution() throws IOException {
        String kit = Files.readString(KIT.resolve("demo-layout.json"), StandardCharsets.UTF_8)
                .replace("\"Demo-Markt Sprint-Review\"", "\"SYNTHETISCH Demo-Markt (keine echte Filiale)\"")
                .replaceAll("\"DEMO-B([1-4])\"", "\"SYNTH-B$1\"");
        JsonNode expected = MAPPER.readTree(kit);
        JsonNode actual = MAPPER.readTree(Files.readString(SEED.resolve("layout.json"), StandardCharsets.UTF_8));
        assertEquals(expected, actual, "demo/layout.json differs from kit demo-layout.json");
    }

    @Test
    void productsEqualKit() throws IOException {
        String kit = Files.readString(KIT.resolve("demo-markt.csv"), StandardCharsets.UTF_8).replace("\r\n", "\n").strip()
                .replace("SPAR Frische Vollmilch", "Frische Vollmilch")
                .replace("Vöslauer Mineralwasser", "Mineralwasser")
                .replace("Barilla Spaghetti", "Spaghetti");
        String seed = Files.readString(SEED.resolve("products.csv"), StandardCharsets.UTF_8).replace("\r\n", "\n").strip();
        assertEquals(kit, seed, "demo/products.csv differs from kit demo-markt.csv");
    }

    @Test
    void beaconsEqualKitAfterCodeSubstitution() throws IOException {
        JsonNode kit = MAPPER.readTree(Files.readString(KIT.resolve("dataset.json"), StandardCharsets.UTF_8)).get("beacons");
        JsonNode seed = MAPPER.readTree(Files.readString(SEED.resolve("store-seed.json"), StandardCharsets.UTF_8)).get("beacons");
        assertEquals(kit.size(), seed.size());
        for (int i = 0; i < kit.size(); i++) {
            assertEquals(kit.get(i).get("code").asText().replace("DEMO-", "SYNTH-"), seed.get(i).get("code").asText());
            assertEquals(kit.get(i).get("uuid"), seed.get(i).get("uuid"));
            assertEquals(kit.get(i).get("major"), seed.get(i).get("major"));
            assertEquals(kit.get(i).get("minor"), seed.get(i).get("minor"));
        }
    }

    @Test
    void productCountMatchesKitExpectation() throws IOException {
        JsonNode kit = MAPPER.readTree(Files.readString(KIT.resolve("dataset.json"), StandardCharsets.UTF_8));
        assertEquals(kit.get("expectedProductCount").asInt(), DemoSeedData.loadFromClasspath().products().size());
        assertTrue(kit.get("searchProbes").size() >= 3);
    }

    @Test
    void seedContainsNoRealBrandOrChainName() throws IOException {
        String all = (Files.readString(SEED.resolve("products.csv"), StandardCharsets.UTF_8)
                + Files.readString(SEED.resolve("store-seed.json"), StandardCharsets.UTF_8)
                + Files.readString(SEED.resolve("layout.json"), StandardCharsets.UTF_8)).toLowerCase();
        for (String brand : new String[] {"spar", "vöslauer", "barilla", "billa", "hofer", "lidl", "merkur", "penny", "leonding"}) {
            assertTrue(!all.contains(brand), "seed resources must not contain real brand/chain name: " + brand);
        }
    }
}
