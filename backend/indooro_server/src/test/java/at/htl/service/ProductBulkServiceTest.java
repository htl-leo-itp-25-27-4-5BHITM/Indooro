package at.htl.service;

import at.htl.admin.catalogimport.ActiveLayoutPort;
import at.htl.model.Product;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyCollection;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

/** Key checks of {@link ProductBulkService} (design decision 4 of add-catalog-stable-product-key). */
class ProductBulkServiceTest {

    private static final ResolvedStore A = new ResolvedStore(UUID.fromString("6f1c2a5e-0000-4000-8000-00000000000a"), "A");
    private static final ResolvedStore B = new ResolvedStore(UUID.fromString("6f1c2a5e-0000-4000-8000-00000000000b"), "B");
    private static final String KEY = "04006381333931";

    private OpenSearchService openSearch;
    private ProductKeyIndex keyIndex;
    private ProductBulkService service;

    @BeforeEach
    void setUp() throws IOException {
        openSearch = mock(OpenSearchService.class);
        keyIndex = mock(ProductKeyIndex.class);
        service = new ProductBulkService();
        service.openSearchService = openSearch;
        service.storeResolver = mock(CatalogStoreResolver.class);
        service.writeLock = mock(StoreWriteLock.class);
        service.productKeyIndex = keyIndex;
        service.activeLayouts = mock(ActiveLayoutPort.class);
        when(service.activeLayouts.find(any())).thenReturn(Optional.empty());
        when(service.writeLock.acquireWriter(any())).thenReturn(mock(StoreWriteLock.Ticket.class));
        when(keyIndex.findOwners(any(), anyCollection())).thenReturn(Map.of());
        when(openSearch.indexProducts(anyList())).thenAnswer(invocation -> {
            List<Product> written = invocation.getArgument(0);
            List<CatalogBulkResult.Row> rows = new ArrayList<>();
            for (int i = 0; i < written.size(); i++) {
                rows.add(new CatalogBulkResult.Row(i + 1, String.valueOf(written.get(i).getId()), "saved", null));
            }
            return CatalogBulkResult.fromRows(rows);
        });
    }

    private static Product product(int id, String key) {
        Product product = new Product(id, "Ware " + id, 1.0, "310/1/1/1");
        product.setProductKey(key);
        return product;
    }

    @Test
    void productsWithoutKeyNeverTouchTheKeyIndex() throws IOException {
        ProductBulkService.Outcome outcome = service.writeChecked(List.of(product(1, null), product(2, "  ")), A);

        assertEquals(2, outcome.result().saved());
        verifyNoInteractions(keyIndex);
    }

    @Test
    void invalidKeyAndWrongCheckDigitFailTheRowOthersAreSaved() throws IOException {
        ProductBulkService.Outcome outcome = service.writeChecked(
                List.of(product(1, "a b"), product(2, "4006381333932"), product(3, KEY)), A);

        assertEquals(1, outcome.result().saved());
        assertEquals(2, outcome.result().failed());
        assertTrue(outcome.result().rows().get(0).reason().startsWith("KEY_INVALID: "));
        assertTrue(outcome.result().rows().get(1).reason().startsWith("KEY_CHECKDIGIT: "));
        assertEquals("saved", outcome.result().rows().get(2).status());
    }

    @Test
    void keyIsWrittenInCanonicalForm() throws IOException {
        service.writeChecked(List.of(product(1, "4006381333931"), product(2, "ab-1")), A);

        ArgumentCaptor<List<Product>> captor = ArgumentCaptor.forClass(List.class);
        verify(openSearch).indexProducts(captor.capture());
        assertEquals(KEY, captor.getValue().get(0).getProductKey());
        assertEquals("AB-1", captor.getValue().get(1).getProductKey());
    }

    @Test
    void keyOwnedByAnotherProductFailsTheRowNamingTheOwner() throws IOException {
        when(keyIndex.findOwners(eq("A"), anyCollection())).thenReturn(Map.of(KEY, List.of(1)));

        ProductBulkService.Outcome outcome = service.writeChecked(
                List.of(product(5, "x-1"), product(2, KEY), product(6, "x-2")), A);

        assertEquals(2, outcome.result().saved());
        assertEquals(1, outcome.result().failed());
        String reason = outcome.result().rows().get(1).reason();
        assertTrue(reason.startsWith("KEY_CONFLICT: "), reason);
        assertTrue(reason.contains("Produkt 1"), reason);
        verify(openSearch).indexProducts(argThatSize(2));
    }

    @Test
    void ownerWithTheSameIdIsNotAConflict() throws IOException {
        when(keyIndex.findOwners(eq("A"), anyCollection())).thenReturn(Map.of(KEY, List.of(7)));

        ProductBulkService.Outcome outcome = service.writeChecked(List.of(product(7, KEY)), A);

        assertEquals(1, outcome.result().saved());
    }

    @Test
    void severalOwnersAreAlwaysAConflict() throws IOException {
        when(keyIndex.findOwners(eq("A"), anyCollection())).thenReturn(Map.of(KEY, List.of(7, 8)));

        ProductBulkService.Outcome outcome = service.writeChecked(List.of(product(7, KEY)), A);

        assertEquals(1, outcome.result().failed());
        assertTrue(outcome.result().rows().get(0).reason().startsWith("KEY_CONFLICT: "));
    }

    @Test
    void sameKeyInTwoStoresIsAllowed() throws IOException {
        when(keyIndex.findOwners(eq("A"), anyCollection())).thenReturn(Map.of(KEY, List.of(1)));
        when(keyIndex.findOwners(eq("B"), anyCollection())).thenReturn(Map.of());

        assertEquals(1, service.writeChecked(List.of(product(1, KEY)), A).result().saved());
        assertEquals(1, service.writeChecked(List.of(product(7, KEY)), B).result().saved());
    }

    @Test
    void sameKeyTwiceInOneRequestFailsBothRows() throws IOException {
        ProductBulkService.Outcome outcome = service.writeChecked(
                List.of(product(1, KEY), product(2, "4006381333931"), product(3, "other")), A);

        assertEquals(1, outcome.result().saved());
        assertEquals(2, outcome.result().failed());
        assertTrue(outcome.result().rows().get(0).reason().startsWith("KEY_DUPLICATE_IN_FILE: "));
        assertTrue(outcome.result().rows().get(1).reason().startsWith("KEY_DUPLICATE_IN_FILE: "));
    }

    @Test
    void lookupFailureAnswersTransportFailureAndWritesNothing() throws IOException {
        when(keyIndex.findOwners(any(), anyCollection())).thenThrow(new IOException("down"));

        ProductBulkService.Outcome outcome = service.writeChecked(List.of(product(1, KEY), product(2, null)), A);

        assertTrue(outcome.transportFailed());
        assertEquals(2, outcome.result().unknown());
        verify(openSearch, never()).indexProducts(anyList());
    }

    @Test
    void importSessionWriteChecksOwnersToo() throws IOException {
        when(keyIndex.findOwners(eq("A"), anyCollection())).thenReturn(Map.of(KEY, List.of(1)));

        ProductBulkService.Outcome outcome = service.writeAsImportSession(List.of(product(2, KEY)), A);

        assertEquals(1, outcome.result().failed());
        assertTrue(outcome.result().rows().get(0).reason().startsWith("KEY_CONFLICT: "));
    }

    @Test
    void legacyWriteRejectsInvalidKeysButSkipsTheOwnerCheck() throws IOException {
        ProductBulkService.Outcome outcome = service.write(List.of(product(1, "a b"), product(2, KEY)), A);

        assertEquals(1, outcome.result().saved());
        assertFalse(outcome.result().rows().get(0).reason().isBlank());
        verifyNoInteractions(keyIndex);
    }

    private static List<Product> argThatSize(int size) {
        return org.mockito.ArgumentMatchers.argThat(list -> list != null && list.size() == size);
    }
}
