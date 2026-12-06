package at.htl.service;

import at.htl.service.PdfImportService.BelegplanItem;
import at.htl.service.PdfImportService.BelegplanParseResult;
import at.htl.service.PdfImportService.ParseReport;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.encryption.AccessPermission;
import org.apache.pdfbox.pdmodel.encryption.StandardProtectionPolicy;
import org.junit.jupiter.api.Test;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PdfImportServiceDetailedTest {

    private final PdfImportService service = new PdfImportService();

    @Test
    void exportedPdfIsParsedWithHeadersPerPage() throws Exception {
        BelegplanParseResult result = service.parseDetailed(BelegplanFixtures.synthetic(40));
        ParseReport report = result.report();

        assertEquals(40, result.items().size());
        assertEquals(40, report.itemLines());
        assertEquals(2, report.pages());
        assertEquals(2, report.headers().size());
        assertEquals(new PdfImportService.HeaderInfo(310, 2, 1, 20), report.headers().get(0));
        assertEquals(new PdfImportService.HeaderInfo(530, 1, 2, 20), report.headers().get(1));
        assertEquals(0, report.unparsedItemLines());
        assertEquals(0, report.itemsOutsideHeader());
        assertEquals(0, report.inconsistentItems());
        assertTrue(report.duplicateLayoutCodes().isEmpty());
        assertTrue(result.items().stream().allMatch(i -> i.issueCode() == null));
    }

    @Test
    void duplicateLayoutCodesAreKeptAndListed() throws Exception {
        byte[] pdf = BelegplanFixtures.fromText(
                "BELEGPLAN: KATEGORIE 310 - METER 2",
                "B1-P2 7 Testprodukt 7 310/2/1/2",
                "B1-P2 8 Testprodukt 8 310/2/1/2");

        BelegplanParseResult result = service.parseDetailed(pdf);

        assertEquals(2, result.items().size());
        assertEquals(List.of(new PdfImportService.DuplicateLayout("310/2/1/2", 2)), result.report().duplicateLayoutCodes());
        // the old endpoint still keeps only the first item per layout code
        assertEquals(1, service.importFromPdf(pdf).size());
    }

    @Test
    void parseExtractedTextStillDeduplicates() {
        String text = "BELEGPLAN: KATEGORIE 310 - METER 2\nB1-P2 7 A 310/2/1/2\nB1-P2 8 B 310/2/1/2\n";
        assertEquals(1, service.parseExtractedText(text).size());
    }

    @Test
    void damagedLineIsCountedWithPageLineAndText() throws Exception {
        BelegplanParseResult result = service.parseDetailed(BelegplanFixtures.fromText(BelegplanFixtures.damagedLines()));
        ParseReport report = result.report();

        assertEquals(1, report.unparsedItemLines());
        assertEquals(1, report.ignored().size());
        assertEquals(1, report.ignored().get(0).page());
        assertEquals(4, report.ignored().get(0).line());
        assertEquals("B2-P1 3 Testprodukt 3", report.ignored().get(0).text());
        assertEquals(4, result.items().size());
    }

    @Test
    void ignoredTextIsCutAndListIsCapped() throws Exception {
        List<String> lines = new ArrayList<>();
        lines.add("BELEGPLAN: KATEGORIE 310 - METER 2");
        for (int i = 0; i < 210; i++) {
            lines.add("B1-P" + (i % 90 + 1) + " " + "x".repeat(100));
        }
        ParseReport report = service.parseDetailed(BelegplanFixtures.fromText(lines.toArray(String[]::new))).report();

        assertEquals(210, report.unparsedItemLines());
        assertEquals(200, report.ignored().size());
        assertTrue(report.ignored().stream().allMatch(l -> l.text().length() <= 80));
        assertEquals(80, report.ignored().get(0).text().length());
    }

    @Test
    void itemOutsideAnyHeaderIsFlagged() throws Exception {
        BelegplanParseResult result = service.parseDetailed(BelegplanFixtures.fromText(
                "B1-P1 1 Testprodukt 1 310/2/1/1",
                "BELEGPLAN: KATEGORIE 310 - METER 2",
                "B1-P2 2 Testprodukt 2 310/2/1/2"));

        assertEquals(1, result.report().itemsOutsideHeader());
        BelegplanItem first = result.items().get(0);
        assertEquals("BELEGPLAN_NO_HEADER", first.issueCode());
        assertNull(first.headerCategory());
        assertNull(result.items().get(1).issueCode());
    }

    @Test
    void headerMismatchNamesBothValues() throws Exception {
        BelegplanParseResult result = service.parseDetailed(BelegplanFixtures.fromText(
                "BELEGPLAN: KATEGORIE 310 - METER 2",
                "B1-P2 17 Testprodukt 17 310/3/1/2"));

        BelegplanItem item = result.items().get(0);
        assertEquals("BELEGPLAN_HEADER_MISMATCH", item.issueCode());
        assertTrue(item.issueText().contains("310/2"));
        assertTrue(item.issueText().contains("310/3"));
        assertEquals(1, result.report().inconsistentItems());
    }

    @Test
    void positionMarkerMismatch() throws Exception {
        BelegplanParseResult result = service.parseDetailed(BelegplanFixtures.fromText(
                "BELEGPLAN: KATEGORIE 310 - METER 2",
                "B2-P1 17 Testprodukt 17 310/2/1/1"));

        assertEquals("BELEGPLAN_POS_MISMATCH", result.items().get(0).issueCode());
        assertEquals(1, result.report().inconsistentItems());
    }

    @Test
    void headerNumbersAreComparedAsIntegers() throws Exception {
        BelegplanParseResult result = service.parseDetailed(BelegplanFixtures.fromText(
                "BELEGPLAN: KATEGORIE 0310 - METER 02",
                "B1-P2 17 Testprodukt 17 310/2/1/2"));

        assertNull(result.items().get(0).issueCode());
    }

    @Test
    void imageOnlyPdfHasNoText() throws Exception {
        ParseReport report = service.parseDetailed(BelegplanFixtures.imageOnly()).report();

        assertEquals(1, report.pages());
        assertEquals(0, report.textLines());
        assertEquals(0, report.itemLines());
    }

    @Test
    void textWithoutItemsHasZeroItemLines() throws Exception {
        ParseReport report = service.parseDetailed(BelegplanFixtures.fromText("ALT NEU", "310/2/1/1 310/2/1/2")).report();

        assertEquals(0, report.itemLines());
        assertTrue(report.textLines() > 0);
    }

    @Test
    void garbageAndEmptyBytesAreUnreadable() {
        assertThrows(PdfImportService.PdfUnreadableException.class,
                () -> service.parseDetailed("kein pdf".getBytes(StandardCharsets.UTF_8)));
        assertThrows(PdfImportService.PdfUnreadableException.class, () -> service.parseDetailed(new byte[0]));
    }

    @Test
    void encryptedPdfIsUnreadable() throws Exception {
        byte[] encrypted;
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            doc.addPage(new PDPage());
            StandardProtectionPolicy policy = new StandardProtectionPolicy("owner-secret", "", new AccessPermission());
            policy.setEncryptionKeyLength(128);
            doc.protect(policy);
            doc.save(out);
            encrypted = out.toByteArray();
        }
        assertThrows(PdfImportService.PdfUnreadableException.class, () -> service.parseDetailed(encrypted));
    }

    @Test
    void sizeAndPageLimitsAreInputErrors() throws IOException {
        assertThrows(PdfInputException.class, () -> service.parseDetailed(new byte[10 * 1024 * 1024 + 1]));
        byte[] pdf;
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            for (int i = 0; i < 51; i++) {
                doc.addPage(new PDPage());
            }
            doc.save(out);
            pdf = out.toByteArray();
        }
        byte[] bytes = pdf;
        assertThrows(PdfInputException.class, () -> service.parseDetailed(bytes));
    }

    @Test
    void checkedInFixturesBehaveAsDocumented() throws Exception {
        Path dir = Path.of("src", "test", "resources", "belegplan");
        ParseReport damaged = service.parseDetailed(Files.readAllBytes(dir.resolve("damaged-lines.pdf"))).report();
        assertEquals(1, damaged.unparsedItemLines());
        assertEquals(1, damaged.duplicateLayoutCodes().size());
        assertEquals(0, service.parseDetailed(Files.readAllBytes(dir.resolve("image-only.pdf"))).report().textLines());
    }
}
