package at.htl.config;

import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.Test;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.anyOf;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.not;

/** Health endpoints are reachable anonymously. The test profile does not prepare OpenSearch, so readiness is DOWN. */
@QuarkusTest
class HealthEndpointTest {

    @Test
    void livenessIsAnonymouslyUp() {
        given().get("/q/health/live").then().statusCode(200);
    }

    @Test
    void readinessIsAnonymouslyReachableAndReportsOpenSearchIndices() {
        given().get("/q/health/ready").then()
                .statusCode(503)
                .body("checks.name", hasItem("opensearch-indices"));
    }

    @Test
    void liveAndReadyDoNotContainTheDependenciesGroup() {
        given().get("/q/health/live").then().body(not(containsString("dependencies")));
        given().get("/q/health/ready").then().body(not(containsString("dependencies")))
                .body(not(containsString("\"postgres\"")))
                .body(not(containsString("\"keycloak\"")));
    }

    @Test
    void dependencyGroupRejectsAnonymousCallers() {
        given().get("/q/health/group/dependencies").then().statusCode(anyOf(equalTo(401), equalTo(403)));
    }

    @Test
    @TestSecurity(user = "ops", roles = "admin")
    void dependencyGroupAnswersForAdminWithAllowedKeysOnly() {
        // The test profile runs without OpenSearch and normally without PostgreSQL, so the group is DOWN (503);
        // keycloak is disabled (quarkus.oidc.enabled=false) and does not count.
        var response = given().get("/q/health/group/dependencies").then().extract();
        org.junit.jupiter.api.Assertions.assertTrue(response.statusCode() == 503 || response.statusCode() == 200);
        java.util.Map<String, Object> data = response.path("checks[0].data");
        // OpenSearch is DOWN locally, but UP in CI where a service container listens on 9200.
        org.junit.jupiter.api.Assertions.assertTrue(java.util.List.of("UP", "DOWN").contains(data.get("opensearch")));
        org.junit.jupiter.api.Assertions.assertEquals("disabled", data.get("keycloak.detail"));
        for (String key : data.keySet()) {
            org.junit.jupiter.api.Assertions.assertTrue(key.matches("(postgres|opensearch|keycloak)(\\.latencyMs|\\.detail)?|openai"), key);
        }
    }

    @Test
    void aggregateHealthEndpointDoesNotListTheDependenciesGroup() {
        var body = given().get("/q/health").then().extract();
        org.junit.jupiter.api.Assertions.assertFalse(body.asString().contains("dependencies"), body.asString());
    }
}
