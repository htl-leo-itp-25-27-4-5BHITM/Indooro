package at.htl.admin.catalogimport;

import at.htl.admin.catalogimport.belegplan.BelegplanImportService;
import at.htl.admin.catalogimport.belegplan.BelegplanRejectedException;
import at.htl.admin.catalogimport.belegplan.InMemoryBelegplanReportStore;
import at.htl.model.Product;
import at.htl.service.BelegplanFixtures;
import at.htl.service.PdfImportService;
import at.htl.service.PdfImportService.BelegplanParseResult;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** The Belegplan route against EP-15's in-memory session store and fake catalogue. */
class BelegplanImportServiceTest {

    private static final String LAYOUT = """
            {"gridSize":{"width":30,"height":20},"elements":[
              {"type":"shelf","id":"a","x":1,"y":1,"width":4,"height":1,"category":"310/2","label":"Obst"},
              {"type":"shelf","id":"b","x":1,"y":3,"width":4,"height":1,"category":"530/1","label":"Getraenke"},
              {"type":"shelf","id":"c","x":1,"y":5,"width":4,"height":1,"category":"520/1","label":"Milch"}]}""";

    private ImportHarness harness;
    private InMemoryBelegplanReportStore reports;
    private final List<Map<String, Object>> audits = new ArrayList<>();
    private BelegplanImportService service;

    @BeforeEach
    void setUp() throws Exception {
        harness = new ImportHarness();
        harness.layout = new ObjectMapper().readTree(LAYOUT);
        harness.catalog.products.clear();
        reports = new InMemoryBelegplanReportStore();
        ImportAuditSink audit = (actor, storeId, action, summary, after) -> audits.add(after);
        service = new BelegplanImportService(harness.service, harness.catalog, new PdfImportService(), reports, audit);
    }

    private void seedStore(int n, double price) {
        for (Product product : BelegplanFixtures.products(n)) {
            Product own = new Product(product.getId(), product.getName(), price, product.getLayoutCode(),
                    CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE);
            harness.catalog.products.put(own.getId(), own);
        }
    }

    private BelegplanImportService.Result create(byte[] pdf, String prices) {
        return service.create(harness.store, "belegplan.pdf", pdf, prices == null ? null : prices.getBytes(StandardCharsets.UTF_8),
                ImportHarness.ACTOR);
    }

    @Test
    void roundTripOfFortySyntheticProductsIsUnchanged() throws Exception {
        seedStore(40, 1.99);

        BelegplanImportService.Result result = create(BelegplanFixtures.synthetic(40), null);

        ImportSummary summary = result.session().summary;
        assertEquals(40, summary.unchanged());
        assertEquals(0, summary.newCount());
        assertEquals(0, summary.changed());
        assertEquals(0, summary.rejected());
        assertEquals(0, summary.missing());
        assertEquals(40, result.report().itemLines());
        assertEquals(SessionStatus.OPEN, result.session().status);
        assertEquals(40, harness.catalog.products.size());
        assertEquals(0, harness.catalog.upsertCalls);
    }

    @Test
    void sameFileAgainReplaysTheOpenSession() throws Exception {
        seedStore(40, 1.99);
        byte[] pdf = BelegplanFixtures.synthetic(40);

        BelegplanImportService.Result first = create(pdf, null);
        BelegplanImportService.Result second = create(pdf, null);

        assertFalse(first.replay());
        assertTrue(second.replay());
        assertEquals(first.session().id, second.session().id);
        assertEquals(1, harness.sessions.list(harness.store.id(), 10).size());
        assertEquals(first.report().itemLines(), second.report().itemLines());
    }

    @Test
    void secondRunAfterApplyHasNothingToDo() throws Exception {
        for (Product p : BelegplanFixtures.products(40)) {
            harness.catalog.products.put(p.getId(), new Product(p.getId(), p.getName(), 1.0, "520/1/1/1",
                    CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        }
        byte[] pdf = BelegplanFixtures.synthetic(40);

        ImportSession first = create(pdf, null).session();
        assertEquals(40, first.summary.changed());
        harness.service.apply(harness.store, first.id, new ApplyRequest(false, false, 40, 0, false), ImportHarness.ACTOR);
        assertEquals(SessionStatus.APPLIED, harness.reload(first).status);

        ImportSession second = create(pdf, null).session();
        assertEquals(0, second.summary.newCount());
        assertEquals(0, second.summary.changed());
        assertEquals(40, second.summary.unchanged());
    }

    @Test
    void knownProductKeepsPriceAndMovesShelf() throws Exception {
        harness.catalog.products.put(17, new Product(17, "Testprodukt 17", 1.99, "520/1/1/1",
                CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        byte[] pdf = BelegplanFixtures.fromText("BELEGPLAN: KATEGORIE 310 - METER 2", "B1-P2 17 Testprodukt 17 310/2/1/2");

        ImportSession session = create(pdf, null).session();

        assertEquals(1, session.summary.changed());
        ImportRow row = harness.sessions.rows(session.id, ImportAction.CHANGED, null, 0, 10).rows().get(0);
        assertEquals(1.99, row.payload.price());
        assertEquals("310/2/1/2", row.payload.layoutCode());
        assertEquals("520/1/1/1", row.before.getLayoutCode());
    }

    @Test
    void newProductWithoutPriceIsRejectedAndPriceListFixesIt() throws Exception {
        byte[] pdf = BelegplanFixtures.fromText("BELEGPLAN: KATEGORIE 310 - METER 2", "B1-P2 17 Testprodukt 17 310/2/1/2");

        ImportSession rejected = create(pdf, null).session();
        assertEquals(1, rejected.summary.rejected());
        assertEquals(1, rejected.summary.reasons().get("PRICE_MISSING"));

        ImportSession priced = create(pdf, "17;2,49").session();
        assertEquals(1, priced.summary.newCount());
        assertEquals(2.49, harness.sessions.rows(priced.id, ImportAction.NEW, null, 0, 10).rows().get(0).payload.price());
    }

    @Test
    void priceListWinsAndBrokenLineIsReported() throws Exception {
        harness.catalog.products.put(17, new Product(17, "Testprodukt 17", 1.99, "310/2/1/2",
                CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        byte[] pdf = BelegplanFixtures.fromText("BELEGPLAN: KATEGORIE 310 - METER 2", "B1-P2 17 Testprodukt 17 310/2/1/2");

        BelegplanImportService.Result result = create(pdf, "17;2,49\n18;abc\n");

        assertEquals(1, result.session().summary.changed());
        assertEquals(1, result.report().priceListIssues().size());
        assertEquals(2, result.report().priceListIssues().get(0).line());
    }

    @Test
    void missingIsLimitedToTheCoveredShelves() throws Exception {
        seedStore(40, 1.99);
        // 530/1 and 520/1 products that the file does not mention
        harness.catalog.products.put(900, new Product(900, "Anderes Regal", 1.0, "520/1/1/1",
                CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        harness.catalog.products.put(901, new Product(901, "Nicht im PDF", 1.0, "310/2/3/9",
                CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        byte[] pdf = BelegplanFixtures.fromText("BELEGPLAN: KATEGORIE 310 - METER 2", "B1-P1 1 Testprodukt 1 310/2/1/1");

        ImportSession session = create(pdf, null).session();

        List<Integer> missing = harness.sessions.rows(session.id, ImportAction.MISSING, null, 0, 100).rows().stream()
                .map(r -> r.productId).toList();
        assertTrue(missing.contains(901));
        assertFalse(missing.contains(900));
        assertTrue(missing.stream().allMatch(id -> id == 901 || harness.catalog.products.get(id).getLayoutCode().startsWith("310/2/")));
        assertEquals(List.of("310/2"), session.options.missingScope());
    }

    @Test
    void consistencyFailuresAreRejectedRowsThatProtectTheirProduct() throws Exception {
        harness.catalog.products.put(17, new Product(17, "Testprodukt 17", 1.99, "310/2/1/2",
                CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        byte[] pdf = BelegplanFixtures.fromText("BELEGPLAN: KATEGORIE 310 - METER 2", "B1-P2 17 Testprodukt 17 310/3/1/2");

        ImportSession session = create(pdf, null).session();

        assertEquals(1, session.summary.rejected());
        assertEquals(1, session.summary.reasons().get("BELEGPLAN_HEADER_MISMATCH"));
        assertEquals(0, session.summary.missing());
    }

    @Test
    void unparsedLinesBlockRemovalButNotApply() throws Exception {
        seedStore(5, 1.99);
        byte[] pdf = BelegplanFixtures.fromText(BelegplanFixtures.damagedLines());

        ImportSession session = create(pdf, null).session();

        assertEquals("BELEGPLAN_UNPARSED_LINES", session.options.removeMissingBlockedReason());
        assertEquals(1, session.summary.missing());
        ImportException blocked = assertThrows(ImportException.class, () -> harness.service.apply(harness.store, session.id,
                new ApplyRequest(true, true, session.summary.changed(), session.summary.missing(), false), ImportHarness.ACTOR));
        assertEquals(409, blocked.getResponse().getStatus());
        assertEquals("BELEGPLAN_UNPARSED_LINES", blocked.code());
        assertEquals(5, harness.catalog.products.size());

        ImportSession applied = harness.service.apply(harness.store, session.id,
                new ApplyRequest(false, true, session.summary.changed(), 0, false), ImportHarness.ACTOR).session();
        assertEquals(SessionStatus.APPLIED, harness.reload(applied).status);
        assertEquals(5, harness.catalog.products.size());
    }

    @Test
    void imageOnlyPdfIsRejectedWithoutSession() throws Exception {
        BelegplanRejectedException e = assertThrows(BelegplanRejectedException.class, () -> create(BelegplanFixtures.imageOnly(), null));
        assertEquals("PDF_NO_TEXT_LAYER", e.code());
        assertEquals(422, e.getResponse().getStatus());
        assertTrue(e.getMessage().contains("OCR"));
        assertTrue(harness.sessions.list(harness.store.id(), 10).isEmpty());
        assertTrue(reports.stored.isEmpty());
    }

    @Test
    void textWithoutItemsIsRejectedWithReport() throws Exception {
        byte[] pdf = BelegplanFixtures.fromText("ALT NEU", "310/2/1/1 310/2/1/2");
        BelegplanRejectedException e = assertThrows(BelegplanRejectedException.class, () -> create(pdf, null));
        assertEquals("BELEGPLAN_NO_ITEMS", e.code());
        assertTrue(e.report().textLines() > 0);
        assertTrue(harness.sessions.list(harness.store.id(), 10).isEmpty());
    }

    @Test
    void garbageBytesAreUnreadable() {
        ImportException e = assertThrows(ImportException.class, () -> create("kein pdf".getBytes(StandardCharsets.UTF_8), null));
        assertEquals("PDF_UNREADABLE", e.code());
        assertEquals(422, e.getResponse().getStatus());
        assertTrue(harness.sessions.list(harness.store.id(), 10).isEmpty());
    }

    @Test
    void budgetExceededIs422PdfTooComplexAndCreatesNoSession() {
        PdfImportService tooComplex = new PdfImportService() {
            @Override
            public BelegplanParseResult parseDetailed(byte[] pdfBytes) {
                throw new at.htl.service.PdfBudgetExceededException(at.htl.service.PdfBudgetExceededException.Reason.TIME);
            }
        };
        BelegplanImportService s = new BelegplanImportService(harness.service, harness.catalog, tooComplex, reports,
                (actor, storeId, action, summary, after) -> audits.add(after));

        ImportException e = assertThrows(ImportException.class,
                () -> s.create(harness.store, "b.pdf", new byte[]{1, 2, 3}, null, ImportHarness.ACTOR));

        assertEquals("PDF_TOO_COMPLEX", e.code());
        assertEquals(422, e.getResponse().getStatus());
        assertFalse(e.getMessage().toLowerCase().contains("time"));
        assertTrue(harness.sessions.list(harness.store.id(), 10).isEmpty());
    }

    @Test
    void reportIsStoredAndAuditHasNoNames() throws Exception {
        seedStore(4, 1.99);
        ImportSession session = create(BelegplanFixtures.synthetic(4), null).session();

        assertEquals(4, service.report(session.id).itemLines());
        assertEquals(1, audits.size());
        Map<String, Object> after = audits.get(0);
        assertEquals(64, ((String) after.get("fileSha256")).length());
        assertEquals(2, after.get("pages"));
        assertFalse(after.toString().contains("Testprodukt"));
        assertThrows(ImportException.class, () -> service.report(UUID.randomUUID()));
    }

    @Test
    void auditFailureDoesNotChangeTheResult() throws Exception {
        seedStore(4, 1.99);
        ImportAuditSink failing = (actor, storeId, action, summary, after) -> {
            throw new IllegalStateException("audit down");
        };
        BelegplanImportService s = new BelegplanImportService(harness.service, harness.catalog, new PdfImportService(), reports, failing);

        BelegplanImportService.Result result = s.create(harness.store, "b.pdf", BelegplanFixtures.synthetic(4), null, ImportHarness.ACTOR);

        assertEquals(SessionStatus.OPEN, result.session().status);
    }

    @Test
    void sessionWithoutBelegplanReportHasNone() {
        ImportSession csv = harness.create(List.of(CatalogImportFixtures.row(2, "101", "Milch", 1.0, "520/1/1/1"))).session();
        assertThrows(ImportException.class, () -> service.report(csv.id));
    }
}
