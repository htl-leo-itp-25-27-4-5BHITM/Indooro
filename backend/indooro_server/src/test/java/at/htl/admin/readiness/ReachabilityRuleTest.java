package at.htl.admin.readiness;

import org.junit.jupiter.api.Test;

import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class ReachabilityRuleTest {

    private static final String VALID = """
            {"minIsolatedRegionCells": 9, "minAisleWidthM": 1.0, "aisleCorridorMinLengthM": 2.0,
             "aisleMinGroupSubCells": 16, "subCellSizeM": 0.25, "maxCells": 1000000, "maxAisleGridAreaM2": 250000}
            """;

    @Test
    void defaultsMatchTheProvisionalValues() {
        ReachabilityRule rule = ReachabilityRule.DEFAULT;

        assertEquals(9, rule.minIsolatedRegionCells());
        assertEquals(1.0, rule.minAisleWidthM());
        assertEquals(2.0, rule.aisleCorridorMinLengthM());
        assertEquals(16, rule.aisleMinGroupSubCells());
        assertEquals(0.25, rule.subCellSizeM());
        assertEquals(1_000_000L, rule.maxCells());
        assertEquals(250_000.0, rule.maxAisleGridAreaM2());
        assertEquals(4, rule.subdivision());
    }

    @Test
    void validDocumentEqualsDefault() {
        assertEquals(ReachabilityRule.DEFAULT, parse(VALID));
    }

    @Test
    void everyMissingKeyFailsFast() {
        for (String key : new String[]{"minIsolatedRegionCells", "minAisleWidthM", "aisleCorridorMinLengthM",
                "aisleMinGroupSubCells", "subCellSizeM", "maxCells", "maxAisleGridAreaM2"}) {
            String without = VALID.replaceAll("\"" + key + "\": *[0-9.]+,? *", "");
            assertThrows(IllegalStateException.class, () -> parse(without), key);
        }
    }

    @Test
    void invalidValuesAreRejected() {
        assertThrows(IllegalStateException.class, () -> parse(VALID.replace("\"subCellSizeM\": 0.25", "\"subCellSizeM\": 0.3")));
        assertThrows(IllegalStateException.class, () -> parse(VALID.replace("\"minIsolatedRegionCells\": 9", "\"minIsolatedRegionCells\": 0")));
        assertThrows(IllegalStateException.class, () -> parse("[]"));
        assertThrows(IllegalStateException.class, () -> parse("{"));
    }

    private static ReachabilityRule parse(String json) {
        return ReachabilityRule.parse(new ByteArrayInputStream(json.getBytes(StandardCharsets.UTF_8)));
    }
}
