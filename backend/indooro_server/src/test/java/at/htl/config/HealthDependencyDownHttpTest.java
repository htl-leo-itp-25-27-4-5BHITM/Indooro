package at.htl.config;

import at.htl.config.health.DependencyProbe;
import at.htl.config.health.DependencyProbeCache;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.Test;
import org.mockito.Mockito;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.not;

/**
 * Scenario "One dependency down keeps readiness unchanged": the probe results are fixed through the cache so the
 * answer does not depend on whether OpenSearch or PostgreSQL happen to run where the test runs.
 */
@QuarkusTest
class HealthDependencyDownHttpTest {

    @InjectMock
    DependencyProbeCache cache;

    @Test
    @TestSecurity(user = "ops", roles = "admin")
    void oneDownDependencyAnswersTheGroupWith503AndDoesNotTouchLiveness() {
        Mockito.when(cache.getAll(Mockito.anyList())).thenAnswer(inv -> {
            Map<String, DependencyProbe.Result> results = new LinkedHashMap<>();
            for (Object o : inv.getArgument(0, List.class)) {
                String name = ((DependencyProbe) o).name();
                results.put(name, name.equals("opensearch")
                        ? DependencyProbe.Result.down(1, DependencyProbe.DETAIL_UNREACHABLE)
                        : DependencyProbe.Result.up(1));
            }
            return results;
        });

        given().get("/q/health/group/dependencies").then()
                .statusCode(503)
                .body("status", equalTo("DOWN"))
                .body("checks[0].data.opensearch", equalTo("DOWN"))
                .body("checks[0].data.'opensearch.detail'", equalTo("unreachable"))
                .body("checks[0].data.postgres", equalTo("UP"))
                .body("checks[0].data.keycloak", equalTo("UP"));
        given().get("/q/health/live").then().statusCode(200).body(not(containsString("dependencies")));
    }
}
