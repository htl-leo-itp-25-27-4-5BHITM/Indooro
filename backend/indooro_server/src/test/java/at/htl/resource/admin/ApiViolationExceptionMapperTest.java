package at.htl.resource.admin;

import at.htl.admin.service.ErrorLogService;
import at.htl.admin.service.RegionAdminService;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.nullValue;
import static org.hamcrest.Matchers.startsWith;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.verify;

/** Bean Validation failures answer with the shared envelope, not the framework violation report. */
@QuarkusTest
class ApiViolationExceptionMapperTest {

    @InjectMock
    ErrorLogService errorLogService;

    @InjectMock
    RegionAdminService regionAdminService;

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void emptyRegionNameIsAValidationFailedEnvelope() {
        given().contentType("application/json").body("{\"code\":\"R1\",\"name\":\"\"}")
                .when().post("/api/regions")
                .then()
                .statusCode(400)
                .contentType(startsWith("application/json"))
                .body("status", equalTo(400))
                .body("code", equalTo("VALIDATION_FAILED"))
                .body("type", equalTo("about:blank"))
                .body("title", equalTo("Ungültige Anfrage"))
                .body("error", equalTo("Eingaben ungültig."))
                .body("detail", equalTo("Eingaben ungültig."))
                .body("method", equalTo("POST"))
                .body("path", equalTo("/api/regions"))
                .body("instance", equalTo("/api/regions"))
                .body("correlationId", nullValue())
                .body("violations.field", hasItem("name"));

        verify(errorLogService).record(eq(400), eq("POST"), anyString(), anyString(), any(), isNull(), eq(true));
    }

    @Test
    void problemJsonIsOfferedOnRequest() {
        given().accept("application/problem+json").contentType("application/json").body("{\"name\":\"\"}")
                .when().post("/api/test-error-probe/validate")
                .then()
                .statusCode(400)
                .contentType(startsWith("application/problem+json"))
                .body("code", equalTo("VALIDATION_FAILED"));
    }

    @Test
    void notFoundAnswersProblemJsonWhenOnlyProblemJsonIsAccepted() {
        given().accept("application/problem+json")
                .when().get("/api/test-error-probe/status/404")
                .then()
                .statusCode(404)
                .contentType(startsWith("application/problem+json"))
                .body("code", equalTo("NOT_FOUND"))
                .body("error", equalTo("probe-404 detail"));
        given()
                .when().get("/api/test-error-probe/status/404")
                .then()
                .statusCode(404)
                .contentType(startsWith("application/json"));
    }

    @Test
    void violationsHaveAStableOrder() {
        List<List<String>> reads = new ArrayList<>();
        for (int i = 0; i < 2; i++) {
            reads.add(given().contentType("application/json").body("{}")
                    .when().post("/api/test-error-probe/validate")
                    .then().statusCode(400)
                    .body("violations", hasSize(3))
                    .extract().path("violations.field"));
        }
        assertEquals(List.of("label", "name", "title"), reads.get(0));
        assertEquals(reads.get(0), reads.get(1));
    }

    @Test
    void moreThanOneHundredViolationsAreCut() {
        StringBuilder body = new StringBuilder("[");
        for (int i = 0; i < 150; i++) {
            body.append(i == 0 ? "" : ",").append("{\"name\":\"\"}");
        }
        body.append("]");
        given().contentType("application/json").body(body.toString())
                .when().post("/api/test-error-probe/validate-list")
                .then()
                .statusCode(400)
                .body("code", equalTo("VALIDATION_FAILED"))
                .body("violations", hasSize(100))
                .body("detail", containsString("100 von 150"))
                .body("error", containsString("100 von 150"));
    }
}
