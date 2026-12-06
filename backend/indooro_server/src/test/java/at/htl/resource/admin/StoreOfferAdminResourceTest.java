package at.htl.resource.admin;

import at.htl.admin.dto.OfferDtos.OfferPage;
import at.htl.admin.dto.OfferDtos.OfferResponse;
import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.StoreOfferService;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import jakarta.ws.rs.ForbiddenException;
import jakarta.ws.rs.NotFoundException;
import jakarta.ws.rs.core.Response;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.endsWith;
import static org.hamcrest.Matchers.equalTo;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@QuarkusTest
class StoreOfferAdminResourceTest {

    private static final UUID STORE = UUID.fromString("91919191-9191-9191-9191-919191919191");
    private static final UUID OTHER = UUID.fromString("92929292-9292-9292-9292-929292929292");
    private static final UUID OFFER = UUID.fromString("93939393-9393-9393-9393-939393939393");
    private static final String BASE = "/api/stores/" + STORE + "/offers";
    private static final String BODY = "{\"productId\":17,\"label\":\"Wochenangebot\",\"offerPrice\":1.49,"
            + "\"validFrom\":\"2026-12-07\",\"validTo\":\"2026-12-13\"}";

    @InjectMock StoreOfferService service;
    @InjectMock AdminAccessService access;

    private static OfferResponse offer() {
        return new OfferResponse(OFFER, STORE, 17, "K17", "Milch", 1.99, "Wochenangebot", new BigDecimal("1.49"),
                LocalDate.parse("2026-12-07"), LocalDate.parse("2026-12-13"), null, false, "ACTIVE", "VALID",
                List.of(), Instant.parse("2026-12-07T09:00:00Z"));
    }

    @Test
    void anonymousIsUnauthorized() {
        given().get(BASE).then().statusCode(401);
        given().contentType("application/json").body(BODY).post(BASE).then().statusCode(401);
        given().contentType("application/json").body(BODY).put(BASE + "/" + OFFER).then().statusCode(401);
        given().post(BASE + "/" + OFFER + "/withdraw").then().statusCode(401);
        verify(service, never()).create(any(), any());
    }

    @Test
    @TestSecurity(user = "guest", roles = "guest")
    void otherRolesAreForbidden() {
        given().get(BASE).then().statusCode(403);
        given().contentType("application/json").body(BODY).post(BASE).then().statusCode(403);
        verify(service, never()).create(any(), any());
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void storeManagerCreatesWith201AndLocation() {
        when(service.create(eq(STORE), any())).thenReturn(offer());

        given().contentType("application/json").body(BODY).post(BASE)
                .then().statusCode(201)
                .header("Location", endsWith(BASE + "/" + OFFER))
                .body("id", equalTo(OFFER.toString()))
                .body("state", equalTo("VALID"))
                .body("offerPrice", equalTo(1.49f))
                .body("validTo", equalTo("2026-12-13"));
        verify(access).requireStoreAccess(STORE);
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void listPassesFilterAndPaging() {
        when(service.list(STORE, "upcoming", 1, 20)).thenReturn(new OfferPage(List.of(offer()), 1, 20, 21));

        given().queryParam("state", "upcoming").queryParam("page", 1).queryParam("size", 20).get(BASE)
                .then().statusCode(200)
                .body("totalElements", equalTo(21))
                .body("content[0].productName", equalTo("Milch"));
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void listDefaultsToAllFiftyFirstPage() {
        when(service.list(STORE, "all", 0, 50)).thenReturn(new OfferPage(List.of(), 0, 50, 0));
        given().get(BASE).then().statusCode(200).body("content.size()", equalTo(0));
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void foreignStoreIs403AndNeverReachesTheService() {
        doThrow(new ForbiddenException("Kein Zugriff auf diese Filiale.")).when(access).requireStoreAccess(OTHER);

        given().get("/api/stores/" + OTHER + "/offers").then().statusCode(403);
        given().contentType("application/json").body(BODY).post("/api/stores/" + OTHER + "/offers").then().statusCode(403);
        given().contentType("application/json").body(BODY).put("/api/stores/" + OTHER + "/offers/" + OFFER).then().statusCode(403);
        given().post("/api/stores/" + OTHER + "/offers/" + OFFER + "/withdraw").then().statusCode(403);
        verify(service, never()).list(any(), any(), org.mockito.ArgumentMatchers.anyInt(), org.mockito.ArgumentMatchers.anyInt());
        verify(service, never()).create(any(), any());
        verify(service, never()).update(any(), any(), any());
        verify(service, never()).withdraw(any(), any());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void offerOfAnotherStoreIs404() {
        when(service.update(eq(STORE), eq(OFFER), any())).thenThrow(new NotFoundException("Angebot nicht gefunden."));

        given().contentType("application/json").body(BODY).put(BASE + "/" + OFFER)
                .then().statusCode(404)
                .body("error", equalTo("Angebot nicht gefunden."));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void reasonCodesAndGermanMessagesReachTheClient() {
        when(service.create(eq(STORE), any())).thenThrow(new ApiException(ApiErrorCode.OFFER_PERIOD_INVALID,
                "Der Zeitraum ist ungültig.", Response.Status.BAD_REQUEST));
        given().contentType("application/json").body(BODY).post(BASE)
                .then().statusCode(400).body("code", equalTo("OFFER_PERIOD_INVALID"))
                .body("error", containsString("Zeitraum"));

        when(service.update(eq(STORE), eq(OFFER), any())).thenThrow(new ApiException(ApiErrorCode.OFFER_OVERLAP,
                "Für dieses Produkt gibt es bereits ein Angebot im Zeitraum 2026-12-07 bis 2026-12-13.",
                Response.Status.CONFLICT));
        given().contentType("application/json").body(BODY).put(BASE + "/" + OFFER)
                .then().statusCode(409).body("code", equalTo("OFFER_OVERLAP"))
                .body("error", containsString("2026-12-07 bis 2026-12-13"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void withdrawAnswers200WithTheOffer() {
        when(service.withdraw(STORE, OFFER)).thenReturn(offer());
        given().post(BASE + "/" + OFFER + "/withdraw").then().statusCode(200).body("id", equalTo(OFFER.toString()));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void emptyBodyIs400() {
        given().contentType("application/json").post(BASE).then().statusCode(400);
    }
}
