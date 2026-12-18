package at.htl.resource.admin;

import at.htl.admin.catalogimport.ApplyRequest;
import at.htl.admin.catalogimport.CatalogImportService;
import at.htl.admin.catalogimport.ImportException;
import at.htl.admin.catalogimport.ImportOptions;
import at.htl.admin.catalogimport.ImportSession;
import at.htl.admin.catalogimport.ImportSessionStore;
import at.htl.admin.catalogimport.ImportSummary;
import at.htl.admin.catalogimport.SessionStatus;
import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.ErrorLogService;
import at.htl.service.CatalogStoreResolver;
import at.htl.service.CatalogStoreResolver.CatalogStoreException;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.OpenSearchService;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import io.restassured.response.ValidatableResponse;
import jakarta.ws.rs.ForbiddenException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.io.IOException;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.endsWith;
import static org.hamcrest.Matchers.equalTo;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** HTTP contract of the import-session endpoints: status codes, roles, scope, error text. */
@QuarkusTest
class CatalogImportSessionResourceTest {

    private static final UUID STORE_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-000000000001");
    private static final ResolvedStore STORE = new ResolvedStore(STORE_ID, "SPAR-Leonding-001");
    private static final String BASE = "/api/stores/" + STORE_ID + "/catalog/import-sessions";
    private static final String BODY = "{\"fileName\":\"a.csv\",\"rows\":[{\"line\":2,\"id\":\"101\",\"name\":\"Milch\",\"price\":1.19,\"layoutCode\":\"520/1/1/1\"}]}";

    @InjectMock CatalogImportService service;
    @InjectMock AdminAccessService access;
    @InjectMock CatalogStoreResolver storeResolver;
    @InjectMock ErrorLogService errorLogService;
    @InjectMock OpenSearchService openSearchService;

    @BeforeEach
    void stubStore() {
        when(storeResolver.require(STORE_ID.toString(), null)).thenReturn(STORE);
    }

    private static ImportSession session(SessionStatus status) {
        ImportSession s = new ImportSession();
        s.id = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000c1");
        s.storeId = STORE_ID;
        s.storeCode = STORE.storeCode();
        s.status = status;
        s.options = ImportOptions.NONE;
        s.summary = new ImportSummary(1, 1, 0, 0, 0, 0, Map.of(), ImportSummary.FACH_REIHE_FORMAT_ONLY);
        s.createdAt = Instant.parse("2026-12-05T10:00:00Z");
        s.updatedAt = s.createdAt;
        s.expiresAt = s.createdAt.plusSeconds(86400);
        return s;
    }

    private ValidatableResponse post(String path, String body) {
        return given().contentType("application/json").body(body).when().post(path).then();
    }

    @Test
    void anonymousIs401() {
        given().contentType("application/json").body(BODY).when().post(BASE).then().statusCode(401);
    }

    @Test
    @TestSecurity(user = "viewer", roles = "viewer")
    void otherRoleIs403() {
        post(BASE, BODY).statusCode(403);
        verify(service, never()).create(any(), any(), any(), any());
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void foreignStoreIs403() {
        doThrow(new ForbiddenException("Kein Zugriff")).when(access).requireStoreAccess(STORE_ID);
        post(BASE, BODY).statusCode(403);
        verify(service, never()).create(any(), any(), any(), any());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void createAnswers201WithLocation() {
        when(service.create(eq(STORE), any(), isNull(), any()))
                .thenReturn(new CatalogImportService.Outcome(session(SessionStatus.OPEN), false));
        post(BASE, BODY).statusCode(201)
                .header("Location", endsWith(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1"))
                .body("status", equalTo("OPEN"), "summary.new", equalTo(1));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void publicCreateDropsTheInternalBelegplanOptions() {
        when(service.create(eq(STORE), any(), isNull(), any()))
                .thenReturn(new CatalogImportService.Outcome(session(SessionStatus.OPEN), false));
        post(BASE, "{\"fileName\":\"a.csv\",\"options\":{\"removeMissing\":true,\"missingScope\":[\"310/2\"],"
                + "\"removeMissingBlockedReason\":\"X\"},\"rows\":[{\"line\":2,\"id\":\"101\",\"name\":\"Milch\","
                + "\"price\":1.19,\"layoutCode\":\"520/1/1/1\"}]}").statusCode(201);
        ArgumentCaptor<CatalogImportService.CreateRequest> captor = ArgumentCaptor.forClass(CatalogImportService.CreateRequest.class);
        verify(service).create(eq(STORE), captor.capture(), isNull(), any());
        ImportOptions options = captor.getValue().options();
        org.junit.jupiter.api.Assertions.assertTrue(options.removeMissingOrDefault());
        org.junit.jupiter.api.Assertions.assertNull(options.missingScope());
        org.junit.jupiter.api.Assertions.assertNull(options.removeMissingBlockedReason());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void createReplayAnswers200WithHeader() {
        when(service.create(eq(STORE), any(), eq("key-1"), any()))
                .thenReturn(new CatalogImportService.Outcome(session(SessionStatus.OPEN), true));
        given().contentType("application/json").header("Idempotency-Key", "key-1").body(BODY)
                .when().post(BASE).then().statusCode(200).header("Idempotent-Replay", "true");
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void invalidIdempotencyKeyIs400() {
        given().contentType("application/json").header("Idempotency-Key", "bad key!").body(BODY)
                .when().post(BASE).then().statusCode(400);
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void noActiveLayoutIs409WithCodePrefix() {
        when(service.create(any(), any(), any(), any()))
                .thenThrow(ImportException.conflict("NO_ACTIVE_LAYOUT", "Der Markt hat kein aktives Layout."));
        post(BASE, BODY).statusCode(409).body("error", containsString("NO_ACTIVE_LAYOUT: "));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void catalogTooLargeIs422() {
        when(service.create(any(), any(), any(), any()))
                .thenThrow(ImportException.unprocessable("CATALOG_TOO_LARGE", "Mehr als 10000 Produkte."));
        post(BASE, BODY).statusCode(422).body("error", containsString("CATALOG_TOO_LARGE: "));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void emptyRowsIs400() {
        when(service.create(any(), any(), any(), any()))
                .thenThrow(ImportException.badRequest("ROWS_MISSING", "Keine Zeilen übergeben."));
        post(BASE, "{\"rows\":[]}").statusCode(400).body("error", containsString("ROWS_MISSING"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void unknownStoreIs400() {
        when(storeResolver.require(STORE_ID.toString(), null)).thenThrow(new CatalogStoreException("Unbekannter Markt."));
        post(BASE, BODY).statusCode(400);
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void applyStartsAsynchronouslyWith202() {
        when(service.apply(eq(STORE), any(), any(ApplyRequest.class), any()))
                .thenReturn(new CatalogImportService.Outcome(session(SessionStatus.APPLYING), false));
        post(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1/apply",
                "{\"removeMissing\":false,\"skipRejected\":false,\"confirmChanged\":0,\"confirmRemoved\":0}")
                .statusCode(202)
                .header("Location", endsWith(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1"))
                .body("status", equalTo("APPLYING"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void applyIs409AndWritesNothingWhileLegacyDocumentsExist() throws IOException {
        when(openSearchService.countLegacyProducts()).thenReturn(153L);
        post(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1/apply", "{}")
                .statusCode(409)
                .body("error", equalTo("Legacy products without storeCode still exist (153). "
                        + "Run the catalog migration (docs/pilot-readiness/operations/CATALOG_MIGRATION.md) "
                        + "before writing store-scoped products."));
        verify(service, never()).apply(any(), any(), any(), any());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void applyIsRejectedWhenLegacyDocumentsCannotBeCounted() throws IOException {
        when(openSearchService.countLegacyProducts()).thenThrow(new IOException("down"));
        post(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1/apply", "{}").statusCode(500);
        verify(service, never()).apply(any(), any(), any(), any());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void previewIsNotBlockedByLegacyDocuments() throws IOException {
        when(openSearchService.countLegacyProducts()).thenReturn(153L);
        when(service.create(any(), any(), any(), any()))
                .thenReturn(new CatalogImportService.Outcome(session(SessionStatus.OPEN), false));
        post(BASE, BODY).statusCode(201);
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void applyOfAppliedSessionReplays200() {
        when(service.apply(eq(STORE), any(), any(ApplyRequest.class), any()))
                .thenReturn(new CatalogImportService.Outcome(session(SessionStatus.APPLIED), true));
        post(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1/apply", "{}")
                .statusCode(200).header("Idempotent-Replay", "true");
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void staleSessionIs409() {
        when(service.apply(any(), any(), any(), any()))
                .thenThrow(ImportException.conflict("SESSION_STALE", "Neue Vorschau erstellen."));
        post(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1/apply", "{}")
                .statusCode(409).body("error", containsString("SESSION_STALE: "));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void rowsAreFilteredAndPaged() {
        when(service.rows(eq(STORE_ID), any(), eq(at.htl.admin.catalogimport.ImportAction.CHANGED), isNull(), eq(1), eq(200)))
                .thenReturn(new ImportSessionStore.RowPage(List.of(), 0));
        given().queryParam("action", "changed").queryParam("page", 1).queryParam("size", 5000)
                .when().get(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1/rows")
                .then().statusCode(200).body("size", equalTo(200), "total", equalTo(0));
        given().queryParam("action", "bogus").when().get(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1/rows")
                .then().statusCode(400);
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void rollbackAndDiscard() {
        ImportSession rolledBack = session(SessionStatus.ROLLED_BACK);
        when(service.rollback(eq(STORE), any(), any())).thenReturn(rolledBack);
        post(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1/rollback", "{}")
                .statusCode(200).body("status", equalTo("ROLLED_BACK"));
        given().when().delete(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1").then().statusCode(204);
        doThrow(ImportException.conflict("SESSION_NOT_OPEN", "Nur offene Sitzungen")).when(service).discard(any(), any(), any());
        given().when().delete(BASE + "/6f1c2a5e-0000-4000-8000-0000000000c1").then().statusCode(409);
    }

    @io.quarkus.test.common.http.TestHTTPResource
    java.net.URL baseUrl;

    private java.net.http.HttpResponse<String> postChunked(long bytes) throws Exception {
        java.io.InputStream body = new java.io.InputStream() {
            long left = bytes;
            @Override public int read() { return left-- > 0 ? ' ' : -1; }
            @Override public int read(byte[] b, int off, int len) {
                if (left <= 0) return -1;
                int n = (int) Math.min(len, left);
                java.util.Arrays.fill(b, off, off + n, (byte) ' ');
                left -= n;
                return n;
            }
        };
        // no Content-Length: the publisher has unknown length, so the request is sent chunked
        var request = java.net.http.HttpRequest.newBuilder(java.net.URI.create(baseUrl + BASE.substring(1)))
                .header("Content-Type", "application/json")
                .POST(java.net.http.HttpRequest.BodyPublishers.ofInputStream(() -> body)).build();
        return java.net.http.HttpClient.newHttpClient().send(request, java.net.http.HttpResponse.BodyHandlers.ofString());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void chunkedBodyOver8MiBIs413AndNeverReachesTheService() throws Exception {
        var response = postChunked(9L * 1024 * 1024);
        org.junit.jupiter.api.Assertions.assertEquals(413, response.statusCode(), response.body());
        org.junit.jupiter.api.Assertions.assertTrue(response.body().contains("PAYLOAD_TOO_LARGE"), response.body());
        verify(service, never()).create(any(), any(), any(), any());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void chunkedBodyUnderTheLimitIsAccepted() throws Exception {
        when(service.create(any(), any(), any(), any()))
                .thenReturn(new CatalogImportService.Outcome(session(SessionStatus.OPEN), false));
        var request = java.net.http.HttpRequest.newBuilder(java.net.URI.create(baseUrl + BASE.substring(1)))
                .header("Content-Type", "application/json")
                .POST(java.net.http.HttpRequest.BodyPublishers.ofInputStream(() -> new java.io.ByteArrayInputStream(BODY.getBytes()))).build();
        var response = java.net.http.HttpClient.newHttpClient().send(request, java.net.http.HttpResponse.BodyHandlers.ofString());
        org.junit.jupiter.api.Assertions.assertEquals(201, response.statusCode(), response.body());
    }

    private static final String SID = "6f1c2a5e-0000-4000-8000-0000000000c1";

    /** Every endpoint: anonymous 401, foreign-store manager 403 and the service is never reached. */
    private void eachEndpoint(java.util.function.BiConsumer<String, io.restassured.specification.RequestSpecification> check) {
        check.accept("GET " + BASE, given());
        check.accept("GET " + BASE + "/" + SID, given());
        check.accept("GET " + BASE + "/" + SID + "/rows", given());
        check.accept("POST " + BASE + "/" + SID + "/apply", given().contentType("application/json").body("{}"));
        check.accept("POST " + BASE + "/" + SID + "/rollback", given().contentType("application/json").body("{}"));
        check.accept("DELETE " + BASE + "/" + SID, given());
    }

    private static io.restassured.response.Response send(String call, io.restassured.specification.RequestSpecification spec) {
        String[] parts = call.split(" ", 2);
        return spec.when().request(parts[0], parts[1]);
    }

    @Test
    void everyEndpointRejectsAnonymousWith401() {
        eachEndpoint((call, spec) -> send(call, spec).then().statusCode(401));
        verify(service, never()).get(any(), any());
        verify(service, never()).apply(any(), any(), any(), any());
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void everyEndpointRejectsAForeignStoreWith403() {
        doThrow(new ForbiddenException("Kein Zugriff")).when(access).requireStoreAccess(STORE_ID);
        eachEndpoint((call, spec) -> send(call, spec).then().statusCode(403));
        verify(service, never()).list(any());
        verify(service, never()).get(any(), any());
        verify(service, never()).rows(any(), any(), any(), any(), anyInt(), anyInt());
        verify(service, never()).apply(any(), any(), any(), any());
        verify(service, never()).rollback(any(), any(), any());
        verify(service, never()).discard(any(), any(), any());
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void accessIsCheckedBeforeTheStoreIsLooked_up() {
        doThrow(new ForbiddenException("Kein Zugriff")).when(access).requireStoreAccess(STORE_ID);
        when(storeResolver.require(STORE_ID.toString(), null)).thenThrow(new CatalogStoreException("Unbekannter Markt."));
        send("GET " + BASE, given()).then().statusCode(403);
    }
}
