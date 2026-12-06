package at.htl.admin.catalogimport;

import at.htl.model.Product;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;

import static at.htl.admin.catalogimport.CatalogImportFixtures.checker;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** One test per branch of design decision 5 of add-catalog-stable-product-key. */
class CatalogImportPlannerKeyTest {

    private static final String EAN = "4006381333931";
    private static final String EAN_CANONICAL = "04006381333931";

    private static Product product(int id, String name, String code, String key) {
        Product p = new Product(id, name, 1.0, code, CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE);
        p.setProductKey(key);
        return p;
    }

    private static IncomingRow row(int line, String id, String name, String code, String key) {
        return new IncomingRow(line, id, name, 1.0, code, null, key);
    }

    private static ImportPlan plan(List<IncomingRow> rows, List<Product> existing) {
        return CatalogImportPlanner.plan(rows, existing, checker());
    }

    private static PlannedRow line(ImportPlan plan, int line) {
        return plan.rows().stream().filter(r -> r.sourceLine() == line && r.action() != ImportAction.MISSING).findFirst().orElseThrow();
    }

    private static List<Product> catalog() {
        return new ArrayList<>(List.of(
                product(1, "Milch", "520/1/1/1", EAN_CANONICAL),
                product(2, "Joghurt", "520/2/1/1", null),
                product(3, "Butter", "520/1/1/2", null),
                product(4, "Butter", "520/2/2/1", null)));
    }

    @Test
    void ownerWithSameIdOrNoIdIsUnchanged() {
        ImportPlan plan = plan(List.of(row(1, "1", "Milch", "520/1/1/1", EAN), row(2, null, "Milch", "520/1/1/1", "4006381333931")), catalog());
        // both rows name the same key: duplicate in file
        assertEquals(ReasonCode.KEY_DUPLICATE_IN_FILE, line(plan, 1).reason().code());
        ImportPlan single = plan(List.of(row(1, null, "Milch", "520/1/1/1", EAN)), catalog());
        assertEquals(ImportAction.UNCHANGED, line(single, 1).action());
        assertEquals(1, line(single, 1).productId());
        ImportPlan withId = plan(List.of(row(1, "1", "Milch", "520/1/1/1", EAN_CANONICAL)), catalog());
        assertEquals(ImportAction.UNCHANGED, line(withId, 1).action());
    }

    @Test
    void ownerWithOtherIdIsKeyIdMismatchAndOwnerIsNotMissing() {
        ImportPlan plan = plan(List.of(row(1, "99", "Milch", "520/1/1/1", EAN)), catalog());
        assertEquals(ReasonCode.KEY_ID_MISMATCH, line(plan, 1).reason().code());
        assertTrue(line(plan, 1).reason().text().contains("1") && line(plan, 1).reason().text().contains("99"));
        assertTrue(plan.rows().stream().noneMatch(r -> r.action() == ImportAction.MISSING && r.productId() == 1));
    }

    @Test
    void keyIdMismatchAlsoProtectsTheProductNamedByTheRowId() {
        ImportPlan plan = plan(List.of(row(1, "2", "Milch", "520/1/1/1", EAN)), catalog());
        assertEquals(ReasonCode.KEY_ID_MISMATCH, line(plan, 1).reason().code());
        assertTrue(plan.rows().stream().noneMatch(r -> r.action() == ImportAction.MISSING && r.productId() == 2));
    }

    @Test
    void noOwnerWithExistingIdWithoutKeyAttachesKey() {
        ImportPlan plan = plan(List.of(row(1, "2", "Joghurt", "520/2/1/1", "ab-12")), catalog());
        PlannedRow r = line(plan, 1);
        assertEquals(ImportAction.CHANGED, r.action());
        assertEquals("AB-12", r.payload().productKey());
        assertEquals(List.of("productKey"), CatalogImportPlanner.changedFields(r.before(), r.payload()));
        assertEquals(1, plan.summary().adopted());
        assertEquals(0, plan.summary().moved());
    }

    @Test
    void noOwnerWithIdOfProductWithOtherKeyIsKeyIdMismatch() {
        ImportPlan plan = plan(List.of(row(1, "1", "Milch", "520/1/1/1", "OTHER-1")), catalog());
        assertEquals(ReasonCode.KEY_ID_MISMATCH, line(plan, 1).reason().code());
    }

    @Test
    void noOwnerWithUnknownIdIsNewWithThatId() {
        ImportPlan plan = plan(List.of(row(1, "50", "Quark", "520/2/1/1", "Q-1")), catalog());
        assertEquals(ImportAction.NEW, line(plan, 1).action());
        assertEquals(50, line(plan, 1).productId());
    }

    @Test
    void noOwnerNoIdAdoptsUniqueKeylessProductByNameAndCode() {
        ImportPlan plan = plan(List.of(row(1, null, "Joghurt", "520/2/1/1", "J-1")), catalog());
        PlannedRow r = line(plan, 1);
        assertEquals(ImportAction.CHANGED, r.action());
        assertEquals(2, r.productId());
        assertEquals(1, plan.summary().adopted());
    }

    @Test
    void noOwnerNoIdWithTwoCandidatesIsAmbiguousAndNotMissing() {
        List<Product> existing = catalog();
        existing.set(3, product(4, "Butter", "520/1/1/2", null));
        ImportPlan plan = plan(List.of(row(1, null, "Butter", "520/1/1/2", "B-1")), existing);
        assertEquals(ReasonCode.ID_AMBIGUOUS, line(plan, 1).reason().code());
        assertTrue(plan.rows().stream().noneMatch(r -> r.action() == ImportAction.MISSING && (r.productId() == 3 || r.productId() == 4)));
    }

    @Test
    void noOwnerNoIdNoCandidateIsNewWithNextId() {
        ImportPlan plan = plan(List.of(row(1, null, "Quark", "520/2/1/1", "Q-1")), catalog());
        assertEquals(ImportAction.NEW, line(plan, 1).action());
        assertEquals(5, line(plan, 1).productId());
        assertEquals("Q-1", line(plan, 1).payload().productKey());
    }

    @Test
    void keyTwiceInFileRejectsEveryOccurrence() {
        ImportPlan plan = plan(List.of(row(1, null, "A", "520/2/1/1", "X-1"), row(2, null, "B", "520/1/1/2", "x-1")), catalog());
        assertEquals(ReasonCode.KEY_DUPLICATE_IN_FILE, line(plan, 1).reason().code());
        assertEquals(ReasonCode.KEY_DUPLICATE_IN_FILE, line(plan, 2).reason().code());
    }

    @Test
    void invalidKeysAreRejectedWithTheirCodes() {
        ImportPlan plan = plan(List.of(row(1, null, "A", "520/2/1/1", "a b"), row(2, null, "B", "520/1/1/2", "4006381333932"),
                row(3, null, "C", "520/2/2/1", "x".repeat(41))), catalog());
        assertEquals(ReasonCode.KEY_INVALID, line(plan, 1).reason().code());
        assertEquals(ReasonCode.KEY_CHECKDIGIT, line(plan, 2).reason().code());
        assertEquals(ReasonCode.KEY_TOO_LONG, line(plan, 3).reason().code());
    }

    @Test
    void absentKeyKeepsStoredKeyAndKeyedProductIsNotMissing() {
        ImportPlan byId = plan(List.of(row(1, "1", "Milch", "520/1/1/1", null)), catalog());
        assertEquals(ImportAction.UNCHANGED, line(byId, 1).action());
        assertEquals(EAN_CANONICAL, line(byId, 1).payload().productKey());
        ImportPlan byName = plan(List.of(row(1, null, "Milch", "520/1/1/1", "")), catalog());
        assertEquals(ImportAction.UNCHANGED, line(byName, 1).action());
        // product 1 only appears via its key: not missing
        ImportPlan byKeyOnly = plan(List.of(row(1, null, "Milch neu", "520/1/1/1", EAN)), catalog());
        assertTrue(byKeyOnly.rows().stream().noneMatch(r -> r.action() == ImportAction.MISSING && r.productId() == 1));
    }

    @Test
    void movedShelfIsChangedWithLayoutCodeAndKeepsId() {
        ImportPlan plan = plan(List.of(row(1, null, "Milch", "520/2/2/1", EAN)), catalog());
        PlannedRow r = line(plan, 1);
        assertEquals(ImportAction.CHANGED, r.action());
        assertEquals(1, r.productId());
        assertEquals(List.of("layoutCode"), CatalogImportPlanner.changedFields(r.before(), r.payload()));
        assertEquals(1, plan.summary().moved());
        assertEquals(0, plan.summary().adopted());
    }

    @Test
    void ambiguousOwnersAreKeyConflict() {
        List<Product> existing = catalog();
        existing.set(1, product(2, "Joghurt", "520/2/1/1", EAN_CANONICAL));
        ImportPlan plan = plan(List.of(row(1, null, "Milch", "520/1/1/1", EAN)), existing);
        assertEquals(ReasonCode.KEY_CONFLICT, line(plan, 1).reason().code());
        assertNull(line(plan, 1).productId());
    }

    @Test
    void rowsWithoutKeyBehaveAsBefore() {
        ImportPlan plan = plan(List.of(row(1, "2", "Joghurt", "520/2/1/1", null)), catalog());
        assertEquals(ImportAction.UNCHANGED, line(plan, 1).action());
        assertEquals(0, plan.summary().adopted() + plan.summary().moved());
    }
}
