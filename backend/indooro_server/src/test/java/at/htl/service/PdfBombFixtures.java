package at.htl.service;

import org.apache.pdfbox.cos.COSName;
import org.apache.pdfbox.cos.COSStream;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.common.PDStream;
import org.apache.pdfbox.pdmodel.font.PDType1Font;
import org.apache.pdfbox.pdmodel.font.Standard14Fonts;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.util.Random;

/**
 * Generated hostile or oversized PDFs for the parser budget tests (bound-pdf-parsing-time-and-memory).
 * Synthetic: no external file, no market data.
 */
final class PdfBombFixtures {

    private PdfBombFixtures() {
    }

    /** {@code pages} pages, each with about {@code charsPerPage} characters of text in lines of 100 characters. */
    static byte[] manyGlyphs(int pages, int charsPerPage) throws IOException {
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            PDType1Font font = new PDType1Font(Standard14Fonts.FontName.HELVETICA);
            String line = "A".repeat(100);
            for (int p = 0; p < pages; p++) {
                PDPage page = new PDPage();
                doc.addPage(page);
                try (PDPageContentStream cs = new PDPageContentStream(doc, page)) {
                    cs.beginText();
                    cs.setFont(font, 1);
                    cs.setLeading(1.2f);
                    cs.newLineAtOffset(10, 780);
                    for (int written = 0; written < charsPerPage; written += line.length()) {
                        cs.showText(line);
                        cs.newLine();
                    }
                    cs.endText();
                }
            }
            doc.save(out);
            return out.toByteArray();
        }
    }

    /** One page whose FlateDecode content stream inflates to {@code inflatedMegabytes} MiB of zero bytes (about 1000:1). */
    static byte[] inflateBomb(int inflatedMegabytes) throws IOException {
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            PDPage page = new PDPage();
            doc.addPage(page);
            COSStream stream = doc.getDocument().createCOSStream();
            try (OutputStream os = stream.createOutputStream(COSName.FLATE_DECODE)) {
                byte[] zeros = new byte[1 << 20];
                for (int i = 0; i < inflatedMegabytes; i++) {
                    os.write(zeros);
                }
            }
            page.setContents(new PDStream(stream));
            doc.save(out);
            return out.toByteArray();
        }
    }

    /** {@code bytes} bytes starting with a PDF header followed by seeded random data. */
    static byte[] damaged(int bytes) {
        byte[] data = new byte[bytes];
        new Random(42).nextBytes(data);
        byte[] header = "%PDF-1.7\n".getBytes(java.nio.charset.StandardCharsets.US_ASCII);
        System.arraycopy(header, 0, data, 0, header.length);
        return data;
    }
}
