package at.htl.resource.admin;

import at.htl.admin.catalogimport.CatalogImportService;
import at.htl.admin.catalogimport.ImportException;
import at.htl.admin.catalogimport.ImportOptions;
import at.htl.admin.catalogimport.ImportSession;
import at.htl.admin.catalogimport.ImportSummary;
import at.htl.admin.catalogimport.SessionStatus;
import at.htl.admin.catalogimport.belegplan.BelegplanImportService;
import at.htl.admin.catalogimport.belegplan.BelegplanRejectedException;
import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.ErrorLogService;
import at.htl.service.CatalogStoreResolver;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.PdfImportService.HeaderInfo;
import at.htl.service.PdfImportService.IgnoredLine;
import at.htl.service.PdfImportService.ParseReport;
import at.htl.service.PdfInputException;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import jakarta.ws.rs.ForbiddenException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;
import java.util.Map;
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

/** HTTP contract of the Belegplan import endpoints: status codes, roles, scope, error bodies. */
@QuarkusTest
class BelegplanImportResourceTest {

    private static final UUID STORE_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-000000000001");
    private static final UUID SESSION_ID = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000c1");
    private static final ResolvedStore STORE = new ResolvedStore(STORE_ID, "SPAR-Leonding-001");
    private static final String URL = "/api/stores/" + STORE_ID + "/catalog/import-sessions/belegplan";
    private static final byte[] PDF = "%PDF-1.4 synthetic".getBytes();
    private static final ParseReport REPORT = new ParseReport(1, 5, 2, List.of(new HeaderInfo(310, 2, 1, 2)), 1,
            List.of(new IgnoredLine(1, 4, "B2-P1 3 Testprodukt 3")), 0, List.of(), 0, List.of());

    @InjectMock BelegplanImportService service;
    @InjectMock CatalogImportService sessions;
    @InjectMock AdminAccessService access;
    @InjectMock CatalogStoreResolver storeResolver;
    @InjectMock ErrorLogService errorLogService;

    @BeforeEach
    void stubStore() {
        when(storeResolver.require(STORE_ID.toString(), null)).thenReturn(STORE);
    }

    private static ImportSession session() {
        ImportSession s = new ImportSession();
        s.id = SESSION_ID;
        s.storeId = STORE_ID;
        s.storeCode = STORE.storeCode();
        s.status = SessionStatus.OPEN;
        s.options = new ImportOptions(false, false, List.of("310/2"), "BELEGPLAN_UNPARSED_LINES");
        s.summary = new ImportSummary(2, 1, 0, 1, 0, 0, Map.of(), ImportSummary.FACH_REIHE_FORMAT_ONLY);
        s.createdAt = Instant.parse("2026-12-05T10:00:00Z");
        s.updatedAt = s.createdAt;
        s.expiresAt = s.createdAt.plusSeconds(86400);
        return s;
    }

    private static io.restassured.specification.RequestSpecification upload() {
        return given().multiPart("file", "belegplan.pdf", PDF, "application/pdf");
    }

    @Test
    void anonymousIs401() {
        upload().post(URL).then().statusCode(401);
    }

    @Test
    @TestSecurity(user = "viewer", roles = "viewer")
    void otherRoleIs403() {
        upload().post(URL).then().statusCode(403);
        verify(service, never()).create(any(), any(), any(), any(), any());
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void foreignStoreIs403() {
        doThrow(new ForbiddenException("Kein Zugriff")).when(access).requireStoreAccess(STORE_ID);
        upload().post(URL).then().statusCode(403);
        verify(service, never()).create(any(), any(), any(), any(), any());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void createAnswers201WithSessionAndReport() {
        when(service.create(eq(STORE), eq("belegplan.pdf"), any(), any(), any()))
                .thenReturn(new BelegplanImportService.Result(session(), REPORT, false));
        upload().multiPart("prices", "preise.csv", "17;2,49".getBytes(), "text/csv").post(URL).then().statusCode(201)
                .header("Location", endsWith("/catalog/import-sessions/" + SESSION_ID))
                .body("session.status", equalTo("OPEN"), "session.summary.unchanged", equalTo(1),
                        "session.options.removeMissingBlockedReason", equalTo("BELEGPLAN_UNPARSED_LINES"),
                        "report.itemLines", equalTo(2), "report.unparsedItemLines", equalTo(1),
                        "report.ignored[0].line", equalTo(4), "report.headers[0].category", equalTo(310));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void replayAnswers200WithHeader() {
        when(service.create(eq(STORE), any(), any(), any(), any()))
                .thenReturn(new BelegplanImportService.Result(session(), REPORT, true));
        upload().post(URL).then().statusCode(200).header("Idempotent-Replay", "true").body("report.pages", equalTo(1));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void missingFileIs400() {
        given().multiPart("unrelated", "x").post(URL).then().statusCode(400).body("error", equalTo("Keine Datei hochgeladen"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void oversizedPdfIs400WithTheLimitText() {
        when(service.create(any(), any(), any(), any(), any())).thenThrow(new PdfInputException("PDF-Datei ist zu gross (maximal 10 MB)."));
        upload().post(URL).then().statusCode(400).body("error", containsString("maximal 10 MB"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void unreadablePdfIs422() {
        when(service.create(any(), any(), any(), any(), any())).thenThrow(ImportException.unprocessable("PDF_UNREADABLE", "Die Datei ist kein lesbares PDF."));
        upload().post(URL).then().statusCode(422).body("error", containsString("PDF_UNREADABLE:"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void tooComplexPdfIs422() {
        when(service.create(any(), any(), any(), any(), any())).thenThrow(ImportException.unprocessable("PDF_TOO_COMPLEX", "Das PDF ist zu aufwendig."));
        upload().post(URL).then().statusCode(422).body("error", containsString("PDF_TOO_COMPLEX:"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void imageOnlyPdfIs422() {
        when(service.create(any(), any(), any(), any(), any())).thenThrow(new BelegplanRejectedException("PDF_NO_TEXT_LAYER",
                "Das PDF enthält keinen Text (vermutlich ein Scan). OCR wird nicht unterstützt.", new ParseReport(1, 0, 0,
                List.of(), 0, List.of(), 0, List.of(), 0, List.of())));
        upload().post(URL).then().statusCode(422).body("error", containsString("PDF_NO_TEXT_LAYER: "), "error", containsString("OCR"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void noItemsIs422AndCarriesTheReport() {
        when(service.create(any(), any(), any(), any(), any())).thenThrow(new BelegplanRejectedException("BELEGPLAN_NO_ITEMS",
                "keine Artikelzeile", new ParseReport(1, 7, 0, List.of(), 0, List.of(), 0, List.of(), 0, List.of())));
        upload().post(URL).then().statusCode(422).body("error", containsString("BELEGPLAN_NO_ITEMS:"),
                "report.textLines", equalTo(7), "status", equalTo(422));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void tooManyRowsIs422() {
        when(service.create(any(), any(), any(), any(), any())).thenThrow(new BelegplanRejectedException("TOO_MANY_ROWS",
                "Maximal 10000 Artikel pro Import.", REPORT));
        upload().post(URL).then().statusCode(422).body("error", containsString("TOO_MANY_ROWS:"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void reportEndpointAnswers200() {
        when(sessions.get(STORE_ID, SESSION_ID)).thenReturn(session());
        when(service.report(SESSION_ID)).thenReturn(REPORT);
        given().get("/api/stores/" + STORE_ID + "/catalog/import-sessions/" + SESSION_ID + "/belegplan-report")
                .then().statusCode(200).body("itemLines", equalTo(2), "ignored[0].text", equalTo("B2-P1 3 Testprodukt 3"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void reportOfCsvSessionIs404() {
        when(sessions.get(STORE_ID, SESSION_ID)).thenReturn(session());
        when(service.report(SESSION_ID)).thenThrow(new ImportException(404, "BELEGPLAN_REPORT_NOT_FOUND", "Kein Bericht."));
        given().get("/api/stores/" + STORE_ID + "/catalog/import-sessions/" + SESSION_ID + "/belegplan-report")
                .then().statusCode(404).body("error", containsString("BELEGPLAN_REPORT_NOT_FOUND"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void reportOfForeignSessionIs404() {
        when(sessions.get(STORE_ID, SESSION_ID)).thenThrow(new ImportException(404, "SESSION_NOT_FOUND", "Import-Sitzung nicht gefunden."));
        given().get("/api/stores/" + STORE_ID + "/catalog/import-sessions/" + SESSION_ID + "/belegplan-report")
                .then().statusCode(404);
        verify(service, never()).report(any());
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void reportOfForeignStoreIs403() {
        doThrow(new ForbiddenException("Kein Zugriff")).when(access).requireStoreAccess(STORE_ID);
        given().get("/api/stores/" + STORE_ID + "/catalog/import-sessions/" + SESSION_ID + "/belegplan-report")
                .then().statusCode(403);
    }
}
