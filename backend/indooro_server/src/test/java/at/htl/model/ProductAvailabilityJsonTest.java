package at.htl.model;

import at.htl.service.ProductAvailability;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

class ProductAvailabilityJsonTest {

    private static final ObjectMapper JSON = new ObjectMapper();

    @Test
    void roundTripWithTheFourFields() throws Exception {
        Product product = new Product(12, "Milch", 1.2, "310/1/1/1", "id-1", "S1");
        product.setAvailability("RELOCATED");
        product.setRelocatedLayoutCode("520/2/3/1");
        product.setAvailabilityUpdatedAt("2026-12-06T10:15:30Z");

        Product back = JSON.readValue(JSON.writeValueAsString(product), Product.class);

        assertEquals("RELOCATED", back.getAvailability());
        assertEquals("520/2/3/1", back.getRelocatedLayoutCode());
        assertEquals("2026-12-06T10:15:30Z", back.getAvailabilityUpdatedAt());
        assertNull(back.getAvailabilityReason());
    }

    @Test
    void oldDocumentWithoutFieldsDeserialises() throws Exception {
        Product old = JSON.readValue("{\"id\":1,\"name\":\"Brot\",\"price\":2.5,\"layoutCode\":\"1/1/1/1\"}", Product.class);

        assertNull(old.getAvailability());
        assertEquals(ProductAvailability.Status.AVAILABLE, ProductAvailability.statusOf(old));
    }

    @Test
    void untouchedProductSerialisesWithoutTheFourKeys() throws Exception {
        JsonNode json = JSON.valueToTree(new Product(1, "Brot", 2.5, "1/1/1/1"));

        for (String field : ProductAvailability.FIELDS) {
            assertFalse(json.has(field), field);
        }
        assertTrue(json.has("storeId"));
        assertTrue(json.get("storeId").isNull());
    }

    @Test
    void shopperViewOfRelocatedDoesNotEmitRelocatedLayoutCodeKey() throws Exception {
        Product product = new Product(12, "Milch", 1.2, "310/1/1/1");
        product.setAvailability("RELOCATED");
        product.setRelocatedLayoutCode("520/2/3/1");

        JsonNode json = JSON.valueToTree(ProductAvailability.shopperView(product));

        assertEquals("520/2/3/1", json.get("layoutCode").asText());
        assertEquals("RELOCATED", json.get("availability").asText());
        assertFalse(json.has("relocatedLayoutCode"));
        assertFalse(json.has("availabilityReason"));
    }
}
