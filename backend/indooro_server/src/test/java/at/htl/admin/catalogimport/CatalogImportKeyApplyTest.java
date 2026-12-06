package at.htl.admin.catalogimport;

import org.junit.jupiter.api.Test;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Product key in apply, stale detection and rollback (task 4.3 of add-catalog-stable-product-key). */
class CatalogImportKeyApplyTest {

    private static IncomingRow keyed(int line, String id, String name, Double price, String code, String key) {
        return new IncomingRow(line, id, name, price, code, null, key);
    }

    @Test
    void applyAdoptsKeyKeepsIdAndRollbackRestoresTheKeylessDocument() {
        ImportHarness h = new ImportHarness();
        String before = h.catalog.hash();
        List<IncomingRow> rows = List.of(keyed(2, null, "Vollmilch 1L", 1.19, "520/1/1/1", "4006381333931"));
        ImportSession s = h.create(rows).session();
        assertEquals(1, s.summary.adopted());
        assertEquals(1, s.summary.changed());

        h.apply(s, false);
        assertEquals("04006381333931", h.catalog.products.get(101).getProductKey());

        ImportSession rolled = h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertEquals(SessionStatus.ROLLED_BACK, rolled.status);
        assertNull(h.catalog.products.get(101).getProductKey());
        assertEquals(before, h.catalog.hash());
    }

    @Test
    void rollbackRestoresThePreviousKeyOfAMovedProduct() {
        ImportHarness h = new ImportHarness();
        h.catalog.products.get(101).setProductKey("AB-1");
        String before = h.catalog.hash();
        ImportSession s = h.create(List.of(keyed(2, null, "Vollmilch 1L", 1.19, "520/2/1/1", "ab-1"))).session();
        assertEquals(1, s.summary.moved());

        h.apply(s, false);
        assertEquals("520/2/1/1", h.catalog.products.get(101).getLayoutCode());
        assertEquals("AB-1", h.catalog.products.get(101).getProductKey());

        h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertEquals("520/1/1/1", h.catalog.products.get(101).getLayoutCode());
        assertEquals("AB-1", h.catalog.products.get(101).getProductKey());
        assertEquals(before, h.catalog.hash());
    }

    @Test
    void keyChangedMeanwhileMakesTheSessionStale() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(List.of(keyed(2, "101", "Vollmilch 1L", 1.19, "520/1/1/1", "AB-1"))).session();
        h.catalog.products.get(102).setProductKey("AB-1"); // somebody else took the key after the preview
        ImportException e = assertThrows(ImportException.class, () -> h.apply(s, false));
        assertEquals("SESSION_STALE", e.code());
        assertNull(h.catalog.products.get(101).getProductKey());
    }

    @Test
    void keyEditedAfterApplyIsPreservedByRollbackAndReported() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(List.of(keyed(2, null, "Vollmilch 1L", 1.19, "520/1/1/1", "AB-1"))).session();
        h.apply(s, false);
        h.catalog.products.get(101).setProductKey("AB-2"); // a manual edit after the import
        ImportSession rolled = h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertEquals("AB-2", h.catalog.products.get(101).getProductKey());
        assertTrue(rolled.rollbackResult.skipped().stream().anyMatch(x -> x.id() == 101));
    }

    @Test
    void keyIsPartOfTheDocumentHashOnlyWhenSet() {
        at.htl.model.Product plain = new at.htl.model.Product(1, "A", 1.0, "520/1/1/1", "s", "c");
        at.htl.model.Product keyedProduct = new at.htl.model.Product(1, "A", 1.0, "520/1/1/1", "s", "c");
        keyedProduct.setProductKey("K-1");
        assertTrue(!CatalogHash.document(plain).equals(CatalogHash.document(keyedProduct)));
        assertEquals(CatalogHash.sha256("1|A|1|520/1/1/1|s|c"), CatalogHash.document(plain));
    }
}
