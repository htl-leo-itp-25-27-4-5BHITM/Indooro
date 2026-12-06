package at.htl.resource.mobile;

import at.htl.admin.dto.OfferDtos.MobileOffer;
import at.htl.admin.dto.OfferDtos.MobileOffersResponse;
import at.htl.admin.dto.OfferDtos.MobilePlacement;
import at.htl.admin.service.StoreOfferService;
import at.htl.resource.admin.ApiErrorCode;
import at.htl.resource.admin.ApiException;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import jakarta.ws.rs.NotFoundException;
import jakarta.ws.rs.core.Response;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.nullValue;
import static org.mockito.Mockito.when;

@QuarkusTest
class MobileOfferResourceTest {

    private static final UUID STORE = UUID.fromString("a1a1a1a1-a1a1-a1a1-a1a1-a1a1a1a1a1a1");
    private static final String PATH = "/api/mobile/stores/" + STORE + "/offers";

    @InjectMock StoreOfferService service;

    @Test
    void publicListWithoutLoginIsNoCache() {
        MobileOffer placed = new MobileOffer(UUID.randomUUID(), 17, "K17", "Milch", 1.99, new BigDecimal("1.49"),
                "Wochenangebot", LocalDate.parse("2026-12-13"), new MobilePlacement("520/2/1/1", "s-9"), true);
        MobileOffer unplaced = new MobileOffer(UUID.randomUUID(), 18, null, "Butter", null, new BigDecimal("2.00"),
                "Aktion", LocalDate.parse("2026-12-14"), null, false);
        when(service.listForMobile(STORE)).thenReturn(
                new MobileOffersResponse(STORE, LocalDate.parse("2026-12-07"), List.of(placed, unplaced)));

        given().get(PATH)
                .then().statusCode(200)
                .header("Cache-Control", containsString("no-cache"))
                .body("storeId", equalTo(STORE.toString()))
                .body("date", equalTo("2026-12-07"))
                .body("offers[0].placement.shelfElementId", equalTo("s-9"))
                .body("offers[0].routeStop", equalTo(true))
                .body("offers[0].offerPrice", equalTo(1.49f))
                .body("offers[1].placement", nullValue())
                .body("offers[1].routeStop", equalTo(false));
    }

    @Test
    void unknownInactiveOrUnreleasedStoreIs404() {
        when(service.listForMobile(STORE)).thenThrow(new NotFoundException("Filiale nicht gefunden."));
        given().get(PATH).then().statusCode(404).body("error", equalTo("Filiale nicht gefunden."));
    }

    @Test
    void catalogDownIs503WithGermanMessage() {
        when(service.listForMobile(STORE)).thenThrow(new ApiException(ApiErrorCode.CATALOG_UNAVAILABLE,
                "Produktkatalog ist nicht erreichbar.", Response.Status.SERVICE_UNAVAILABLE));
        given().get(PATH).then().statusCode(503).body("code", equalTo("CATALOG_UNAVAILABLE"))
                .body("title", equalTo("Dienst nicht erreichbar"));
    }

    @Test
    void notAUuidIs404() {
        given().get("/api/mobile/stores/not-a-uuid/offers").then().statusCode(404);
    }
}
