package at.htl.service;

import at.htl.model.Product;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch.core.SearchRequest;
import org.opensearch.client.opensearch.core.SearchResponse;
import org.opensearch.client.opensearch.core.search.Hit;
import org.opensearch.client.opensearch.core.search.HitsMetadata;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.IntStream;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

class ProductKeyIndexTest {

    private OpenSearchClient client;
    private ProductKeyIndex index;

    @BeforeEach
    void setUp() {
        client = mock(OpenSearchClient.class);
        index = new ProductKeyIndex();
        index.client = client;
        index.indexName = "products";
    }

    @Test
    void emptyKeysAskNothing() throws IOException {
        assertTrue(index.findOwners("A", List.of()).isEmpty());
        verifyNoInteractions(client);
    }

    @Test
    void queryFiltersByStoreAndTermsOnProductKey() throws IOException {
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenReturn(response(product(1, "K1")));

        Map<String, List<Integer>> owners = index.findOwners("A", Set.of("K1", "K2"));

        ArgumentCaptor<SearchRequest> captor = ArgumentCaptor.forClass(SearchRequest.class);
        verify(client).search(captor.capture(), eq(Product.class));
        var bool = captor.getValue().query().bool();
        assertEquals(2, bool.filter().size());
        assertTrue(bool.filter().stream().anyMatch(q -> q.isTerm() && "storeCode".equals(q.term().field())
                && "A".equals(q.term().value().stringValue())));
        assertTrue(bool.filter().stream().anyMatch(q -> q.isTerms() && "productKey".equals(q.terms().field())
                && q.terms().terms().value().size() == 2));
        assertEquals(Map.of("K1", List.of(1)), owners);
    }

    @Test
    void severalOwnersOfOneKeyAreAllReportedSorted() throws IOException {
        when(client.search(any(SearchRequest.class), eq(Product.class)))
                .thenReturn(response(product(9, "K1"), product(2, "K1")));

        assertEquals(Map.of("K1", List.of(2, 9)), index.findOwners("A", List.of("K1")));
    }

    @Test
    void moreThan500KeysAreSplitIntoCalls() throws IOException {
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenReturn(response());
        List<String> keys = IntStream.range(0, 1001).mapToObj(i -> "K" + i).toList();

        index.findOwners("A", keys);

        verify(client, times(3)).search(any(SearchRequest.class), eq(Product.class));
    }

    private static Product product(int id, String key) {
        Product product = new Product(id, "P" + id, 1.0, "1/1/1/1", "s", "A");
        product.setProductKey(key);
        return product;
    }

    private static SearchResponse<Product> response(Product... products) {
        List<Hit<Product>> hits = new ArrayList<>();
        for (Product product : products) {
            hits.add(Hit.of(hit -> hit.index("products").id("A:" + product.getId()).source(product)));
        }
        return new SearchResponse.Builder<Product>()
                .took(1).timedOut(false)
                .shards(shards -> shards.total(1).successful(1).skipped(0).failed(0))
                .hits(HitsMetadata.of(m -> m.hits(hits)))
                .build();
    }
}
