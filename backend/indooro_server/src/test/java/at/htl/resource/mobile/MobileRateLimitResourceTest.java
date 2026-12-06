package at.htl.resource.mobile;

import at.htl.admin.dto.MobileDtos;
import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.MobileStoreService;
import at.htl.admin.service.UpsellSuggestionService;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.Test;

import java.util.Map;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.not;
import static org.hamcrest.Matchers.notNullValue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;

@QuarkusTest
@TestProfile(MobileRateLimitResourceTest.TightLimits.class)
class MobileRateLimitResourceTest {

    private static final String EVENT_BODY = "{\"eventType\":\"dismissed\",\"checkedProductId\":1,\"suggestedProductId\":2}";

    @InjectMock
    UpsellSuggestionService upsellSuggestionService;

    @InjectMock
    AdminAccessService adminAccessService;

    @InjectMock
    MobileStoreService mobileStoreService;

    @Test
    void returnsTooManyRequestsWithRetryAfterAndJsonError() {
        doNothing().when(upsellSuggestionService).recordEvent(any());

        postEvent("198.51.100.10").statusCode(202);
        postEvent("198.51.100.10").statusCode(202);

        postEvent("198.51.100.10")
                .statusCode(429)
                .contentType(containsString("application/json"))
                .header("Retry-After", notNullValue())
                .body("status", equalTo(429))
                .body("error", containsString("Zu viele Anfragen"))
                .body("path", containsString("/api/mobile/upsell/events"));
    }

    @Test
    void planRequestOverTheLimitIsRejectedWithoutCallingTheService() {
        // The mock returns no plan; only the limiter outcome matters here.
        postPlan("198.51.100.30").statusCode(not(equalTo(429)));
        postPlan("198.51.100.30")
                .statusCode(429)
                .header("Retry-After", notNullValue())
                .body("path", containsString("/api/mobile/upsell/plan"));

        // Only the first request reaches the service (and therefore OpenAI).
        verify(upsellSuggestionService, times(1)).plan(any());
    }

    @Test
    void suggestionsShareThePlanBudgetPerClient() {
        postPlan("198.51.100.31").statusCode(not(equalTo(429)));
        given()
                .contentType("application/json")
                .header("X-Forwarded-For", "198.51.100.31")
                .body("{}")
                .post("/api/mobile/upsell/suggestions")
                .then()
                .statusCode(429);

        verify(upsellSuggestionService, never()).suggestions(any());
    }

    @Test
    void versionedEventsShareTheUnversionedRateLimit() {
        doNothing().when(upsellSuggestionService).recordEvent(any());

        postEvent("198.51.100.41").statusCode(202);
        postEvent("198.51.100.41").statusCode(202);
        given().contentType("application/json").header("X-Forwarded-For", "198.51.100.41")
                .body(EVENT_BODY).post("/api/v1/mobile/upsell/events")
                .then().statusCode(429).header("Retry-After", notNullValue());

        verify(upsellSuggestionService, times(2)).recordEvent(any());
    }

    @Test
    void limitsAreIsolatedPerForwardedClient() {
        doNothing().when(upsellSuggestionService).recordEvent(any());

        postEvent("198.51.100.20").statusCode(202);
        postEvent("198.51.100.20").statusCode(202);
        postEvent("198.51.100.20").statusCode(429);

        postEvent("198.51.100.21").statusCode(202);
    }

    @Test
    void firstForwardedHopIsUsedAsClientKey() {
        doNothing().when(upsellSuggestionService).recordEvent(any());

        given()
                .contentType("application/json")
                .header("X-Forwarded-For", "198.51.100.30, 10.0.0.1")
                .body(EVENT_BODY)
                .post("/api/mobile/upsell/events")
                .then().statusCode(202);
        given()
                .contentType("application/json")
                .header("X-Forwarded-For", "198.51.100.30, 10.9.9.9")
                .body(EVENT_BODY)
                .post("/api/mobile/upsell/events")
                .then().statusCode(202);
        given()
                .contentType("application/json")
                .header("X-Forwarded-For", "198.51.100.30")
                .body(EVENT_BODY)
                .post("/api/mobile/upsell/events")
                .then().statusCode(429);
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void exportIsLimitedToOnePerMinuteInThisProfile() {
        String pdfBody = "[{\"id\":1,\"name\":\"Apfel\",\"layoutCode\":\"310/1/1/1\"}]";

        given().contentType("application/json").header("X-Forwarded-For", "198.51.100.40")
                .body(pdfBody).post("/api/export/pdf")
                .then().statusCode(200);
        given().contentType("application/json").header("X-Forwarded-For", "198.51.100.40")
                .body(pdfBody).post("/api/export/pdf")
                .then().statusCode(429)
                .header("Retry-After", notNullValue());
    }

    @Test
    void routeOrderOverTheLimitGets429WithRetryAfterAndTheLayoutReadStays200() throws Exception {
        String store = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb";
        when(mobileStoreService.getCurrentLayoutWithEtag(any(java.util.UUID.class))).thenReturn(
                new MobileStoreService.LayoutWithEtag(
                        new MobileDtos.MobileLayoutResponse(java.util.UUID.fromString(store), null, "DEFAULT", true,
                                new com.fasterxml.jackson.databind.ObjectMapper()
                                        .readTree("{\"gridSize\":{\"width\":4,\"height\":3},\"elements\":[]}")),
                        "etag"));
        String body = "{\"stops\":[{\"id\":\"a\",\"layoutCode\":\"101/1/1/1\"}]}";

        for (int i = 0; i < 2; i++) {
            given().contentType("application/json").header("X-Forwarded-For", "198.51.100.50").body(body)
                    .post("/api/mobile/stores/" + store + "/route-order").then().statusCode(200);
        }
        given().contentType("application/json").header("X-Forwarded-For", "198.51.100.50").body(body)
                .post("/api/mobile/stores/" + store + "/route-order")
                .then()
                .statusCode(429)
                .header("Retry-After", notNullValue())
                .body("path", containsString("/route-order"));

        // other mobile routes are unaffected, and another client has its own budget
        given().header("X-Forwarded-For", "198.51.100.50")
                .get("/api/mobile/stores/" + store + "/layout/current").then().statusCode(200);
        given().contentType("application/json").header("X-Forwarded-For", "198.51.100.51").body(body)
                .post("/api/mobile/stores/" + store + "/route-order").then().statusCode(200);
    }

    /** Sehr kleine Limits nur für diese Klasse; die Default-Test-Limits bleiben für alle anderen Klassen hoch. */
    public static class TightLimits implements QuarkusTestProfile {

        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "indooro.ratelimit.upsell.max-requests", "1",
                    "indooro.ratelimit.upsell.window-seconds", "600",
                    "indooro.ratelimit.upsell-event.max-requests", "2",
                    "indooro.ratelimit.upsell-event.window-seconds", "600",
                    "indooro.ratelimit.heavy.max-requests", "1",
                    "indooro.ratelimit.heavy.window-seconds", "60",
                    "indooro.ratelimit.route-order.max-requests", "2",
                    "indooro.ratelimit.route-order.window-seconds", "600"
            );
        }
    }

    private io.restassured.response.ValidatableResponse postPlan(String forwardedFor) {
        return given()
                .contentType("application/json")
                .header("X-Forwarded-For", forwardedFor)
                .body("{\"storeCode\":\"test\",\"currentListProductIds\":[1]}")
                .post("/api/mobile/upsell/plan")
                .then();
    }

    private io.restassured.response.ValidatableResponse postEvent(String forwardedFor) {
        return given()
                .contentType("application/json")
                .header("X-Forwarded-For", forwardedFor)
                .body(EVENT_BODY)
                .post("/api/mobile/upsell/events")
                .then();
    }
}
