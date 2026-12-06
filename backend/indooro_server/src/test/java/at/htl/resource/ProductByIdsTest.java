package at.htl.resource;

import at.htl.model.Product;
import at.htl.service.OpenSearchService;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.stream.Collectors;
import java.util.stream.IntStream;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.hasSize;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyCollection;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** GET /api/products/by-ids: shopper view, limits, fail-closed store scope, literal path before /{id}. */
@QuarkusTest
class ProductByIdsTest {

    private static final String STORE = "SPAR-Leonding-001";

    @InjectMock OpenSearchService products;

    private static Product product(int id) {
        return new Product(id, "Produkt " + id, 1.0, "310/1/1/" + id, null, STORE);
    }

    @Test
    void returnsTheShopperViewAndOmitsUnknownIdsInRequestOrder() throws Exception {
        Product relocated = product(2);
        relocated.setAvailability("RELOCATED");
        relocated.setRelocatedLayoutCode("520/2/3/1");
        when(products.getProductsByIdsInStore(anyCollection(), isNull(), org.mockito.ArgumentMatchers.eq(STORE)))
                .thenReturn(List.of(product(1), relocated, product(3)));

        given().queryParam("ids", "3,2,1,99,2").queryParam("storeCode", STORE)
                .when().get("/api/products/by-ids")
                .then().statusCode(200)
                .body("id", contains(3, 2, 1), "[1].layoutCode", equalTo("520/2/3/1"),
                        "[1].availability", equalTo("RELOCATED"));

        verify(products).getProductsByIdsInStore(
                org.mockito.ArgumentMatchers.argThat(ids -> ids.size() == 4), isNull(), org.mockito.ArgumentMatchers.eq(STORE));
    }

    @Test
    void literalPathIsNotCapturedByTheIdPath() throws Exception {
        when(products.getProductsByIdsInStore(anyCollection(), any(), any())).thenReturn(List.of());

        given().queryParam("ids", "1").queryParam("storeCode", STORE)
                .when().get("/api/products/by-ids").then().statusCode(200).body("$", hasSize(0));

        verify(products, never()).getProductById(any(), any(), any());
    }

    @Test
    void hundredIdsAreAcceptedAndHundredAndOneRefused() throws Exception {
        when(products.getProductsByIdsInStore(anyCollection(), any(), any())).thenReturn(List.of());
        String hundred = IntStream.rangeClosed(1, 100).mapToObj(String::valueOf).collect(Collectors.joining(","));

        given().queryParam("ids", hundred).queryParam("storeCode", STORE).when().get("/api/products/by-ids").then().statusCode(200);
        given().queryParam("ids", hundred + ",101").queryParam("storeCode", STORE).when().get("/api/products/by-ids").then().statusCode(400);

        verify(products, org.mockito.Mockito.times(1)).getProductsByIdsInStore(anyCollection(), any(), any());
    }

    @Test
    void invalidAndMissingIdsAreBadRequests() throws Exception {
        given().queryParam("ids", "a,1").queryParam("storeCode", STORE).when().get("/api/products/by-ids").then().statusCode(400);
        given().queryParam("ids", "0").queryParam("storeCode", STORE).when().get("/api/products/by-ids").then().statusCode(400);
        given().queryParam("storeCode", STORE).when().get("/api/products/by-ids").then().statusCode(400);
        given().queryParam("ids", " , ").queryParam("storeCode", STORE).when().get("/api/products/by-ids").then().statusCode(400);

        verify(products, never()).getProductsByIdsInStore(anyCollection(), any(), any());
    }

    @Test
    void withoutAnyStoreTheServiceGetsNoStoreAndStaysFailClosed() throws Exception {
        when(products.getProductsByIdsInStore(anyCollection(), isNull(), isNull())).thenReturn(List.of());

        given().queryParam("ids", "1,2").when().get("/api/products/by-ids").then().statusCode(200);

        verify(products).getProductsByIdsInStore(anyCollection(), isNull(), isNull());
    }
}
