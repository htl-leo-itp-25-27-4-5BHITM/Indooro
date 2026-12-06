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

    /**
     * One page whose FlateDecode content stream inflates to {@code inflatedMegabytes} MiB made of the repeated
     * {@code unit} (for example {@code "q Q "} or {@code "BT (A) Tj ET "}); a realistic bomb, in contrast to
     * {@link #inflateBomb(int)}. Streamed into the deflater, so generating it needs no large heap.
     */
    static byte[] operatorBomb(int inflatedMegabytes, String unit) throws IOException {
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            PDPage page = new PDPage();
            doc.addPage(page);
            page.setContents(new PDStream(repeated(doc, inflatedMegabytes, unit)));
            doc.save(out);
            return out.toByteArray();
        }
    }

    /** One small page content stream that paints a form XObject whose stream inflates to {@code inflatedMegabytes} MiB. */
    static byte[] formXObjectBomb(int inflatedMegabytes, String unit) throws IOException {
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            PDPage page = new PDPage();
            doc.addPage(page);
            COSStream form = repeated(doc, inflatedMegabytes, unit);
            form.setItem(COSName.TYPE, COSName.getPDFName("XObject"));
            form.setItem(COSName.SUBTYPE, COSName.getPDFName("Form"));
            form.setItem(COSName.BBOX, new org.apache.pdfbox.cos.COSArray());
            org.apache.pdfbox.pdmodel.PDResources res = new org.apache.pdfbox.pdmodel.PDResources();
            res.put(COSName.getPDFName("Fm0"), new org.apache.pdfbox.pdmodel.graphics.form.PDFormXObject(form));
            page.setResources(res);
            COSStream content = doc.getDocument().createCOSStream();
            try (OutputStream os = content.createOutputStream()) {
                os.write("/Fm0 Do".getBytes(java.nio.charset.StandardCharsets.US_ASCII));
            }
            page.setContents(new PDStream(content));
            doc.save(out);
            return out.toByteArray();
        }
    }

    /** {@code pages} pages, each with a content stream of {@code inflatedMegabytes} MiB of repeated {@code unit}. */
    static byte[] manyBigPages(int pages, int inflatedMegabytes, String unit) throws IOException {
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            for (int p = 0; p < pages; p++) {
                PDPage page = new PDPage();
                doc.addPage(page);
                page.setContents(new PDStream(repeated(doc, inflatedMegabytes, unit)));
            }
            doc.save(out);
            return out.toByteArray();
        }
    }

    /** One page painting a form XObject whose /Resources reference itself and whose content is {@code megabytes} MiB of {@code unit}. */
    static byte[] selfReferencingForm(int megabytes, String unit) throws IOException {
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            PDPage page = new PDPage();
            doc.addPage(page);
            COSStream form = repeated(doc, megabytes, unit);
            form.setItem(COSName.TYPE, COSName.getPDFName("XObject"));
            form.setItem(COSName.SUBTYPE, COSName.getPDFName("Form"));
            form.setItem(COSName.BBOX, new org.apache.pdfbox.cos.COSArray());
            org.apache.pdfbox.pdmodel.PDResources res = new org.apache.pdfbox.pdmodel.PDResources();
            res.put(COSName.getPDFName("F"), new org.apache.pdfbox.pdmodel.graphics.form.PDFormXObject(form));
            form.setItem(COSName.RESOURCES, res.getCOSObject());
            page.setResources(res);
            page.setContents(new PDStream(plain(doc, "/F Do")));
            doc.save(out);
            return out.toByteArray();
        }
    }

    /** A chain of {@code depth} distinct forms, each {@code megabytes} MiB of {@code unit} followed by a Do of the next. */
    static byte[] formChain(int depth, int megabytes, String unit) throws IOException {
        try (PDDocument doc = new PDDocument(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            PDPage page = new PDPage();
            doc.addPage(page);
            org.apache.pdfbox.pdmodel.graphics.form.PDFormXObject next = null;
            for (int i = 0; i < depth; i++) {
                COSStream form = repeated(doc, megabytes, unit + (next == null ? "" : "/N Do "));
                form.setItem(COSName.TYPE, COSName.getPDFName("XObject"));
                form.setItem(COSName.SUBTYPE, COSName.getPDFName("Form"));
                form.setItem(COSName.BBOX, new org.apache.pdfbox.cos.COSArray());
                if (next != null) {
                    org.apache.pdfbox.pdmodel.PDResources r = new org.apache.pdfbox.pdmodel.PDResources();
                    r.put(COSName.getPDFName("N"), next);
                    form.setItem(COSName.RESOURCES, r.getCOSObject());
                }
                next = new org.apache.pdfbox.pdmodel.graphics.form.PDFormXObject(form);
            }
            org.apache.pdfbox.pdmodel.PDResources res = new org.apache.pdfbox.pdmodel.PDResources();
            res.put(COSName.getPDFName("F"), next);
            page.setResources(res);
            page.setContents(new PDStream(plain(doc, "/F Do")));
            doc.save(out);
            return out.toByteArray();
        }
    }

    private static COSStream plain(PDDocument doc, String content) throws IOException {
        COSStream content0 = doc.getDocument().createCOSStream();
        try (OutputStream os = content0.createOutputStream()) {
            os.write(content.getBytes(java.nio.charset.StandardCharsets.US_ASCII));
        }
        return content0;
    }

    private static COSStream repeated(PDDocument doc, int megabytes, String unit) throws IOException {
        // PDFBox encodes at close and would buffer the whole decoded data, so deflate here and store the raw bytes.
        byte[] block = new byte[1 << 20];
        byte[] u = unit.getBytes(java.nio.charset.StandardCharsets.US_ASCII);
        for (int i = 0; i < block.length; i++) block[i] = u[i % u.length];
        java.io.ByteArrayOutputStream deflated = new java.io.ByteArrayOutputStream();
        try (java.util.zip.DeflaterOutputStream dos = new java.util.zip.DeflaterOutputStream(deflated)) {
            for (int i = 0; i < megabytes; i++) dos.write(block);
        }
        COSStream stream = doc.getDocument().createCOSStream();
        try (OutputStream os = stream.createRawOutputStream()) {
            os.write(deflated.toByteArray());
        }
        stream.setItem(COSName.FILTER, COSName.FLATE_DECODE);
        return stream;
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
