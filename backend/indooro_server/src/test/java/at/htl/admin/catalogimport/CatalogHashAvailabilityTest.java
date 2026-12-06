package at.htl.admin.catalogimport;

import at.htl.model.Product;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;

/**
 * Availability is operational state: an availability change after preview or apply must neither make an import session
 * STALE nor make rollback skip the row as "edited", so the document and catalogue hashes must not cover it.
 */
class CatalogHashAvailabilityTest {

    private static Product plain() {
        return new Product(12, "Milch", 1.2, "310/1/1/1", "id-1", "S1");
    }

    private static Product withAvailability() {
        Product product = plain();
        product.setAvailability("RELOCATED");
        product.setAvailabilityReason("OUT_OF_STOCK");
        product.setRelocatedLayoutCode("520/2/3/1");
        product.setAvailabilityUpdatedAt("2026-12-06T10:15:30Z");
        return product;
    }

    @Test
    void documentHashIgnoresTheFourAvailabilityFields() {
        assertEquals(CatalogHash.document(plain()), CatalogHash.document(withAvailability()));
        assertEquals(CatalogHash.canonical(plain()), CatalogHash.canonical(withAvailability()));
    }

    @Test
    void catalogHashIgnoresTheFourAvailabilityFields() {
        assertEquals(CatalogHash.catalog(List.of(plain())), CatalogHash.catalog(List.of(withAvailability())));
    }
}
