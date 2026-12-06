package at.htl.resource.mobile;

import at.htl.admin.dto.MobileDtos;
import at.htl.admin.repository.AuditLogRepository;
import at.htl.admin.repository.ErrorLogRepository;
import at.htl.admin.service.MobileStoreService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import jakarta.ws.rs.NotFoundException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.UUID;
import java.util.stream.Collectors;
import java.util.stream.IntStream;

import static io.restassured.RestAssured.given;
import static org.hamcrest.CoreMatchers.containsString;
import static org.hamcrest.CoreMatchers.equalTo;
import static org.hamcrest.CoreMatchers.not;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@QuarkusTest
class MobileRouteResourceTest {

    private static final UUID STORE_ID = UUID.fromString("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb");
    private static final String PATH = "/api/mobile/stores/{storeId}/route-order";
    private static final String LAYOUT = """
            {"gridSize":{"width":10,"height":4},"elements":[
              {"id":"e","type":"entrance","x":0,"y":3,"width":1,"height":1},
              {"id":"s1","type":"shelf","x":8,"y":1,"width":1,"height":1,"category":"101/1"},
              {"id":"s2","type":"shelf","x":2,"y":1,"width":1,"height":1,"category":"102/1"},
              {"id":"s3","type":"shelf","x":5,"y":1,"width":1,"height":1,"category":"103/1"},
              {"id":"c1","type":"checkout","x":9,"y":3,"width":1,"height":1}]}""";
    private static final String THREE_STOPS = """
            {"stops":[{"id":"a","layoutCode":"101/1/1/1"},{"id":"b","layoutCode":"102/1/1/1"},{"id":"c","layoutCode":"103/1/1/1"}],
             "includeCheckout":false}""";

    @InjectMock
    MobileStoreService mobileStoreService;

    @InjectMock
    ErrorLogRepository errorLogRepository;

    @InjectMock
    AuditLogRepository auditLogRepository;

    @BeforeEach
    void stubLayout() throws Exception {
        JsonNode layout = new ObjectMapper().readTree(LAYOUT);
        when(mobileStoreService.getCurrentLayoutWithEtag(any(UUID.class))).thenReturn(
                new MobileStoreService.LayoutWithEtag(
                        new MobileDtos.MobileLayoutResponse(STORE_ID, null, "DEFAULT", true, layout), "etag"));
    }

    @Test
    void ordersTheStopsAlongTheWalkableGraph() {
        given().contentType("application/json").body(THREE_STOPS)
                .when().post(PATH, STORE_ID)
                .then()
                .statusCode(200)
                .body("storeId", equalTo(STORE_ID.toString()))
                .body("source", equalTo("DEFAULT"))
                .body("mode", equalTo("OPTIMIZED"))
                .body("order.stopIds.flatten()", org.hamcrest.Matchers.contains("b", "c", "a"))
                .body("order.legMeters", org.hamcrest.Matchers.contains(5, 3, 3))
                .body("totalMeters", equalTo(11))
                .body("checkout", org.hamcrest.Matchers.nullValue())
                .body("budgetExhausted", equalTo(false));
    }

    @Test
    void theCheckoutLegIsPartOfTheTotal() {
        given().contentType("application/json").body("""
                        {"stops":[{"id":"a","layoutCode":"101/1/1/1"}]}""")
                .when().post(PATH, STORE_ID)
                .then()
                .statusCode(200)
                .body("checkout.elementId", equalTo("c1"))
                .body("totalMeters", equalTo(14)) // (0,3) to (8,0) = 11, then to the end cell (9,2) of checkout c1 = 1 + 2 = 3
                .body("checkout.legMeters", equalTo(3));
    }

    @Test
    void repeatedRequestsGiveByteIdenticalBodies() {
        String first = given().contentType("application/json").body(THREE_STOPS)
                .post(PATH, STORE_ID).then().statusCode(200).extract().asString();
        String second = given().contentType("application/json").body(THREE_STOPS)
                .post(PATH, STORE_ID).then().statusCode(200).extract().asString();
        assertEquals(first, second);
    }

    @Test
    void unknownAndInactiveStoresAre404() {
        when(mobileStoreService.getCurrentLayoutWithEtag(any(UUID.class)))
                .thenThrow(new NotFoundException("Filiale nicht gefunden."));
        given().contentType("application/json").body(THREE_STOPS)
                .when().post(PATH, UUID.randomUUID())
                .then().statusCode(404).body("error", equalTo("Filiale nicht gefunden."));

        when(mobileStoreService.getCurrentLayoutWithEtag(any(UUID.class)))
                .thenThrow(new NotFoundException("Filiale ist nicht aktiv."));
        given().contentType("application/json").body(THREE_STOPS)
                .when().post(PATH, STORE_ID)
                .then().statusCode(404).body("error", equalTo("Filiale ist nicht aktiv."));
    }

    @Test
    void invalidRequestsAre400AndDoNotEchoSubmittedValues() {
        String sixtyOne = IntStream.range(0, 61)
                .mapToObj(i -> "{\"id\":\"s" + i + "\",\"layoutCode\":\"SECRETCODE/1/1/1\"}")
                .collect(Collectors.joining(","));
        String[] bodies = {
                "{\"stops\":[]}",
                "{\"stops\":[" + sixtyOne + "]}",
                "{\"stops\":[{\"id\":\"a\",\"layoutCode\":\"SECRETCODE/1/1/1\"},{\"id\":\"a\",\"layoutCode\":\"102/1/1/1\"}]}",
                "{\"stops\":[{\"id\":\" \",\"layoutCode\":\"SECRETCODE/1/1/1\"}]}",
                "{\"stops\":[{\"id\":\"a\",\"layoutCode\":\"SECRETCODE/1/1/1\"}],\"start\":{\"x\":1e999,\"y\":3.14159}}",
                "{\"stops\":[{\"id\":\"a\",\"layoutCode\":\"SECRETCODE/1/1/1\"}],\"mode\":\"WARP\"}",
        };
        for (String body : bodies) {
            given().contentType("application/json").body(body)
                    .when().post(PATH, STORE_ID)
                    .then().statusCode(400)
                    .body(not(containsString("SECRETCODE")))
                    .body(not(containsString("3.14159")))
                    .body(not(containsString("WARP")));
        }
    }

    @Test
    void aSuccessfulRequestWithAStartPointLeavesNoRowBehind() {
        given().contentType("application/json")
                .body("{\"stops\":[{\"id\":\"a\",\"layoutCode\":\"101/1/1/1\"}],\"start\":{\"x\":4.5,\"y\":3.5}}")
                .when().post(PATH, STORE_ID)
                .then().statusCode(200).body("start.fromEntrance", equalTo(false));

        // the repositories behind ErrorLogService and the audit log are mocks here: no call means no new row
        verifyNoInteractions(errorLogRepository, auditLogRepository);
    }
}
