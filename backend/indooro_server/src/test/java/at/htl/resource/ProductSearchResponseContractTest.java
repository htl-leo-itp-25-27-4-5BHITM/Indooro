package at.htl.resource;

import at.htl.model.Product;
import at.htl.service.OpenSearchService;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.restassured.path.json.JsonPath;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;

import static io.restassured.RestAssured.given;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;

/**
 * Spec "Search response contract stays unchanged by relevance work": the response of GET /api/products/search is a
 * list of product documents with the known fields. {@code productKey} was added by EP-21 and is only present when a
 * product has one; no relevance-related field (score, category hint, highlight) may appear.
 */
@QuarkusTest
class ProductSearchResponseContractTest {

    private static final Set<String> BASE_FIELDS = Set.of("id", "name", "price", "layoutCode", "storeId", "storeCode");

    @InjectMock OpenSearchService products;

    @Test
    void everyElementHasExactlyTheDocumentedFields() throws Exception {
        when(products.searchProducts(anyString(), anyInt(), any(), any())).thenReturn(List.of(
                new Product(430, "Spaghetti 500g", 1.49, "430/1/1/1", "store-uuid", "SPAR-Leonding-001"),
                new Product(9010, "Nudeln Penne", 1.29, "430/2/1/1", null, null)));

        JsonPath body = given().queryParam("q", "nudeln").queryParam("storeCode", "SPAR-Leonding-001")
                .when().get("/api/products/search")
                .then().statusCode(200).extract().jsonPath();

        List<Map<String, Object>> elements = body.getList("$");
        assertEquals(2, elements.size());
        for (Map<String, Object> element : elements) {
            assertEquals(new TreeSet<>(BASE_FIELDS), new TreeSet<>(element.keySet()), element.toString());
        }
        assertEquals(430, elements.get(0).get("id"));
        assertEquals("430/1/1/1", elements.get(0).get("layoutCode"));
    }

    @Test
    void aProductKeyIsTheOnlyPossibleAdditionAndOnlyWhenSet() throws Exception {
        Product keyed = new Product(1, "Milch 1L", 1.19, "310/1/1/1", null, null);
        keyed.setProductKey("gtin:9000000000007");
        when(products.searchProducts(anyString(), anyInt(), any(), any())).thenReturn(List.of(keyed));

        List<Map<String, Object>> elements = given().queryParam("q", "milch")
                .when().get("/api/products/search")
                .then().statusCode(200).extract().jsonPath().getList("$");

        Set<String> expected = new TreeSet<>(BASE_FIELDS);
        expected.add("productKey");
        assertEquals(expected, new TreeSet<>(elements.get(0).keySet()));
    }
}
