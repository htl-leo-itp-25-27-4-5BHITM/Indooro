package at.htl.admin.catalogimport;

import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.util.List;

import static at.htl.admin.catalogimport.CatalogImportFixtures.row;
import static at.htl.admin.catalogimport.CatalogImportFixtures.rows;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class CatalogImportRollbackTest {

    @Test
    void rollbackRestoresTheCatalogueByHash() {
        ImportHarness h = new ImportHarness();
        String before = h.catalog.hash();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.apply(s, true);
        assertFalse(before.equals(h.catalog.hash()));
        ImportSession rolled = h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertEquals(SessionStatus.ROLLED_BACK, rolled.status);
        assertEquals(before, h.catalog.hash());
        assertEquals(3 + 5, rolled.rollbackResult.restored());
        assertEquals(2, rolled.rollbackResult.deleted());
        assertTrue(rolled.rollbackResult.skipped().isEmpty());
        assertFalse(h.lock.isLocked(h.store.id()));
    }

    @Test
    void repeatedRollbackReturnsTheStoredResult() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.apply(s, false);
        h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        int calls = h.catalog.upsertCalls + h.catalog.deleteCalls;
        ImportSession again = h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertEquals(SessionStatus.ROLLED_BACK, again.status);
        assertEquals(calls, h.catalog.upsertCalls + h.catalog.deleteCalls);
    }

    @Test
    void productEditedAfterApplyIsPreservedAndReported() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.apply(s, false);
        h.catalog.products.get(104).setStoreId("other-id"); // a stored field outside the import columns
        h.catalog.products.get(105).setName("Aepfel 1kg Bio"); // manual edit
        ImportSession rolled = h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertEquals(2, rolled.rollbackResult.skipped().size());
        assertEquals(List.of(104, 105), rolled.rollbackResult.skipped().stream().map(RollbackResult.Skipped::id).sorted().toList());
        assertEquals("Aepfel 1kg Bio", h.catalog.products.get(105).getName());
        assertEquals(0.89, h.catalog.products.get(103).getPrice(), "unchanged product is restored");
        assertFalse(h.catalog.products.containsKey(201), "created products are removed");
    }

    @Test
    void createdProductThatWasEditedIsNotDeleted() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.apply(s, false);
        h.catalog.products.get(201).setPrice(9.99);
        ImportSession rolled = h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertTrue(h.catalog.products.containsKey(201));
        assertEquals(1, rolled.rollbackResult.deleted());
        assertEquals(201, rolled.rollbackResult.skipped().get(0).id());
    }

    @Test
    void removedProductThatWasRecreatedIsNotOverwritten() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.apply(s, true);
        h.catalog.products.put(110, new at.htl.model.Product(110, "Neu angelegt", 1.0, "110/1/1/1", CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        ImportSession rolled = h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertEquals("Neu angelegt", h.catalog.products.get(110).getName());
        assertEquals(List.of(110), rolled.rollbackResult.skipped().stream().map(RollbackResult.Skipped::id).toList());
    }

    @Test
    void onlyTheNewestAppliedSessionCanBeRolledBack() {
        ImportHarness h = new ImportHarness();
        ImportSession first = h.create(rows("rows-updated.json")).session();
        h.apply(first, false);
        h.clock.advance(Duration.ofMinutes(5));
        ImportSession second = h.create(List.of(row(2, "101", "Vollmilch 1L", 1.29, "520/1/1/1"))).session();
        h.apply(second, false);
        ImportException e = assertThrows(ImportException.class, () -> h.service.rollback(h.store, first.id, ImportHarness.ACTOR));
        assertEquals(409, e.getResponse().getStatus());
        assertEquals("NOT_NEWEST_SESSION", e.code());
        h.service.rollback(h.store, second.id, ImportHarness.ACTOR);
        assertEquals(1.19, h.catalog.products.get(101).getPrice());
    }

    @Test
    void openSessionCannotBeRolledBack() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        assertEquals("SESSION_NOT_ROLLBACKABLE", assertThrows(ImportException.class,
                () -> h.service.rollback(h.store, s.id, ImportHarness.ACTOR)).code());
    }

    @Test
    void rollbackOfAPartialSessionFirstReconcilesUnknownRows() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(List.of(row(2, null, "Neu", 1.0, "520/1/3/1"))).session();
        h.catalog.commitThenUnknown = 1;
        h.apply(s, false);
        assertEquals(SessionStatus.APPLY_PARTIAL, h.reload(s).status);
        ImportSession rolled = h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertEquals(1, rolled.rollbackResult.deleted());
        assertEquals(10, h.catalog.products.size());
    }

    @Test
    void inconclusiveReconcileBlocksRollback() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(List.of(row(2, null, "Neu", 1.0, "520/1/3/1"))).session();
        h.catalog.commitThenUnknown = 1;
        h.apply(s, false);
        h.catalog.readsFail = true;
        ImportException e = assertThrows(ImportException.class, () -> h.service.rollback(h.store, s.id, ImportHarness.ACTOR));
        assertEquals(503, e.getResponse().getStatus());
        assertSame(SessionStatus.APPLY_PARTIAL, h.reload(s).status);
        assertFalse(h.lock.isLocked(h.store.id()));
    }

    @Test
    void ordinaryWritersAreBlockedDuringRollback() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.apply(s, false);
        int[] status = new int[1];
        h.catalog.beforeWrite = () -> {
            try (var t = h.lock.acquireWriter(h.store.id())) {
                status[0] = 200;
            } catch (jakarta.ws.rs.WebApplicationException e) {
                status[0] = e.getResponse().getStatus();
            }
        };
        h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertEquals(409, status[0]);
    }
}
