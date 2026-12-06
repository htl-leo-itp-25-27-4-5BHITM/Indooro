package at.htl.config;

import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.Test;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.anyOf;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.not;

@QuarkusTest
class MetricsEndpointTest {

    @Test
    void anonymousScrapeIsRejected() {
        given().get("/q/metrics").then()
                .statusCode(anyOf(equalTo(401), equalTo(403)))
                .body(not(containsString("http_server_requests")));
    }

    @Test
    @TestSecurity(user = "ops", roles = "admin")
    void adminScrapeListsHttpAndJvmMeters() {
        given().get("/api/test-error-probe/status/404").then().statusCode(404);
        given().get("/q/metrics").then()
                .statusCode(200)
                .body(containsString("http_server_requests_seconds_count"))
                .body(containsString("jvm_memory_used_bytes"));
    }

    @Test
    void livenessAndReadinessStayAnonymous() {
        int live = given().get("/q/health/live").statusCode();
        int ready = given().get("/q/health/ready").statusCode();
        org.junit.jupiter.api.Assertions.assertNotEquals(401, live);
        org.junit.jupiter.api.Assertions.assertNotEquals(403, live);
        org.junit.jupiter.api.Assertions.assertNotEquals(401, ready);
        org.junit.jupiter.api.Assertions.assertNotEquals(403, ready);
    }

    @Test
    @TestSecurity(user = "ops", roles = "admin")
    void metricsContainNoPersonalDataOrTokens() {
        given().header("Authorization", "Bearer eyJ-secret-token-value")
                .header("X-Forwarded-For", "203.0.113.99")
                .get("/api/test-error-probe/status/404?email=jane.doe@example.org&token=query-secret").then()
                .statusCode(404);
        String body = given().get("/q/metrics").then().statusCode(200).extract().asString();
        for (String forbidden : new String[]{"eyJ-secret-token-value", "203.0.113.99", "jane.doe", "query-secret", "example.org"}) {
            org.junit.jupiter.api.Assertions.assertFalse(body.contains(forbidden), forbidden);
        }
    }
}
