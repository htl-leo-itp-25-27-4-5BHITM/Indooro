package at.htl.admin.catalogimport;

import at.htl.model.Product;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.stream.Collectors;

import static at.htl.admin.catalogimport.CatalogImportFixtures.catalog;
import static at.htl.admin.catalogimport.CatalogImportFixtures.checker;
import static at.htl.admin.catalogimport.CatalogImportFixtures.row;
import static at.htl.admin.catalogimport.CatalogImportFixtures.rows;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class CatalogImportPlannerTest {

    private static ImportPlan plan(List<IncomingRow> rows, List<Product> existing) {
        return CatalogImportPlanner.plan(rows, existing, checker());
    }

    private static PlannedRow byLine(ImportPlan plan, int line) {
        return plan.rows().stream().filter(r -> r.sourceLine() == line && r.action() != ImportAction.MISSING)
                .findFirst().orElseThrow();
    }

    @Test
    void sameFileTwiceIsAllUnchanged() {
        ImportPlan plan = plan(rows("rows-unchanged.json"), catalog());
        assertEquals(10, plan.summary().unchanged());
        assertEquals(0, plan.summary().newCount() + plan.summary().changed() + plan.summary().missing() + plan.summary().rejected());
        assertEquals("format", plan.summary().fachReiheChecked());
    }

    @Test
    void updatedFileHasNewChangedUnchangedMissing() {
        ImportPlan plan = plan(rows("rows-updated.json"), catalog());
        ImportSummary summary = plan.summary();
        assertEquals(2, summary.newCount());
        assertEquals(3, summary.changed());
        assertEquals(2, summary.unchanged());
        assertEquals(5, summary.missing());
        assertEquals(0, summary.rejected());
        PlannedRow changed = byLine(plan, 4);
        assertEquals(ImportAction.CHANGED, changed.action());
        assertEquals(0.89, changed.before().getPrice());
        assertEquals(0.99, changed.payload().price());
        assertEquals(201, byLine(plan, 7).productId());
        List<Integer> missing = plan.rows().stream().filter(r -> r.action() == ImportAction.MISSING).map(PlannedRow::productId).toList();
        assertEquals(List.of(106, 107, 108, 109, 110), missing);
        assertTrue(plan.rows().stream().filter(r -> r.action() == ImportAction.MISSING).allMatch(r -> r.before() != null));
    }

    @Test
    void priceIsComparedInCents() {
        List<Product> existing = catalog();
        List<IncomingRow> rows = new ArrayList<>(rows("rows-unchanged.json"));
        rows.set(0, row(2, "101", "Vollmilch 1L", 1.1900001, "520/1/1/1"));
        ImportPlan plan = plan(rows, existing);
        assertEquals(ImportAction.UNCHANGED, byLine(plan, 2).action());
        rows.set(0, row(2, "101", "Vollmilch 1L", 1.20, "520/1/1/1"));
        assertEquals(ImportAction.CHANGED, byLine(plan(rows, existing), 2).action());
    }

    @Test
    void everyReasonCodeIsReportedWithGermanText() {
        List<Product> existing = catalog();
        existing.add(new Product(111, "Vollmilch 1L", 1.19, "520/1/1/1", CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        ImportPlan plan = plan(rows("rows-invalid.json"), existing);
        Map<Integer, ReasonCode> byLine = plan.rows().stream().filter(r -> r.action() == ImportAction.REJECTED)
                .collect(Collectors.toMap(PlannedRow::sourceLine, r -> r.reason().code(), (a, b) -> a));
        assertEquals(ReasonCode.ID_INVALID, byLine.get(2));
        assertEquals(ReasonCode.ID_DUPLICATE_IN_FILE, byLine.get(3));
        assertEquals(ReasonCode.ID_DUPLICATE_IN_FILE, byLine.get(4));
        assertEquals(ReasonCode.ID_AMBIGUOUS, byLine.get(5));
        assertEquals(ReasonCode.NAME_EMPTY, byLine.get(6));
        assertEquals(ReasonCode.NAME_TOO_LONG, byLine.get(7));
        assertEquals(ReasonCode.PRICE_MISSING, byLine.get(8));
        assertEquals(ReasonCode.PRICE_INVALID, byLine.get(9));
        assertEquals(ReasonCode.LAYOUT_CODE_FORMAT, byLine.get(10));
        assertEquals(ReasonCode.FACH_OUT_OF_RANGE, byLine.get(11));
        assertEquals(ReasonCode.REIHE_OUT_OF_RANGE, byLine.get(12));
        assertEquals(ReasonCode.SHELF_NOT_FOUND, byLine.get(13));
        assertEquals(ReasonCode.SHELF_LABEL_MISMATCH, byLine.get(14));
        assertEquals(13, plan.summary().rejected());
        assertEquals(2, plan.summary().reasons().get("ID_DUPLICATE_IN_FILE"));
        assertTrue(plan.rows().stream().filter(r -> r.reason() != null).allMatch(r -> !r.reason().text().isBlank()));
        assertTrue(byLine(plan, 13).reason().text().contains("999/1"));
    }

    @Test
    void prefixOfACategoryIsNotAShelf() {
        ImportPlan plan = plan(List.of(row(2, "500", "Test", 1.0, "31/1/1/1")), List.of());
        assertEquals(ReasonCode.SHELF_NOT_FOUND, plan.rows().get(0).reason().code());
    }

    @Test
    void rowWithoutIdAdoptsTheUniqueMatchByNameAndLayoutCode() {
        List<IncomingRow> rows = rows("rows-unchanged.json").stream()
                .map(r -> new IncomingRow(r.line(), null, r.name(), r.price(), r.layoutCode(), null)).toList();
        ImportPlan plan = plan(rows, catalog());
        assertEquals(10, plan.summary().unchanged());
        assertEquals(0, plan.summary().newCount());
        assertEquals(101, byLine(plan, 2).productId());
    }

    @Test
    void adoptionComparesNfcNormalisedTrimmedNames() {
        List<Product> existing = List.of(new Product(7, "Café Creme", 1.0, "520/1/1/1", "s", "c"));
        ImportPlan plan = plan(List.of(row(2, null, "  Café Creme ", 1.0, "520/1/1/1")), existing);
        assertEquals(ImportAction.UNCHANGED, plan.rows().get(0).action());
        assertEquals(7, plan.rows().get(0).productId());
    }

    @Test
    void changedNameOfAnIdLessRowIsNewAndTheOldProductIsMissing() {
        List<IncomingRow> rows = List.of(row(2, null, "Vollmilch 3,5% 1L", 1.19, "520/1/1/1"));
        ImportPlan plan = plan(rows, catalog());
        assertEquals(1, plan.summary().newCount());
        assertEquals(10, plan.summary().missing());
        assertEquals(111, plan.rows().get(0).productId());
    }

    @Test
    void newIdsStartAboveTheLargestIdInStoreAndFileInRowOrder() {
        List<IncomingRow> rows = List.of(
                row(2, null, "Neu A", 1.0, "520/1/3/1"),
                row(3, "500", "Explizit", 1.0, "520/1/3/2"),
                row(4, null, "Neu B", 1.0, "520/1/3/3"));
        ImportPlan plan = plan(rows, catalog());
        assertEquals(501, byLine(plan, 2).productId());
        assertEquals(500, byLine(plan, 3).productId());
        assertEquals(502, byLine(plan, 4).productId());
    }

    @Test
    void identicalIdLessRowsInTheFileAreTwoNewProductsWhenNothingMatches() {
        ImportPlan plan = plan(List.of(row(2, null, "Doppelt", 1.0, "520/1/3/1"), row(3, null, "Doppelt", 1.0, "520/1/3/1")), List.of());
        assertEquals(2, plan.summary().newCount());
        assertEquals(1, plan.rows().get(0).productId());
        assertEquals(2, plan.rows().get(1).productId());
    }

    @Test
    void twoIdLessRowsAdoptingTheSameProductAreRejectedAsDuplicates() {
        ImportPlan plan = plan(List.of(row(2, null, "Vollmilch 1L", 1.19, "520/1/1/1"), row(3, null, "Vollmilch 1L", 1.19, "520/1/1/1")), catalog());
        assertEquals(2, plan.summary().reasons().get("ID_DUPLICATE_IN_FILE"));
        assertEquals(0, plan.summary().missing() - 9, "product 101 stays referenced, only the other nine are missing");
    }

    @Test
    void rejectedRowNeverMakesItsProductMissing() {
        List<IncomingRow> rows = List.of(row(2, "101", "Vollmilch 1L", -5.0, "520/1/1/1"));
        ImportPlan plan = plan(rows, catalog().subList(0, 2));
        assertEquals(1, plan.summary().rejected());
        assertEquals(1, plan.summary().missing());
        assertEquals(102, plan.rows().stream().filter(r -> r.action() == ImportAction.MISSING).findFirst().orElseThrow().productId());
    }

    @Test
    void idsOutOfRangeAndNonIntegersAreInvalid() {
        for (String id : List.of("0", "-3", "2147483648", "1.5", "A1", "12345678901")) {
            ImportPlan plan = plan(List.of(row(2, id, "X", 1.0, "520/1/1/1")), List.of());
            assertEquals(ReasonCode.ID_INVALID, plan.rows().get(0).reason().code(), id);
        }
        ImportPlan max = plan(List.of(row(2, "2147483647", "X", 1.0, "520/1/1/1")), List.of());
        assertEquals(ImportAction.NEW, max.rows().get(0).action());
    }

    @Test
    void rowOrderDoesNotChangeTheSummaryOfIdBearingRows() {
        List<IncomingRow> original = rows("rows-updated.json");
        ImportSummary expected = plan(original, catalog()).summary();
        Random random = new Random(42);
        for (int i = 0; i < 20; i++) {
            List<IncomingRow> shuffled = new ArrayList<>(original);
            Collections.shuffle(shuffled, random);
            assertEquals(expected, plan(shuffled, catalog()).summary());
        }
    }

    @Test
    void priceIsRoundedToCentsInThePayload() {
        ImportPlan plan = plan(List.of(row(2, "1", "X", 1.005, "520/1/1/1")), List.of());
        assertNotNull(plan.rows().get(0).payload());
        assertEquals(1.01, plan.rows().get(0).payload().price());
        assertNull(plan.rows().get(0).reason());
    }

    @Test
    void ambiguousRowProtectsItsCandidatesFromMissing() {
        List<Product> existing = new ArrayList<>();
        existing.add(new Product(111, "Vollmilch 1L", 1.19, "520/1/1/1", CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        existing.add(new Product(112, "Vollmilch 1L", 1.19, "520/1/1/1", CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        existing.add(new Product(113, "Anderes", 1.0, "520/1/1/1", CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        ImportPlan plan = plan(List.of(row(2, null, "Vollmilch 1L", 1.19, "520/1/1/1")), existing);
        assertEquals(ReasonCode.ID_AMBIGUOUS, plan.rows().get(0).reason().code());
        List<Integer> missing = plan.rows().stream().filter(r -> r.action() == ImportAction.MISSING).map(PlannedRow::productId).toList();
        assertEquals(List.of(113), missing, "111 and 112 occur in a rejected row and must not be MISSING");
    }

    // ---- hooks of add-belegplan-pdf-catalog-import

    @Test
    void preRejectionRejectsTheRowButKeepsItsIdSeen() {
        List<IncomingRow> incoming = List.of(row(2, "101", "Vollmilch 1L", 1.19, "520/1/1/1"));
        ImportPlan plan = CatalogImportPlanner.plan(incoming, catalog(), checker(),
                Map.of(0, new Reason(ReasonCode.BELEGPLAN_POS_MISMATCH, "Zeile 3: Marke passt nicht.")), null);
        assertEquals(ImportAction.REJECTED, plan.rows().get(0).action());
        assertEquals(ReasonCode.BELEGPLAN_POS_MISMATCH, plan.rows().get(0).reason().code());
        assertTrue(plan.rows().stream().noneMatch(r -> r.action() == ImportAction.MISSING && r.productId() == 101));
    }

    @Test
    void duplicateIdStillWinsOverPreRejection() {
        List<IncomingRow> incoming = List.of(row(2, "101", "A", 1.0, "520/1/1/1"), row(3, "101", "B", 1.0, "520/1/1/2"));
        ImportPlan plan = CatalogImportPlanner.plan(incoming, catalog(), checker(),
                Map.of(0, new Reason(ReasonCode.BELEGPLAN_NO_HEADER, "x")), null);
        assertEquals(ReasonCode.ID_DUPLICATE_IN_FILE, plan.rows().get(0).reason().code());
    }

    @Test
    void missingScopeLimitsMissingToTheCoveredShelves() {
        ImportPlan whole = plan(List.of(), catalog());
        ImportPlan scoped = CatalogImportPlanner.plan(List.of(), catalog(), checker(), Map.of(), List.of("520/1"));
        assertTrue(whole.summary().missing() > scoped.summary().missing());
        assertEquals(2, scoped.summary().missing());
        assertTrue(scoped.rows().stream().allMatch(r -> r.payload().layoutCode().startsWith("520/1/")));
    }
}
