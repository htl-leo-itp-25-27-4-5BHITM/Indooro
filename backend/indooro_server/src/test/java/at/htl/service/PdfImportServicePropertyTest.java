package at.htl.service;

import at.htl.model.Product;
import at.htl.service.PdfImportService.ImportItem;
import net.jqwik.api.Arbitraries;
import net.jqwik.api.Arbitrary;
import net.jqwik.api.Combinators;
import net.jqwik.api.Example;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.Provide;
import net.jqwik.api.Tuple;

import java.io.IOException;
import java.time.Duration;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Random;
import java.util.Set;
import java.util.TreeSet;
import java.util.stream.Collectors;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTimeout;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Property tests of {@link PdfImportService} (OpenSpec change add-backend-property-tests, design decision 6).
 * Plain unit properties; the byte-level properties use PDFBox directly and therefore run fewer tries.
 */
class PdfImportServicePropertyTest {

    private static final Set<String> GARBAGE = Set.of("POS", "ID", "ARTIKELNAME", "CODE", "VISUALISIERUNG",
            "BESTÜCKUNGSLISTE");
    private static final String WORD_CHARS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZäöüÄÖÜß0123456789";

    private final PdfImportService service = new PdfImportService();
    private final PdfExportService exportService = new PdfExportService();

    // ------------------------------------------------------------------ generators

    /** Item as generated; level and position come from the position token, category and meter from the code. */
    record Item(int level, int position, int id, String name, int category, int meter, int codeLevel, int codePosition) {
        String layoutCode() {
            return category + "/" + meter + "/" + codeLevel + "/" + codePosition;
        }

        String line() {
            return "B" + level + "-P" + position + " " + id + " " + name + " " + layoutCode();
        }

        ImportItem expected() {
            return new ImportItem(id, String.valueOf(category), String.valueOf(meter), "B" + level + "-P" + position,
                    level, position, name, layoutCode());
        }
    }

    private static Arbitrary<String> names(int maxLength) {
        return Arbitraries.strings().withChars(WORD_CHARS.toCharArray()).ofMinLength(1).ofMaxLength(10)
                .list().ofMinSize(1).ofMaxSize(8)
                .map(words -> String.join(" ", words))
                .map(name -> name.length() > maxLength ? name.substring(0, maxLength).stripTrailing() : name)
                .filter(name -> !name.isEmpty() && !GARBAGE.contains(name.toUpperCase(Locale.ROOT)));
    }

    private static Arbitrary<Integer> smallOrLarge(int max) {
        return Arbitraries.frequencyOf(Tuple.of(3, Arbitraries.integers().between(1, 3)),
                Tuple.of(2, Arbitraries.integers().between(1, max)));
    }

    private static Arbitrary<Item> item() {
        return Combinators.combine(Arbitraries.integers().between(1, 999), Arbitraries.integers().between(1, 999),
                        Arbitraries.integers().between(1, 999_999_999), names(60), smallOrLarge(999_999_999), smallOrLarge(999),
                        Arbitraries.integers().between(1, 999), Arbitraries.integers().between(1, 999))
                .as(Item::new);
    }

    /** Items with unique layout codes. */
    @Provide
    Arbitrary<List<Item>> items() {
        return item().list().ofMaxSize(30).map(list -> {
            Map<String, Item> unique = new LinkedHashMap<>();
            list.forEach(i -> unique.putIfAbsent(i.layoutCode(), i));
            return new ArrayList<>(unique.values());
        });
    }

    /** Text lines as the PDF would deliver them: one header per (category, meter) group followed by its items. */
    private static List<String> render(List<Item> items) {
        Map<String, List<Item>> groups = new LinkedHashMap<>();
        for (Item i : items) {
            groups.computeIfAbsent(i.category() + "|" + i.meter(), k -> new ArrayList<>()).add(i);
        }
        List<String> lines = new ArrayList<>();
        for (List<Item> group : groups.values()) {
            lines.add("BELEGPLAN: KATEGORIE " + group.get(0).category() + " - METER " + group.get(0).meter());
            group.forEach(i -> lines.add(i.line()));
        }
        return lines;
    }

    private static List<ImportItem> expected(List<Item> items) {
        Map<String, List<Item>> groups = new LinkedHashMap<>();
        for (Item i : items) {
            groups.computeIfAbsent(i.category() + "|" + i.meter(), k -> new ArrayList<>()).add(i);
        }
        return groups.values().stream().flatMap(List::stream).map(Item::expected).collect(Collectors.toList());
    }

    private static String join(List<String> lines) {
        return String.join("\n", lines);
    }

    @Provide
    Arbitrary<String> arbitraryText() {
        Arbitrary<String> token = Arbitraries.frequencyOf(
                Tuple.of(3, Arbitraries.of("BELEGPLAN", "KATEGORIE", "METER", "BELEGPLAN: KATEGORIE ", " - METER ")),
                Tuple.of(3, Arbitraries.of("B1-P1 5 Milch 1/1/1/1\n", "B2-P3 7 Brot 1/1/1/1\n", "B1-P2 9 Käse 2/1/1/2\n",
                        "BELEGPLAN: KATEGORIE 1 - METER 1\n", "BELEGPLAN: KATEGORIE 2 - METER 1\n")),
                Tuple.of(6, Arbitraries.strings().withChars("BP-/:0123456789 \n\r\t".toCharArray()).ofMinLength(1).ofMaxLength(12)),
                Tuple.of(1, Arbitraries.strings().all().ofMaxLength(6)));
        return token.list().ofMaxSize(3000).map(tokens -> {
            String text = String.join("", tokens);
            return text.length() > 20_000 ? text.substring(0, 20_000) : text;
        });
    }

    // ------------------------------------------------------------------ 1. totality, time, no duplicate codes

    @Property
    void arbitraryTextParsesQuicklyWithoutDuplicateLayoutCodes(@ForAll("arbitraryText") String text) {
        List<ImportItem> items = assertTimeout(Duration.ofSeconds(2), () -> service.parseExtractedText(text));
        assertNotNull(items);
        Set<String> codes = new HashSet<>();
        for (ImportItem item : items) {
            assertTrue(codes.add(item.layoutCode()), "duplicate layoutCode " + item.layoutCode());
            assertTrue(item.layoutCode().matches("\\d{1,9}/\\d{1,3}/\\d{1,3}/\\d{1,3}"), item.layoutCode());
            assertTrue(item.name() != null && !item.name().isBlank(), "blank name in " + item);
        }
    }

    @Property
    void arbitraryUnicodeTextNeverThrows(@ForAll String text) {
        assertNotNull(service.parseExtractedText(text));
    }

    @Property(tries = 1)
    void nullAndBlankTextGiveAnEmptyList() {
        assertEquals(List.of(), service.parseExtractedText(null));
        assertEquals(List.of(), service.parseExtractedText(""));
        assertEquals(List.of(), service.parseExtractedText(" \n\t "));
    }

    // ------------------------------------------------------------------ 2. round trip

    @Property
    void renderedItemsParseBackInOrder(@ForAll("items") List<Item> items) {
        assertEquals(expected(items), service.parseExtractedText(join(render(items))));
    }

    @Property
    void renderedItemsWithWindowsLineEndingsParseBack(@ForAll("items") List<Item> items) {
        assertEquals(expected(items), service.parseExtractedText(String.join("\r\n", render(items))));
    }

    // ------------------------------------------------------------------ 3. noise lines

    @Provide
    Arbitrary<List<String>> noiseLines() {
        return Arbitraries.strings().withCharRange('a', 'z').withChars(' ').ofMinLength(1).ofMaxLength(80)
                .filter(s -> !s.isBlank()).list().ofMaxSize(40);
    }

    @Property
    void linesWithoutDigitsDoNotChangeTheResult(@ForAll("items") List<Item> items, @ForAll("noiseLines") List<String> noise,
                                                @ForAll long seed) {
        List<String> lines = render(items);
        List<String> noisy = new ArrayList<>(lines);
        Random random = new Random(seed);
        for (String line : noise) {
            noisy.add(random.nextInt(noisy.size() + 1), line);
        }
        assertEquals(service.parseExtractedText(join(lines)), service.parseExtractedText(join(noisy)));
    }

    // ------------------------------------------------------------------ 4. idempotence

    @Property
    void repeatingTheTextDoesNotChangeTheResult(@ForAll("items") List<Item> items) {
        String text = join(render(items));
        assertEquals(service.parseExtractedText(text), service.parseExtractedText(text + "\n" + text));
    }

    // ------------------------------------------------------------------ 5. bytes

    private byte[] validPdf;

    private byte[] validPdf() throws IOException {
        if (validPdf == null) {
            validPdf = exportService.generatePdf(List.of(
                    new Product(1, "Milch", null, "1/1/1/1"),
                    new Product(2, "Brot", null, "1/1/2/3"),
                    new Product(3, "Kaese", null, "2/4/1/2")));
        }
        return validPdf;
    }

    private void assertKnownOutcome(byte[] bytes) {
        try {
            assertNotNull(service.importFromPdf(bytes));
        } catch (IOException | PdfInputException expected) {
            // mapped to a response by ImportResource
        } catch (RuntimeException | StackOverflowError other) {
            fail("importFromPdf leaked " + other + " for " + bytes.length + " bytes", other);
        }
    }

    @Property(tries = 100)
    void randomBytesEndInAListOrAKnownException(@ForAll byte[] bytes, @ForAll boolean withPdfHeader) {
        byte[] input = bytes;
        if (withPdfHeader) {
            byte[] header = "%PDF-1.4\n".getBytes(java.nio.charset.StandardCharsets.US_ASCII);
            input = new byte[header.length + bytes.length];
            System.arraycopy(header, 0, input, 0, header.length);
            System.arraycopy(bytes, 0, input, header.length, bytes.length);
        }
        assertKnownOutcome(input);
    }

    @Property(tries = 100)
    void validPdfWithCutOffTailEndsInAListOrAKnownException(@ForAll("fraction") double cut) throws IOException {
        byte[] pdf = validPdf();
        assertKnownOutcome(java.util.Arrays.copyOf(pdf, (int) Math.floor(cut * pdf.length)));
    }

    @Property(tries = 100)
    void validPdfWithOneCorruptedByteEndsInAListOrAKnownException(@ForAll("fraction") double at, @ForAll byte value)
            throws IOException {
        byte[] pdf = validPdf().clone();
        pdf[Math.min(pdf.length - 1, (int) Math.floor(at * pdf.length))] = value;
        assertKnownOutcome(pdf);
    }

    @Provide
    Arbitrary<Double> fraction() {
        return Arbitraries.doubles().between(0.0, 1.0);
    }

    // ------------------------------------------------------------------ 6. export round trip

    @Property(tries = 50)
    void exportedProductsAreImportedWithTheSameLayoutCodes(@ForAll("exportableProducts") List<Product> products)
            throws IOException {
        byte[] pdf = exportService.generatePdf(products);
        List<ImportItem> imported = service.importFromPdf(pdf);
        Set<String> expectedCodes = products.stream().map(Product::getLayoutCode).collect(Collectors.toCollection(TreeSet::new));
        Set<String> actualCodes = imported.stream().map(ImportItem::layoutCode).collect(Collectors.toCollection(TreeSet::new));
        assertEquals(expectedCodes, actualCodes, () -> products.stream()
                .map(p -> p.getId() + " '" + p.getName() + "' " + p.getLayoutCode()).collect(Collectors.toList())
                + " extracted: " + safeText(pdf));
        Map<String, Integer> expectedIds = products.stream()
                .collect(Collectors.toMap(Product::getLayoutCode, Product::getId));
        Map<String, Integer> actualIds = imported.stream()
                .collect(Collectors.toMap(ImportItem::layoutCode, ImportItem::id));
        assertEquals(expectedIds, actualIds, () -> "ids differ, extracted: " + safeText(pdf));
        Map<String, String> expectedNames = products.stream()
                .collect(Collectors.toMap(Product::getLayoutCode, Product::getName));
        Map<String, String> actualNames = imported.stream()
                .collect(Collectors.toMap(ImportItem::layoutCode, ImportItem::name));
        assertEquals(expectedNames, actualNames, () -> "names differ, extracted: " + safeText(pdf));
    }

    @Example
    void exportedEightDigitIdIsImported() throws IOException {
        assertSingleRoundTrip(new Product(10_000_000, "a", null, "1/1/1/1"));
    }

    @Example
    void exportedLargestIdIsImported() throws IOException {
        assertSingleRoundTrip(new Product(Integer.MAX_VALUE, "Milch", null, "310/1/1/1"));
    }

    private void assertSingleRoundTrip(Product product) throws IOException {
        byte[] pdf = exportService.generatePdf(List.of(product));
        List<ImportItem> imported = service.importFromPdf(pdf);
        assertEquals(1, imported.size(), () -> "extracted: " + safeText(pdf));
        assertEquals(product.getLayoutCode(), imported.get(0).layoutCode());
        assertEquals(product.getName(), imported.get(0).name());
        assertEquals(product.getId(), imported.get(0).id());
    }

    private String safeText(byte[] pdf) {
        try {
            return exportService.extractText(pdf).replace("\n", "\\n");
        } catch (IOException e) {
            return e.toString();
        }
    }

    /** Names of at most 27 characters (the export truncates longer names), codes inside the export limits. */
    @Provide
    Arbitrary<List<Product>> exportableProducts() {
        Arbitrary<Product> product = Combinators.combine(Arbitraries.integers().between(1, Integer.MAX_VALUE), names(27),
                        Arbitraries.integers().between(1, 99_999), Arbitraries.integers().between(1, 999),
                        Arbitraries.integers().between(1, 50), Arbitraries.integers().between(1, 50))
                .as((id, name, category, meter, level, position) ->
                        new Product(id, name, null, category + "/" + meter + "/" + level + "/" + position));
        return product.list().ofMaxSize(12).map(list -> {
            Map<String, Product> unique = new LinkedHashMap<>();
            list.forEach(p -> unique.putIfAbsent(p.getLayoutCode(), p));
            return new ArrayList<>(unique.values());
        });
    }
}
