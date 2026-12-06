package at.htl.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.io.InputStream;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Table test of {@link ProductKeys}; the vectors are shared with the admin UI port (productKeys.test.ts). */
class ProductKeysTest {

    @Test
    void vectorTable() throws Exception {
        JsonNode vectors;
        try (InputStream in = getClass().getResourceAsStream("/product-key-vectors.json")) {
            assertNotNull(in);
            vectors = new ObjectMapper().readTree(in);
        }
        assertTrue(vectors.size() > 10);
        for (JsonNode vector : vectors) {
            String input = vector.get("input").isNull() ? null : vector.get("input").asText();
            ProductKeys.Result result = ProductKeys.normalize(input);
            String label = "input=" + input;
            assertEquals(vector.get("ok").asBoolean(), result.ok(), label);
            if (vector.get("ok").asBoolean()) {
                String expected = vector.get("canonical").isNull() ? null : vector.get("canonical").asText();
                assertEquals(expected, result.canonical(), label);
                assertNull(result.reasonCode(), label);
            } else {
                assertEquals(vector.get("reason").asText(), result.reasonCode().name(), label);
                assertNull(result.canonical(), label);
                assertFalse(result.germanText().isBlank(), label);
            }
        }
    }

    @Test
    void spellingsOfOneGtinAreEqual() {
        assertEquals(ProductKeys.normalize("4006381333931").canonical(), ProductKeys.normalize("04006381333931").canonical());
        assertEquals("4006381333931", ProductKeys.displayForm("04006381333931"));
        assertEquals("001234", ProductKeys.displayForm("001234"));
        assertEquals("96385074", ProductKeys.displayForm("00000096385074"));
    }

    @Test
    void checkDigitFailureNamesTheKey() {
        ProductKeys.Result result = ProductKeys.normalize("4006381333932");
        assertTrue(result.germanText().contains("4006381333932"));
    }
}
