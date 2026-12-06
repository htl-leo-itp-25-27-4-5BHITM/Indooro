package at.htl.resource;

import at.htl.model.Product;
import at.htl.service.OpenSearchService;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import org.junit.jupiter.api.Test;

import java.util.List;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.equalTo;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Without indooro.catalog.default-store-code: requests without a store pass no store; the service then reads fail-closed. */
@QuarkusTest
class ProductStoreReadTest {

    private static final String PILOT_CODE = "SPAR-Leonding-001";

    @InjectMock OpenSearchService products;

    @Test
    void searchWithStoreCodePassesStoreFilter() throws Exception {
        when(products.searchProducts(anyString(), anyInt(), isNull(), any())).thenReturn(List.of(product(101, PILOT_CODE)));

        given().queryParam("q", "Backpulver").queryParam("storeCode", PILOT_CODE)
                .when().get("/api/products/search")
                .then().statusCode(200).body("[0].storeCode", equalTo(PILOT_CODE));

        verify(products).searchProducts("Backpulver", 10, null, PILOT_CODE);
    }

    @Test
    void searchWithoutStoreAndWithoutDefaultPassesNoStore() throws Exception {
        given().queryParam("q", "Backpulver")
                .when().get("/api/products/search")
                .then().statusCode(200);

        verify(products).searchProducts("Backpulver", 10, null, null);
    }

    @Test
    void listWithStoreCodePassesStoreFilter() throws Exception {
        given().queryParam("storeCode", PILOT_CODE)
                .when().get("/api/products")
                .then().statusCode(200);

        verify(products).getAllProducts(100, null, PILOT_CODE);
    }

    @Test
    void productByIdWithStoreCodeLooksUpInsideStore() throws Exception {
        when(products.getProductById(101, null, PILOT_CODE)).thenReturn(product(101, PILOT_CODE));

        given().queryParam("storeCode", PILOT_CODE)
                .when().get("/api/products/101")
                .then().statusCode(200).body("id", equalTo(101));

        verify(products).getProductById(101, null, PILOT_CODE);
    }

    @Test
    void unscopedReadsNeverExposeProductsWithStoreCode() throws Exception {
        Product legacy = new Product(7, "Vollmilch Legacy", 1.19, "310/1/1/1", null, null);
        when(products.searchProducts(anyString(), anyInt(), isNull(), isNull())).thenReturn(List.of(legacy));
        when(products.getAllProducts(anyInt(), isNull(), isNull())).thenReturn(List.of(legacy));

        given().queryParam("q", "milch").when().get("/api/products/search")
                .then().statusCode(200).body("storeCode", org.hamcrest.Matchers.everyItem(org.hamcrest.Matchers.nullValue()));
        given().when().get("/api/products")
                .then().statusCode(200).body("storeCode", org.hamcrest.Matchers.everyItem(org.hamcrest.Matchers.nullValue()));

        // Resource never invents a store: the service receives no store and applies the legacy-only scope.
        verify(products).searchProducts("milch", 10, null, null);
        verify(products).getAllProducts(100, null, null);
    }

    @Test
    void publicReadsReturnTheShopperViewOfRelocatedAndUnavailableProducts() throws Exception {
        Product relocated = product(12, PILOT_CODE);
        relocated.setAvailability("RELOCATED");
        relocated.setRelocatedLayoutCode("520/2/3/1");
        Product unavailable = product(13, PILOT_CODE);
        unavailable.setAvailability("UNAVAILABLE");
        unavailable.setAvailabilityReason("DISCONTINUED");
        Product plain = product(14, PILOT_CODE);
        when(products.searchProducts(anyString(), anyInt(), isNull(), any())).thenReturn(List.of(relocated, unavailable, plain));
        when(products.getAllProducts(anyInt(), isNull(), any())).thenReturn(List.of(relocated, unavailable, plain));
        when(products.getProductById(12, null, PILOT_CODE)).thenReturn(relocated);

        for (String json : List.of(
                given().queryParam("q", "x").queryParam("storeCode", PILOT_CODE).when().get("/api/products/search").asString(),
                given().queryParam("storeCode", PILOT_CODE).when().get("/api/products").asString())) {
            com.fasterxml.jackson.databind.JsonNode list = new com.fasterxml.jackson.databind.ObjectMapper().readTree(json);
            org.junit.jupiter.api.Assertions.assertEquals("520/2/3/1", list.get(0).get("layoutCode").asText());
            org.junit.jupiter.api.Assertions.assertEquals("RELOCATED", list.get(0).get("availability").asText());
            org.junit.jupiter.api.Assertions.assertFalse(list.get(0).has("relocatedLayoutCode"));
            org.junit.jupiter.api.Assertions.assertEquals("310/1/1/1", list.get(1).get("layoutCode").asText());
            org.junit.jupiter.api.Assertions.assertEquals("UNAVAILABLE", list.get(1).get("availability").asText());
            org.junit.jupiter.api.Assertions.assertEquals("DISCONTINUED", list.get(1).get("availabilityReason").asText());
            org.junit.jupiter.api.Assertions.assertFalse(list.get(2).has("availability"));
            org.junit.jupiter.api.Assertions.assertFalse(list.get(2).has("availabilityUpdatedAt"));
        }
        given().queryParam("storeCode", PILOT_CODE).when().get("/api/products/12")
                .then().statusCode(200).body("layoutCode", equalTo("520/2/3/1"), "availability", equalTo("RELOCATED"));
        // the stored product is not changed by the view (admin reads the raw document)
        org.junit.jupiter.api.Assertions.assertEquals("310/1/1/1", relocated.getLayoutCode());
    }

    private static Product product(int id, String storeCode) {
        return new Product(id, "Backpulver", 0.89, "310/1/1/1", null, storeCode);
    }
}
