package at.htl.resource;

import io.quarkus.test.junit.QuarkusTest;
import org.junit.jupiter.api.Test;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.nullValue;

@QuarkusTest
class CorsPolicyTest {

    @Test
    void allowedDevOriginReceivesCorsHeader() {
        given()
                .header("Origin", "http://localhost:5173")
                .header("Access-Control-Request-Method", "GET")
                .when().options("/api/categories")
                .then()
                .header("Access-Control-Allow-Origin", equalTo("http://localhost:5173"));
    }

    @Test
    void unknownOriginReceivesNoCorsHeader() {
        given()
                .header("Origin", "https://evil.example")
                .header("Access-Control-Request-Method", "GET")
                .when().options("/api/categories")
                .then()
                .header("Access-Control-Allow-Origin", nullValue());
    }

    @Test
    void requestIdHeaderIsAllowedAndExposed() {
        given()
                .header("Origin", "http://localhost:5173")
                .header("Access-Control-Request-Method", "GET")
                .header("Access-Control-Request-Headers", "x-request-id")
                .when().options("/api/categories")
                .then()
                .header("Access-Control-Allow-Headers", org.hamcrest.Matchers.containsStringIgnoringCase("x-request-id"));
        given()
                .header("Origin", "http://localhost:5173")
                .when().get("/api/test-error-probe/status/404")
                .then()
                .header("Access-Control-Expose-Headers", org.hamcrest.Matchers.containsStringIgnoringCase("X-Request-Id"));
    }
}
