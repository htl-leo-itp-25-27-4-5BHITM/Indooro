package at.htl.service;

import at.htl.model.Product;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.Result;
import org.opensearch.client.opensearch.core.BulkRequest;
import org.opensearch.client.opensearch.core.BulkResponse;
import org.opensearch.client.opensearch.core.IndexRequest;
import org.opensearch.client.opensearch.core.IndexResponse;
import org.opensearch.client.opensearch.core.SearchRequest;
import org.opensearch.client.opensearch.core.SearchResponse;
import org.opensearch.client.opensearch.core.bulk.BulkResponseItem;
import org.opensearch.client.opensearch.core.search.Hit;
import org.opensearch.client.opensearch.core.search.TotalHitsRelation;

import java.io.IOException;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Whole-document writes keep stored availability and ignore availability fields of the request (mocked client). */
class OpenSearchCarryOverAvailabilityTest {

    private OpenSearchClient client;
    private OpenSearchService service;

    @BeforeEach
    void setUp() {
        client = mock(OpenSearchClient.class);
        service = new OpenSearchService();
        service.client = client;
        service.indexName = "products";
    }

    private static Product product(int id, String storeCode) {
        return new Product(id, "Milch", 1.2, "310/1/1/1", storeCode == null ? null : "id-" + storeCode, storeCode);
    }

    private static Product stored(int id, String availability, String reason, String target, String at) {
        Product stored = product(id, "S1");
        stored.setAvailability(availability);
        stored.setAvailabilityReason(reason);
        stored.setRelocatedLayoutCode(target);
        stored.setAvailabilityUpdatedAt(at);
        return stored;
    }

    private void storedDocuments(Product... documents) throws IOException {
        List<Hit<Product>> hits = java.util.Arrays.stream(documents)
                .map(doc -> Hit.<Product>of(h -> h.id("S1:" + doc.getId()).source(doc))).toList();
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenReturn(
                SearchResponse.searchResponseOf(b -> b.took(1).timedOut(false)
                        .shards(s -> s.total(1).successful(1).failed(0))
                        .hits(h -> h.total(t -> t.value(hits.size()).relation(TotalHitsRelation.Eq)).hits(hits))));
    }

    private void indexAnswers() throws IOException {
        when(client.index(any(IndexRequest.class))).thenReturn(IndexResponse.of(i -> i.index("products").id("1")
                .version(1L).seqNo(0L).primaryTerm(1L).result(Result.Updated).shards(sh -> sh.total(1).successful(1).failed(0))));
    }

    @Test
    void indexProductCopiesStoredFieldsAndIgnoresRequestValues() throws IOException {
        storedDocuments(stored(12, "RELOCATED", null, "520/2/3/1", "2026-12-01T08:00:00Z"));
        indexAnswers();
        Product incoming = product(12, "S1");
        incoming.setAvailability("UNAVAILABLE");
        incoming.setAvailabilityReason("OUT_OF_STOCK");

        service.indexProduct(incoming);

        ArgumentCaptor<IndexRequest<Product>> captor = ArgumentCaptor.forClass(IndexRequest.class);
        verify(client).index(captor.capture());
        Product written = captor.getValue().document();
        assertEquals("RELOCATED", written.getAvailability());
        assertNull(written.getAvailabilityReason());
        assertEquals("520/2/3/1", written.getRelocatedLayoutCode());
        assertEquals("2026-12-01T08:00:00Z", written.getAvailabilityUpdatedAt());
    }

    @Test
    void productWithoutStoredAvailabilityStaysWithoutIt() throws IOException {
        storedDocuments(stored(12, null, null, null, null));
        indexAnswers();
        Product incoming = product(12, "S1");
        incoming.setAvailability("UNAVAILABLE");

        service.indexProduct(incoming);

        assertNull(incoming.getAvailability());
    }

    @Test
    void newProductWithoutStoredDocumentHasNoAvailability() throws IOException {
        storedDocuments();
        indexAnswers();
        Product incoming = product(77, "S1");
        incoming.setAvailability("RELOCATED");
        incoming.setRelocatedLayoutCode("1/1/1/1");

        service.indexProduct(incoming);

        assertNull(incoming.getAvailability());
        assertNull(incoming.getRelocatedLayoutCode());
    }

    @Test
    void indexProductsCopiesPerProductInOneLookup() throws IOException {
        storedDocuments(stored(1, "UNAVAILABLE", "OUT_OF_STOCK", null, "2026-12-01T08:00:00Z"),
                stored(2, null, null, null, null));
        BulkResponse response = BulkResponse.of(b -> b.took(1).errors(false).items(List.of(
                BulkResponseItem.of(i -> i.operationType(org.opensearch.client.opensearch.core.bulk.OperationType.Index)
                        .index("products").id("S1:1").status(200)),
                BulkResponseItem.of(i -> i.operationType(org.opensearch.client.opensearch.core.bulk.OperationType.Index)
                        .index("products").id("S1:2").status(200)))));
        when(client.bulk(any(BulkRequest.class))).thenReturn(response);
        Product first = product(1, "S1");
        Product second = product(2, "S1");
        second.setAvailability("UNAVAILABLE");

        CatalogBulkResult result = service.indexProducts(List.of(first, second));

        assertEquals(2, result.saved());
        assertEquals("UNAVAILABLE", first.getAvailability());
        assertEquals("OUT_OF_STOCK", first.getAvailabilityReason());
        assertNull(second.getAvailability());
        verify(client, times(1)).search(any(SearchRequest.class), eq(Product.class));
    }

    @Test
    void lookupQueryIsScopedToTheStoreAndLimitsTheSource() throws IOException {
        storedDocuments();
        indexAnswers();

        service.indexProduct(product(12, "S1"));

        ArgumentCaptor<SearchRequest> captor = ArgumentCaptor.forClass(SearchRequest.class);
        verify(client).search(captor.capture(), eq(Product.class));
        var filters = captor.getValue().query().bool().filter();
        assertTrue(filters.stream().anyMatch(q -> q.isTerm() && "storeCode".equals(q.term().field())
                && "S1".equals(q.term().value().stringValue())));
        assertTrue(filters.stream().anyMatch(q -> q.isTerms() && "id".equals(q.terms().field())));
        assertTrue(captor.getValue().source().filter().includes().contains("availability"));
        assertTrue(captor.getValue().source().filter().includes().contains("availabilityUpdatedAt"));
    }

    @Test
    void productsWithoutStoreCodeAreSkippedWithoutLookup() throws IOException {
        indexAnswers();
        Product legacy = product(5, null);
        legacy.setAvailability("UNAVAILABLE");

        service.indexProduct(legacy);

        verify(client, never()).search(any(SearchRequest.class), eq(Product.class));
        assertEquals("UNAVAILABLE", legacy.getAvailability());
    }

    @Test
    void failedLookupFailsTheWriteAndNothingIsWritten() throws IOException {
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenThrow(new IOException("down"));

        assertThrows(IOException.class, () -> service.indexProduct(product(12, "S1")));
        assertThrows(IOException.class, () -> service.indexProducts(List.of(product(12, "S1"))));

        verify(client, never()).index(any(IndexRequest.class));
        verify(client, never()).bulk(any(BulkRequest.class));
    }
}
