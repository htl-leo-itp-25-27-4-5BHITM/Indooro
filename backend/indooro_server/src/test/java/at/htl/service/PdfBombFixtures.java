package at.htl.service;

import org.apache.pdfbox.cos.COSArray;
import org.apache.pdfbox.cos.COSBase;
import org.apache.pdfbox.cos.COSDictionary;
import org.apache.pdfbox.cos.COSFloat;
import org.apache.pdfbox.cos.COSInteger;
import org.apache.pdfbox.cos.COSName;
import org.apache.pdfbox.cos.COSString;
import org.apache.pdfbox.cos.COSStream;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.PDResources;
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

    // ---- fonts, glyph procedures, patterns, images (extend-pdf-decoded-size-guard-to-patterns-and-type3) ----

    private static COSName n(String name) {
        return COSName.getPDFName(name);
    }

    private static COSArray numbers(float... values) {
        COSArray a = new COSArray();
        for (float v : values) a.add(new COSFloat(v));
        return a;
    }

    private static COSDictionary dict(Object... kv) {
        COSDictionary d = new COSDictionary();
        for (int i = 0; i < kv.length; i += 2) d.setItem((COSName) kv[i], (COSBase) kv[i + 1]);
        return d;
    }

    /** A page with the given resources dictionary entry (category -> dictionary) and a plain content stream. */
    private static PDPage pageWith(PDDocument doc, COSName category, COSDictionary entries, String content) throws IOException {
        PDPage page = new PDPage();
        doc.addPage(page);
        COSDictionary res = new COSDictionary();
        res.setItem(category, entries);
        page.setResources(new PDResources(res));
        page.setContents(new PDStream(plain(doc, content)));
        return page;
    }

    /** Type 3 font with one glyph 'a' (code 97); with {@code widths} false the font has no /Widths, /FirstChar, /LastChar. */
    private static COSDictionary type3Font(COSStream procedure, boolean widths) {
        COSDictionary font = dict(
                COSName.TYPE, COSName.FONT,
                COSName.SUBTYPE, n("Type3"),
                COSName.FONT_BBOX, numbers(0, 0, 1000, 1000),
                COSName.FONT_MATRIX, numbers(0.001f, 0, 0, 0.001f, 0, 0),
                n("CharProcs"), dict(n("a"), procedure));
        COSArray differences = new COSArray();
        differences.add(COSInteger.get(97));
        differences.add(n("a"));
        font.setItem(COSName.ENCODING, dict(COSName.TYPE, COSName.ENCODING, n("Differences"), differences));
        if (widths) {
            font.setInt(COSName.FIRST_CHAR, 97);
            font.setInt(COSName.LAST_CHAR, 97);
            font.setItem(COSName.WIDTHS, numbers(500));
        }
        return font;
    }

    private static COSDictionary fontDescriptor(COSName fileKey, COSStream program) {
        return dict(
                COSName.TYPE, COSName.FONT_DESC,
                COSName.FONT_NAME, n("Synthetic"),
                COSName.FLAGS, COSInteger.get(32),
                COSName.FONT_BBOX, numbers(0, 0, 1000, 1000),
                COSName.ITALIC_ANGLE, COSInteger.get(0),
                COSName.ASCENT, COSInteger.get(800),
                COSName.DESCENT, COSInteger.get(-200),
                COSName.CAP_HEIGHT, COSInteger.get(700),
                COSName.STEM_V, COSInteger.get(80),
                fileKey, program);
    }

    private static COSDictionary trueTypeFont(COSStream program) {
        COSDictionary font = dict(
                COSName.TYPE, COSName.FONT,
                COSName.SUBTYPE, COSName.TRUE_TYPE,
                COSName.BASE_FONT, n("Synthetic"),
                COSName.ENCODING, COSName.WIN_ANSI_ENCODING,
                COSName.FONT_DESC, fontDescriptor(COSName.FONT_FILE2, program));
        font.setInt(COSName.FIRST_CHAR, 65);
        font.setInt(COSName.LAST_CHAR, 65);
        font.setItem(COSName.WIDTHS, numbers(500));
        return font;
    }

    private static COSDictionary type0Font(COSStream program) {
        COSDictionary cid = dict(
                COSName.TYPE, COSName.FONT,
                COSName.SUBTYPE, n("CIDFontType2"),
                COSName.BASE_FONT, n("Synthetic"),
                n("CIDSystemInfo"), dict(n("Registry"), new COSString("Adobe"), n("Ordering"), new COSString("Identity"),
                        n("Supplement"), COSInteger.get(0)),
                COSName.FONT_DESC, fontDescriptor(COSName.FONT_FILE2, program),
                n("CIDToGIDMap"), n("Identity"));
        COSArray descendants = new COSArray();
        descendants.add(cid);
        return dict(
                COSName.TYPE, COSName.FONT,
                COSName.SUBTYPE, n("Type0"),
                COSName.BASE_FONT, n("Synthetic"),
                COSName.ENCODING, n("Identity-H"),
                COSName.DESCENDANT_FONTS, descendants);
    }

    private static final String SHOW_A = "BT /F1 12 Tf 10 700 Td (a) Tj ET";
    private static final String SHOW_A_UPPER = "BT /F1 12 Tf 10 700 Td (A) Tj ET";

    private static byte[] save(PDDocument doc) throws IOException {
        try (ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            doc.save(out);
            return out.toByteArray();
        }
    }

    /** Type 3 font without /Widths whose shown glyph 'a' has a procedure of {@code megabytes} MiB of {@code unit} (the width fallback parses it). */
    static byte[] type3GlyphBomb(int megabytes, String unit) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            pageWith(doc, COSName.FONT, dict(n("F1"), type3Font(repeated(doc, megabytes, unit), false)), SHOW_A);
            return save(doc);
        }
    }

    /** Same, with a /Widths entry for the shown code: PDFBox never reads the procedure while extracting text (pin). */
    static byte[] type3GlyphWithWidths(int megabytes) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            pageWith(doc, COSName.FONT, dict(n("F1"), type3Font(repeated(doc, megabytes, "q Q "), true)), SHOW_A);
            return save(doc);
        }
    }

    /** Type 3 font with /Widths and a small, legitimate procedure. */
    static byte[] type3Small() throws IOException {
        try (PDDocument doc = new PDDocument()) {
            COSStream proc = plain(doc, "500 0 0 0 100 100 d1 0 0 100 100 re f");
            pageWith(doc, COSName.FONT, dict(n("F1"), type3Font(proc, true)), SHOW_A);
            return save(doc);
        }
    }

    /** TrueType font whose /FontFile2 inflates to {@code megabytes} MiB; the page shows a glyph of it. */
    static byte[] fontFileBomb(int megabytes) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            pageWith(doc, COSName.FONT, dict(n("F1"), trueTypeFont(repeated(doc, megabytes, "\u0000"))), SHOW_A_UPPER);
            return save(doc);
        }
    }

    /** Type 0 font whose descendant font has a /FontFile2 of {@code megabytes} MiB. */
    static byte[] type0FontFileBomb(int megabytes) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            pageWith(doc, COSName.FONT, dict(n("F1"), type0Font(repeated(doc, megabytes, "\u0000"))),
                    "BT /F1 12 Tf 10 700 Td <0041> Tj ET");
            return save(doc);
        }
    }

    private static COSStream form(PDDocument doc, String content, COSDictionary resources) throws IOException {
        COSStream form = plain(doc, content);
        form.setItem(COSName.TYPE, n("XObject"));
        form.setItem(COSName.SUBTYPE, n("Form"));
        form.setItem(COSName.BBOX, numbers(0, 0, 612, 792));
        if (resources != null) form.setItem(COSName.RESOURCES, resources);
        return form;
    }

    /** The bomb font sits in the /Resources of a form XObject that the page paints. */
    static byte[] fontInFormBomb(int megabytes) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            COSDictionary fonts = dict(n("F1"), trueTypeFont(repeated(doc, megabytes, "\u0000")));
            COSStream form = form(doc, SHOW_A_UPPER, dict(COSName.FONT, fonts));
            pageWith(doc, COSName.XOBJECT, dict(n("Fm0"), form), "/Fm0 Do");
            return save(doc);
        }
    }

    /** A form that holds a (small) font and is reachable from its own resources. */
    static byte[] formCycleWithFont() throws IOException {
        try (PDDocument doc = new PDDocument()) {
            COSDictionary fonts = dict(n("F1"), type3Font(plain(doc, "500 0 0 0 100 100 d1"), true));
            COSDictionary res = dict(COSName.FONT, fonts);
            COSStream form = form(doc, "/Fm0 Do " + SHOW_A, res);
            res.setItem(COSName.XOBJECT, dict(n("Fm0"), form));
            pageWith(doc, COSName.XOBJECT, dict(n("Fm0"), form), "/Fm0 Do");
            return save(doc);
        }
    }

    /** {@code depth} forms nested in forms; the innermost one has a font with a small font program. */
    static byte[] fontChain(int depth) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            COSStream program = repeated(doc, 1, "\u0000");
            COSStream next = form(doc, SHOW_A_UPPER, dict(COSName.FONT, dict(n("F1"), trueTypeFont(program))));
            for (int i = 1; i < depth; i++) {
                next = form(doc, "/N Do", dict(COSName.XOBJECT, dict(n("N"), next)));
            }
            pageWith(doc, COSName.XOBJECT, dict(n("Fm0"), next), "/Fm0 Do");
            return save(doc);
        }
    }

    /** {@code pages} pages that all use one TrueType font whose program is {@code fontMegabytes} MiB. */
    static byte[] sharedFontManyPages(int pages, int fontMegabytes) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            COSDictionary font = trueTypeFont(repeated(doc, fontMegabytes, "\u0000"));
            for (int i = 0; i < pages; i++) {
                pageWith(doc, COSName.FONT, dict(n("F1"), font), SHOW_A_UPPER);
            }
            return save(doc);
        }
    }

    /** {@code pages} pages that all use one {@code fontMegabytes} MiB TrueType program (F1) and one small Type 3 font (F2). */
    static byte[] sharedFontAndType3ManyPages(int pages, int fontMegabytes) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            COSDictionary font = trueTypeFont(repeated(doc, fontMegabytes, "\u0000"));
            COSDictionary type3 = type3Font(plain(doc, "500 0 0 0 100 100 d1 0 0 100 100 re f"), true);
            for (int i = 0; i < pages; i++) {
                pageWith(doc, COSName.FONT, dict(n("F1"), font, n("F2"), type3),
                        "BT /F1 12 Tf 10 700 Td (A) Tj ET BT /F2 12 Tf 10 600 Td (a) Tj ET");
            }
            return save(doc);
        }
    }

    /** {@code pages} pages, each with its own TrueType font whose program is {@code fontMegabytes} MiB. */
    static byte[] distinctFontsOnPages(int pages, int fontMegabytes) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            for (int i = 0; i < pages; i++) {
                pageWith(doc, COSName.FONT, dict(n("F1"), trueTypeFont(repeated(doc, fontMegabytes, "\u0000"))), SHOW_A_UPPER);
            }
            return save(doc);
        }
    }

    /** The page selects a tiling pattern of {@code megabytes} MiB with scn (the text stripper ignores it). */
    static byte[] patternBomb(int megabytes) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            COSStream pattern = repeated(doc, megabytes, "q Q ");
            pattern.setItem(COSName.TYPE, n("Pattern"));
            pattern.setInt(n("PatternType"), 1);
            pattern.setInt(n("PaintType"), 1);
            pattern.setInt(n("TilingType"), 1);
            pattern.setItem(COSName.BBOX, numbers(0, 0, 10, 10));
            pattern.setInt(n("XStep"), 10);
            pattern.setInt(n("YStep"), 10);
            pattern.setItem(COSName.RESOURCES, new COSDictionary());
            pageWith(doc, n("Pattern"), dict(n("P1"), pattern), "/Pattern cs /P1 scn 0 0 100 100 re f");
            return save(doc);
        }
    }

    /** The page draws a 1x1 image XObject whose stream inflates to {@code megabytes} MiB (the text stripper does not decode it). */
    static byte[] imageBomb(int megabytes) throws IOException {
        try (PDDocument doc = new PDDocument()) {
            COSStream image = repeated(doc, megabytes, "\u0000");
            image.setItem(COSName.TYPE, n("XObject"));
            image.setItem(COSName.SUBTYPE, n("Image"));
            image.setInt(COSName.WIDTH, 1);
            image.setInt(COSName.HEIGHT, 1);
            image.setInt(COSName.BITS_PER_COMPONENT, 8);
            image.setItem(COSName.COLORSPACE, n("DeviceGray"));
            pageWith(doc, COSName.XOBJECT, dict(n("I1"), image), "q 10 0 0 10 0 0 cm /I1 Do Q");
            return save(doc);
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
