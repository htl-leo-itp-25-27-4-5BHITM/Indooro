package at.htl.model;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;

class ProductTest {

    private static final ObjectMapper JSON = new ObjectMapper();

    @Test
    void roundTripWithKey() throws Exception {
        Product product = new Product(1, "Milch", 1.29, "120/1/1/1", "s1", "A");
        product.setProductKey("04006381333931");

        Product read = JSON.readValue(JSON.writeValueAsString(product), Product.class);

        assertEquals("04006381333931", read.getProductKey());
        assertEquals("Milch", read.getName());
    }

    @Test
    void nullKeyIsOmittedFromJson() throws Exception {
        JsonNode node = JSON.readTree(JSON.writeValueAsString(new Product(1, "Milch", 1.29, "120/1/1/1")));

        assertFalse(node.has("productKey"));
    }

    @Test
    void oldJsonWithoutKeyDeserialises() throws Exception {
        Product read = JSON.readValue("{\"id\":3,\"name\":\"Brot\",\"price\":2.5,\"layoutCode\":\"1/1/1/1\"}", Product.class);

        assertNull(read.getProductKey());
        assertEquals(3, read.getId());
    }

    @Test
    void explicitNullKeyIsAccepted() throws Exception {
        Product read = JSON.readValue("{\"id\":3,\"name\":\"Brot\",\"price\":2.5,\"layoutCode\":\"1/1/1/1\",\"productKey\":null}", Product.class);

        assertNull(read.getProductKey());
    }
}
