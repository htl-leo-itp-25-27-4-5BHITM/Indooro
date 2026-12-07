package at.htl.service.offline;

import at.htl.model.Product;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch.core.SearchRequest;
import org.opensearch.client.opensearch.core.SearchResponse;
import org.opensearch.client.opensearch.core.search.Hit;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class StoreCatalogueExcerptReaderTest {

    private final OpenSearchClient client = mock(OpenSearchClient.class);
    private final StoreCatalogueExcerptReader reader = new StoreCatalogueExcerptReader();

    StoreCatalogueExcerptReaderTest() {
        reader.client = client;
        reader.indexName = "products";
    }

    /** Fakes an index with {@code total} documents with ids 1..total for the store, served in id order. */
    private void indexWith(int total) throws IOException {
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenAnswer(invocation -> {
            SearchRequest request = invocation.getArgument(0);
            int start = request.searchAfter().isEmpty() ? 0 : Integer.parseInt(request.searchAfter().get(0));
            int size = request.size() == null ? 10 : request.size();
            List<Hit<Product>> hits = new ArrayList<>();
            for (int id = start + 1; id <= Math.min(total, start + size); id++) {
                int current = id;
                Product product = new Product(current, "P" + current, 1.0, "1/1/1/1", null, "S1");
                hits.add(Hit.of(b -> b.id(String.valueOf(current)).source(product).sort(List.of(String.valueOf(current)))));
            }
            return SearchResponse.<Product>searchResponseOf(b -> b.took(1).timedOut(false)
                    .shards(s -> s.total(1).successful(1).failed(0))
                    .hits(h -> h.hits(hits)));
        });
    }

    @Test
    void availabilityFieldsOfTheStoredDocumentAreReturnedUnchanged() throws Exception {
        Product stored = new Product(1, "Brot", 1.0, "2/1/1/1", null, "S1");
        stored.setAvailability("RELOCATED");
        stored.setAvailabilityReason("OUT_OF_STOCK");
        stored.setRelocatedLayoutCode("5/2/1/1");
        stored.setAvailabilityUpdatedAt("2026-12-07T08:00:00Z");
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenReturn(
                SearchResponse.<Product>searchResponseOf(b -> b.took(1).timedOut(false)
                        .shards(sh -> sh.total(1).successful(1).failed(0))
                        .hits(h -> h.hits(List.of(Hit.<Product>of(x -> x.id("1").source(stored).sort(List.of("1"))))))));

        Product read = reader.read("S1").products().get(0);

        assertEquals("RELOCATED", read.getAvailability());
        assertEquals("OUT_OF_STOCK", read.getAvailabilityReason());
        assertEquals("5/2/1/1", read.getRelocatedLayoutCode());
        assertEquals("2/1/1/1", read.getLayoutCode());
        assertEquals("2026-12-07T08:00:00Z", read.getAvailabilityUpdatedAt());
    }

    @Test
    void singlePage() throws Exception {
        indexWith(3);
        StoreCatalogueExcerptReader.Excerpt excerpt = reader.read("S1");
        assertEquals(3, excerpt.products().size());
        assertFalse(excerpt.truncated());
        verify(client, times(1)).search(any(SearchRequest.class), eq(Product.class));
    }

    @Test
    void emptyStore() throws Exception {
        indexWith(0);
        StoreCatalogueExcerptReader.Excerpt excerpt = reader.read("S1");
        assertTrue(excerpt.products().isEmpty());
        assertFalse(excerpt.truncated());
    }

    @Test
    void exactPageBoundaries() throws Exception {
        indexWith(500);
        assertEquals(500, reader.read("S1").products().size());
        verify(client, times(2)).search(any(SearchRequest.class), eq(Product.class));

        OpenSearchClient second = mock(OpenSearchClient.class);
        reader.client = second;
        when(second.search(any(SearchRequest.class), eq(Product.class))).thenAnswer(invocation -> {
            SearchRequest request = invocation.getArgument(0);
            int start = request.searchAfter().isEmpty() ? 0 : Integer.parseInt(request.searchAfter().get(0));
            List<Hit<Product>> hits = new ArrayList<>();
            for (int id = start + 1; id <= Math.min(1000, start + request.size()); id++) {
                int current = id;
                Product product = new Product(current, "P" + current, 1.0, "1/1/1/1", null, "S1");
                hits.add(Hit.of(b -> b.id(String.valueOf(current)).source(product).sort(List.of(String.valueOf(current)))));
            }
            return SearchResponse.<Product>searchResponseOf(b -> b.took(1).timedOut(false)
                    .shards(s -> s.total(1).successful(1).failed(0)).hits(h -> h.hits(hits)));
        });
        StoreCatalogueExcerptReader.Excerpt excerpt = reader.read("S1");
        assertEquals(1000, excerpt.products().size());
        assertFalse(excerpt.truncated());
        verify(second, times(3)).search(any(SearchRequest.class), eq(Product.class));
    }

    @Test
    void twentyFullPagesFollowedByEmptyProbeIsNotTruncated() throws Exception {
        indexWith(10_000);
        StoreCatalogueExcerptReader.Excerpt excerpt = reader.read("S1");
        assertEquals(10_000, excerpt.products().size());
        assertFalse(excerpt.truncated());

        ArgumentCaptor<SearchRequest> requests = ArgumentCaptor.forClass(SearchRequest.class);
        verify(client, times(21)).search(requests.capture(), eq(Product.class));
        assertEquals(1, requests.getAllValues().get(20).size());
        assertEquals(List.of("10000"), requests.getAllValues().get(20).searchAfter());
    }

    @Test
    void twentyFullPagesFollowedByNonEmptyProbeIsTruncated() throws Exception {
        indexWith(10_001);
        StoreCatalogueExcerptReader.Excerpt excerpt = reader.read("S1");
        assertEquals(10_000, excerpt.products().size());
        assertTrue(excerpt.truncated());
        verify(client, times(21)).search(any(SearchRequest.class), eq(Product.class));
    }

    @Test
    void searchAfterIsForwardedAndRequestFiltersByStoreCodeAndSortsById() throws Exception {
        indexWith(501);
        reader.read(" S1 ");

        ArgumentCaptor<SearchRequest> requests = ArgumentCaptor.forClass(SearchRequest.class);
        verify(client, times(2)).search(requests.capture(), eq(Product.class));
        SearchRequest first = requests.getAllValues().get(0);
        SearchRequest second = requests.getAllValues().get(1);
        assertTrue(first.searchAfter().isEmpty());
        assertEquals(List.of("500"), second.searchAfter());
        assertEquals(500, first.size());
        assertEquals("products", first.index().get(0));
        assertTrue(first.query().isTerm());
        assertEquals("storeCode", first.query().term().field());
        assertEquals("S1", first.query().term().value().stringValue());
        assertEquals("id", first.sort().get(0).field().field());
        assertEquals(org.opensearch.client.opensearch._types.SortOrder.Asc, first.sort().get(0).field().order());
    }

    @Test
    void ioExceptionBecomesCatalogueUnavailable() throws Exception {
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenThrow(new IOException("down"));
        CatalogueUnavailableException e = assertThrows(CatalogueUnavailableException.class, () -> reader.read("S1"));
        assertTrue(e.getCause() instanceof IOException);
    }

    @Test
    void blankStoreCodeReadsNothing() throws Exception {
        assertTrue(reader.read(null).products().isEmpty());
        assertTrue(reader.read("  ").products().isEmpty());
        verify(client, never()).search(any(SearchRequest.class), eq(Product.class));
    }
}
