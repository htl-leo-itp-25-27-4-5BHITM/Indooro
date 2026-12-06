package at.htl.resource;

import at.htl.admin.service.AdminAccessService;
import at.htl.service.PdfBudgetExceededException;
import at.htl.service.PdfImportService;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.security.TestSecurity;
import org.junit.jupiter.api.Test;

import java.io.File;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.startsWith;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

@QuarkusTest
@TestSecurity(user = "admin", roles = "admin")
class PdfBudgetResourceTest {

    @InjectMock
    AdminAccessService adminAccessService;

    @InjectMock
    PdfImportService pdfImportService;

    @Test
    void budgetViolationOnTheLegacyEndpointIs422() throws Exception {
        when(pdfImportService.parsePdf(any(File.class)))
                .thenThrow(new PdfBudgetExceededException(PdfBudgetExceededException.Reason.TEXT));

        given().multiPart("file", "x.pdf", new byte[]{'%', 'P', 'D', 'F'}, "application/pdf")
                .post("/api/convert/pdf-to-json")
                .then()
                .statusCode(422)
                .body("error", startsWith("PDF_TOO_COMPLEX:"));
    }
}
