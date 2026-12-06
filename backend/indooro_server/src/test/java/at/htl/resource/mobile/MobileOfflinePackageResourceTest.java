package at.htl.resource.mobile;

import at.htl.service.offline.CanonicalJson;
import at.htl.service.offline.CatalogueUnavailableException;
import at.htl.service.offline.OfflinePackageBuilder;
import at.htl.service.offline.OfflinePackageBuilder.BuiltManifest;
import at.htl.service.offline.OfflinePackageBuilder.BuiltPart;
import at.htl.service.offline.OfflinePackageService;
import at.htl.model.Product;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.restassured.response.Response;
import jakarta.ws.rs.NotFoundException;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.CoreMatchers.equalTo;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.emptyString;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.when;

@QuarkusTest
class MobileOfflinePackageResourceTest {

    private static final UUID STORE_ID = UUID.fromString("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb");
    private static final String BASE = "/api/mobile/stores/{storeId}/offline-package";
    private static final OfflinePackageBuilder BUILDER = new OfflinePackageBuilder(new ObjectMapper());

    @InjectMock
    OfflinePackageService service;

    private BuiltPart beacons() {
        return BUILDER.beacons(STORE_ID, List.of());
    }

    private BuiltPart catalogue() {
        return BUILDER.catalogue(STORE_ID, "S1", List.of(new Product(1, "Milch", 1.29, "1/1/1/1")), false);
    }

    private BuiltManifest stubManifest() {
        BuiltPart layout = new BuiltPart("layout", "{}".getBytes(), CanonicalJson.sha256Hex("{}".getBytes()), null, false, 0);
        BuiltManifest manifest = BUILDER.manifest(STORE_ID, layout, beacons(), catalogue());
        when(service.manifest(STORE_ID)).thenReturn(manifest);
        return manifest;
    }

    @Test
    void manifestReturns200WithStrongEtagAndNoCache() {
        BuiltManifest manifest = stubManifest();
        String version = manifest.manifest().packageVersion();

        given().when().get(BASE + "/manifest", STORE_ID)
                .then().statusCode(200)
                .header("ETag", equalTo("\"" + version + "\""))
                .header("Cache-Control", containsString("no-cache"))
                .header("Content-Type", containsString("application/json"))
                .body("format", equalTo("indooro-offline-store-package/1"))
                .body("packageVersion", equalTo(version))
                .body("parts.name", equalTo(List.of("layout", "beacons", "catalogue")));
    }

    @Test
    void manifestAnswers304ForQuotedWeakListAndWildcard() {
        String version = stubManifest().manifest().packageVersion();
        for (String header : List.of("\"" + version + "\"", "W/\"" + version + "\"", "\"old\", \"" + version + "\"", "*")) {
            given().header("If-None-Match", header)
                    .when().get(BASE + "/manifest", STORE_ID)
                    .then().statusCode(304)
                    .header("ETag", equalTo("\"" + version + "\""))
                    .header("Cache-Control", containsString("no-cache"))
                    .body(emptyString());
        }
    }

    @Test
    void manifestWithOtherEtagReturns200() {
        stubManifest();
        given().header("If-None-Match", "\"other\"")
                .when().get(BASE + "/manifest", STORE_ID)
                .then().statusCode(200);
    }

    @Test
    void partReturns200WithBodyHashEqualToVersionAndEtag() {
        BuiltPart part = catalogue();
        when(service.part(STORE_ID, "catalogue")).thenReturn(part);

        Response response = given().when().get(BASE + "/parts/catalogue", STORE_ID)
                .then().statusCode(200)
                .header("ETag", equalTo("\"" + part.version() + "\""))
                .header("Cache-Control", containsString("no-cache"))
                .header("Content-Type", containsString("application/json"))
                .extract().response();
        assertEquals(part.version(), CanonicalJson.sha256Hex(response.asByteArray()));
    }

    @Test
    void partAnswers304ForMatchingIfNoneMatch() {
        BuiltPart part = beacons();
        when(service.part(STORE_ID, "beacons")).thenReturn(part);

        given().header("If-None-Match", "\"" + part.version() + "\"")
                .when().get(BASE + "/parts/beacons", STORE_ID)
                .then().statusCode(304)
                .header("ETag", equalTo("\"" + part.version() + "\""))
                .body(emptyString());
    }

    @Test
    void unknownStoreIs404() {
        when(service.manifest(any())).thenThrow(new NotFoundException("Filiale nicht gefunden."));
        when(service.part(any(), any())).thenThrow(new NotFoundException("Filiale nicht gefunden."));

        given().when().get(BASE + "/manifest", STORE_ID).then().statusCode(404);
        given().when().get(BASE + "/parts/layout", STORE_ID).then().statusCode(404);
    }

    @Test
    void unknownPartIs404() {
        when(service.part(eq(STORE_ID), eq("recipes"))).thenThrow(new NotFoundException("Teil nicht gefunden."));
        given().when().get(BASE + "/parts/recipes", STORE_ID)
                .then().statusCode(404)
                .body("error", equalTo("Teil nicht gefunden."));
    }

    @Test
    void indexOutageAnswers503WithRetryAfterForManifestAndCatalogue() {
        when(service.manifest(STORE_ID)).thenThrow(new CatalogueUnavailableException("down", null));
        when(service.part(STORE_ID, "catalogue")).thenThrow(new CatalogueUnavailableException("down", null));

        given().when().get(BASE + "/manifest", STORE_ID)
                .then().statusCode(503).header("Retry-After", equalTo("30"))
                .body("status", equalTo(503));
        given().when().get(BASE + "/parts/catalogue", STORE_ID)
                .then().statusCode(503).header("Retry-After", equalTo("30"));
    }

    @Test
    void layoutAndBeaconsAreServedWhileTheCatalogueFails() {
        BuiltPart layout = new BuiltPart("layout", "{}".getBytes(), CanonicalJson.sha256Hex("{}".getBytes()), null, false, 0);
        when(service.part(STORE_ID, "layout")).thenReturn(layout);
        when(service.part(STORE_ID, "beacons")).thenReturn(beacons());
        when(service.part(STORE_ID, "catalogue")).thenThrow(new CatalogueUnavailableException("down", null));

        given().when().get(BASE + "/parts/layout", STORE_ID).then().statusCode(200);
        given().when().get(BASE + "/parts/beacons", STORE_ID).then().statusCode(200);
        given().when().get(BASE + "/parts/catalogue", STORE_ID).then().statusCode(503);
    }

    @Test
    void anonymousRequestIsAllowed() {
        stubManifest();
        given().when().get(BASE + "/manifest", STORE_ID).then().statusCode(200);
    }

    @Test
    void writeMethodsAre405() {
        stubManifest();
        given().contentType("application/json").body("{}").when().post(BASE + "/manifest", STORE_ID).then().statusCode(405);
        given().contentType("application/json").body("{}").when().put(BASE + "/manifest", STORE_ID).then().statusCode(405);
        given().contentType("application/json").body("{}").when().post(BASE + "/parts/layout", STORE_ID).then().statusCode(405);
    }
}
