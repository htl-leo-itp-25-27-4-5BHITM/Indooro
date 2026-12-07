package at.htl.resource.admin;

import at.htl.admin.service.RetentionRunLog;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import jakarta.inject.Inject;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;
import java.util.Map;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.hasItems;
import static org.hamcrest.Matchers.nullValue;
import static org.junit.jupiter.api.Assertions.assertEquals;

/** Role lock and shape of GET /api/admin/retention (real policy and run log, no database). */
@QuarkusTest
class RetentionResourceTest {

    private static final String PATH = "/api/admin/retention";

    @Inject RetentionRunLog runLog;

    @Test
    void anonymousIsUnauthorized() {
        given().get(PATH).then().statusCode(401);
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void storeManagerIsForbidden() {
        given().get(PATH).then().statusCode(403);
    }

    @Test
    @TestSecurity(user = "region", roles = "region-manager")
    void regionManagerIsForbidden() {
        given().get(PATH).then().statusCode(403);
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void adminSeesNineStepsWithDefaults() {
        given().get(PATH).then().statusCode(200)
                .body("steps.id", contains("error-logs", "upsell-cache", "upsell-events", "upsell-dismissals",
                        "catalog-import-sessions", "legacy-layout-versions", "layout-versions", "audit-actors", "disabled-access"))
                .body("steps.value", contains(30, 1, 180, 30, 30, 50, 0, 0, 0))
                .body("steps.enabled", contains(true, true, true, true, true, true, false, false, false))
                .body("steps.kind", hasItems("DAYS", "COUNT"))
                .body("steps.property[6]", equalTo("indooro.retention.layout-versions-per-store"))
                .body("steps.target[6]", equalTo("layout_versions"))
                .body("steps.kind[6]", equalTo("COUNT"))
                .body("steps.target[5]", equalTo("Layout-Index (OpenSearch)"))
                .body("steps.property[7]", equalTo("indooro.retention.audit-actor-days"))
                .body("steps.target[8]", equalTo("user_access_assignments"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void lastRunIsNullUntilRecordedThenFilled() {
        Instant at = Instant.parse("2026-12-06T02:15:00Z");
        runLog.record("retention-resource-test-only", at, 1, true);
        // The shared bean may carry runs of other tests; assert on a step nothing else records.
        given().get(PATH).then().statusCode(200).body("steps.find { it.id == 'disabled-access' }.lastRun", nullValue());

        runLog.record("disabled-access", at, 12, true);
        try {
            given().get(PATH).then().statusCode(200)
                    .body("steps.find { it.id == 'disabled-access' }.lastRun.changed", equalTo(12))
                    .body("steps.find { it.id == 'disabled-access' }.lastRun.result", equalTo("OK"))
                    .body("steps.find { it.id == 'disabled-access' }.lastRun.at", equalTo("2026-12-06T02:15:00Z"));
            runLog.record("disabled-access", at, 0, false);
            given().get(PATH).then().body("steps.find { it.id == 'disabled-access' }.lastRun.result", equalTo("FAILED"));
        } finally {
            runLog.clear("disabled-access");
            runLog.clear("retention-resource-test-only");
        }
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void responseContainsOnlyTheSpecifiedKeys() {
        runLog.record("upsell-cache", Instant.parse("2026-12-06T02:15:00Z"), 1, true);
        try {
            Map<String, Object> body = given().get(PATH).then().statusCode(200).extract().jsonPath().getMap("$");
            assertEquals(List.of("steps"), List.copyOf(body.keySet()));
            List<Map<String, Object>> steps = given().get(PATH).jsonPath().getList("steps");
            for (Map<String, Object> step : steps) {
                assertEquals(List.of("enabled", "id", "kind", "label", "lastRun", "property", "target", "value"),
                        step.keySet().stream().sorted().toList());
                Object lastRun = step.get("lastRun");
                if (lastRun != null) {
                    @SuppressWarnings("unchecked")
                    Map<String, Object> run = (Map<String, Object>) lastRun;
                    assertEquals(List.of("at", "changed", "result"), run.keySet().stream().sorted().toList());
                }
            }
        } finally {
            runLog.clear("upsell-cache");
        }
    }
}
