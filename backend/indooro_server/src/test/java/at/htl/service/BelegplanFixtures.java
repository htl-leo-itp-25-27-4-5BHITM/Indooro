package at.htl.service;

import at.htl.model.Product;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.common.PDRectangle;
import org.apache.pdfbox.pdmodel.font.PDType1Font;
import org.apache.pdfbox.pdmodel.font.Standard14Fonts;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

/**
 * Builds synthetic Belegplan PDFs for tests. Nothing here is a retailer document: the products are "Testprodukt n" and
 * the text lines are drawn with PDFBox (or produced by {@link PdfExportService} from those products).
 */
public final class BelegplanFixtures {

    public static final int LINES_PER_PAGE = 40;

    private BelegplanFixtures() {
    }

    /** {@code n} products with ids 1..n: the first half in category 310 meter 2, the rest in 530 meter 1. */
    public static List<Product> products(int n) {
        List<Product> products = new ArrayList<>();
        int firstHalf = (n + 1) / 2;
        for (int i = 0; i < n; i++) {
            boolean first = i < firstHalf;
            int index = first ? i : i - firstHalf;
            int level = index % 4 + 1;
            int position = index / 4 + 1;
            String code = (first ? "310/2/" : "530/1/") + level + "/" + position;
            products.add(new Product(i + 1, "Testprodukt " + (i + 1), null, code));
        }
        return products;
    }

    /** A PDF exported by the real export service from {@link #products(int)}. */
    public static byte[] synthetic(int n) throws IOException {
        return new PdfExportService().generatePdf(products(n));
    }

    /** One text line per argument, drawn top to bottom; more than {@link #LINES_PER_PAGE} lines start a new page. */
    public static byte[] fromText(String... lines) throws IOException {
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            int index = 0;
            do {
                PDPage page = new PDPage(new PDRectangle(PDRectangle.A4.getHeight(), PDRectangle.A4.getWidth()));
                doc.addPage(page);
                try (PDPageContentStream content = new PDPageContentStream(doc, page)) {
                    float y = 560;
                    for (int i = 0; i < LINES_PER_PAGE && index < lines.length; i++, index++) {
                        content.beginText();
                        content.setFont(new PDType1Font(Standard14Fonts.FontName.HELVETICA), 9);
                        content.newLineAtOffset(40, y);
                        content.showText(lines[index]);
                        content.endText();
                        y -= 12;
                    }
                }
            } while (index < lines.length);
            doc.save(out);
            return out.toByteArray();
        }
    }

    /** One page with a drawn rectangle and no text. */
    public static byte[] imageOnly() throws IOException {
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            PDPage page = new PDPage(PDRectangle.A4);
            doc.addPage(page);
            try (PDPageContentStream content = new PDPageContentStream(doc, page)) {
                content.addRect(100, 100, 300, 200);
                content.stroke();
            }
            doc.save(out);
            return out.toByteArray();
        }
    }

    /** Lines of a damaged Belegplan: one cut line, one POS mismatch, one duplicate layout code. */
    public static String[] damagedLines() {
        return new String[]{
                "BELEGPLAN: KATEGORIE 310 - METER 2",
                "B1-P1 1 Testprodukt 1 310/2/1/1",
                "B1-P2 2 Testprodukt 2 310/2/1/2",
                "B2-P1 3 Testprodukt 3",
                "B1-P3 4 Testprodukt 4 310/2/1/3",
                "B2-P2 5 Testprodukt 5 310/2/1/2"
        };
    }

    /** Writes the checked-in fixtures to {@code dir} (see BelegplanFixturesTest#regenerate). */
    public static void writeCheckedInFixtures(java.nio.file.Path dir) throws IOException {
        java.nio.file.Files.createDirectories(dir);
        java.nio.file.Files.write(dir.resolve("damaged-lines.pdf"), fromText(damagedLines()));
        java.nio.file.Files.write(dir.resolve("image-only.pdf"), imageOnly());
    }
}
