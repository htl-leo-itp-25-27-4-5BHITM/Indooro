package at.htl.service;

import at.htl.admin.catalogimport.ActiveLayoutPort;
import at.htl.model.Product;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Key rules of {@link ProductBulkService#writeAsImportSession} and the legacy {@code write}. */
class ProductBulkServiceTest {

    private static final ResolvedStore STORE = new ResolvedStore(UUID.randomUUID(), "S1");
    private static final ResolvedStore OTHER = new ResolvedStore(UUID.randomUUID(), "S2");

    private ProductBulkService service;
    private OpenSearchService opensearch;
    private ProductKeyIndex keyIndex;
    private CatalogStoreResolver resolver;

    @BeforeEach
    void setUp() throws IOException {
        service = new ProductBulkService();
        opensearch = mock(OpenSearchService.class);
        keyIndex = mock(ProductKeyIndex.class);
        resolver = mock(CatalogStoreResolver.class);
        service.openSearchService = opensearch;
        service.productKeyIndex = keyIndex;
        service.storeResolver = resolver;
        service.writeLock = new StoreWriteLock();
        service.activeLayouts = mock(ActiveLayoutPort.class);
        when(resolver.resolveOptional(any(), any())).thenReturn(null);
        when(opensearch.indexProducts(anyList())).thenAnswer(inv -> {
            List<Product> list = inv.getArgument(0);
            List<CatalogBulkResult.Row> rows = new ArrayList<>();
            for (int i = 0; i < list.size(); i++) {
                rows.add(new CatalogBulkResult.Row(i + 1, String.valueOf(list.get(i).getId()), "saved", null));
            }
            return new CatalogBulkResult("ok", list.size(), list.size(), 0, 0, rows);
        });
    }

    private static Product product(int id, String key) {
        Product p = new Product();
        p.setId(id);
        p.setName("Ware " + id);
        p.setPrice(1.0);
        p.setLayoutCode("310/1/1/1");
        p.setProductKey(key);
        return p;
    }

    @Test
    void productWithoutKeyIsWrittenAsBeforeWithoutLookup() throws IOException {
        var outcome = service.writeAsImportSession(List.of(product(1, null), product(2, "  ")), STORE);

        assertEquals(2, outcome.result().saved());
        verify(keyIndex, never()).findOwners(any(), any());
    }

    @Test
    void conflictRowFailsAndOthersAreSaved() throws IOException {
        when(keyIndex.findOwners(eq("S1"), any())).thenReturn(Map.of("AB-1", List.of(9)));

        var outcome = service.writeAsImportSession(List.of(product(1, "ab-1"), product(2, "CD-2")), STORE);

        assertEquals(1, outcome.result().saved());
        assertEquals("failed", outcome.result().rows().get(0).status());
        assertEquals("KEY_CONFLICT: Schlüssel ist bereits Produkt 9 zugeordnet.", outcome.result().rows().get(0).reason());
        assertEquals("saved", outcome.result().rows().get(1).status());
    }

    @Test
    void ambiguousOwnersNameAllIds() throws IOException {
        when(keyIndex.findOwners(eq("S1"), any())).thenReturn(Map.of("AB-1", List.of(2, 9)));

        var outcome = service.writeAsImportSession(List.of(product(1, "AB-1")), STORE);

        assertTrue(outcome.result().rows().get(0).reason().contains("2, 9"));
    }

    @Test
    void sameKeyInTwoStoresIsAllowed() throws IOException {
        when(keyIndex.findOwners(any(), any())).thenReturn(Map.of());
        Product a = product(1, "AB-1");
        a.setStoreCode("S1");
        Product b = product(2, "AB-1");
        b.setStoreCode("S2");
        when(resolver.resolveOptional(any(), eq("S1"))).thenReturn(STORE);
        when(resolver.resolveOptional(any(), eq("S2"))).thenReturn(OTHER);

        var outcome = service.write(List.of(a, b), null);

        assertEquals(2, outcome.result().saved());
    }

    @Test
    void legacyWriteRejectsInvalidKeyRowAndChecksOwnersPerRowStore() throws IOException {
        when(resolver.resolveOptional(any(), eq("S1"))).thenReturn(STORE);
        when(keyIndex.findOwners(eq("S1"), any())).thenReturn(Map.of("AB-1", List.of(9)));
        Product bad = product(1, "a b");
        Product taken = product(2, "AB-1");
        Product ok = product(3, null);
        List.of(bad, taken, ok).forEach(p -> p.setStoreCode("S1"));

        var outcome = service.write(List.of(bad, taken, ok), null);

        assertTrue(outcome.result().rows().get(0).reason().startsWith("KEY_INVALID: "));
        assertTrue(outcome.result().rows().get(1).reason().startsWith("KEY_CONFLICT: "));
        assertEquals("saved", outcome.result().rows().get(2).status());
    }

    @Test
    void normalizeKeyInPlaceCanonicalisesOrReturnsMessage() {
        Product p = product(1, "4006381333931");
        assertNull(ProductBulkService.normalizeKeyInPlace(p));
        assertEquals("04006381333931", p.getProductKey());
        assertTrue(ProductBulkService.normalizeKeyInPlace(product(2, "x".repeat(41))).startsWith("KEY_TOO_LONG: "));
    }
}
