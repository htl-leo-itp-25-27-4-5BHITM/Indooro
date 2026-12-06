package at.htl.service;

import at.htl.model.Product;
import org.apache.pdfbox.pdmodel.common.PDRectangle;
import org.apache.pdfbox.pdmodel.font.PDType1Font;
import org.apache.pdfbox.pdmodel.font.Standard14Fonts;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.io.IOException;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Column geometry of the exported product list (OpenSpec change fix-pdf-export-long-product-ids):
 * the id column must hold the longest Integer and leave a gap to the name column.
 */
class PdfExportServiceIdColumnTest {

    private static final float MIN_ID_GAP = 5f;

    private final PdfExportService exportService = new PdfExportService();

    private static float width(Standard14Fonts.FontName font, String text, float size) throws IOException {
        return new PDType1Font(font).getStringWidth(text) / 1000f * size;
    }

    private List<String> exportedLines(Product product) throws IOException {
        String text = exportService.extractText(exportService.generatePdf(List.of(product)));
        return text.lines().map(String::strip).toList();
    }

    @ParameterizedTest(name = "id {0} is exported next to its name")
    @ValueSource(ints = {9_999_999, 10_000_000, 123_456_789, 2_147_483_647})
    void idsOfSevenToTenDigitsStaySeparateFromTheName(int id) throws IOException {
        List<String> lines = exportedLines(new Product(id, "Milch", null, "310/1/1/1"));
        String expected = "B1-P1 " + id + " Milch 310/1/1/1";
        assertTrue(lines.contains(expected), "expected line '" + expected + "' in " + lines);
    }

    @Test
    void reportedCounterexampleKeepsIdAndName() throws IOException {
        List<String> lines = exportedLines(new Product(10_000_000, "a", null, "1/1/1/1"));
        assertTrue(lines.contains("B1-P1 10000000 a 1/1/1/1"), "extracted lines " + lines);
    }

    @Test
    void idColumnLeavesAGapForTheLongestInteger() throws IOException {
        float idWidth = width(Standard14Fonts.FontName.HELVETICA, "2147483647", 9);
        float distance = PdfExportService.COL_NAME - PdfExportService.COL_ID;
        assertTrue(distance >= idWidth + MIN_ID_GAP, "COL_NAME - COL_ID = " + distance + " pt, widest id needs "
                + idWidth + " pt + " + MIN_ID_GAP + " pt gap");
    }

    @Test
    void widestImportableLayoutCodeEndsOnThePage() throws IOException {
        // same geometry as PdfExportService.createPageForMeter on A4 landscape
        float pageWidth = new PDRectangle(PDRectangle.A4.getHeight(), PDRectangle.A4.getWidth()).getWidth();
        float margin = 40;
        float spacing = 40;
        float listX = margin + (pageWidth - 2 * margin - spacing) * 0.55f + spacing;
        float codeWidth = width(Standard14Fonts.FontName.COURIER, "999999999/999/50/50", 9);
        float end = listX + PdfExportService.COL_CODE + codeWidth;
        assertTrue(end <= pageWidth, "code column ends at " + end + " pt, page is " + pageWidth + " pt");
    }
}
