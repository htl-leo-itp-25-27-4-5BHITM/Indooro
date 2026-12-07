package at.htl.service;

import at.htl.model.Product;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.query_dsl.Query;
import org.opensearch.client.opensearch.core.SearchRequest;
import org.opensearch.client.opensearch.core.SearchResponse;
import org.opensearch.client.opensearch.core.search.TotalHitsRelation;

import java.io.IOException;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Query shape of the availability filter of the paged admin product list; values are validated by the resource. */
class OpenSearchAdminAvailabilityFilterTest {

    private OpenSearchClient client;
    private OpenSearchService service;

    @BeforeEach
    void setUp() throws IOException {
        client = mock(OpenSearchClient.class);
        service = new OpenSearchService();
        service.client = client;
        service.indexName = "products";
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenReturn(
                SearchResponse.searchResponseOf(b -> b.took(1).timedOut(false).shards(s -> s.total(1).successful(1).failed(0))
                        .hits(h -> h.total(t -> t.value(0).relation(TotalHitsRelation.Eq)).hits(List.of()))));
    }

    private Query queryOf(String availability) throws IOException {
        service.searchAdminProductsPage("", 0, 20, "id", null, availability, "id-1", "S1");
        ArgumentCaptor<SearchRequest> captor = ArgumentCaptor.forClass(SearchRequest.class);
        verify(client).search(captor.capture(), eq(Product.class));
        return captor.getValue().query();
    }

    @Test
    void unavailableAndRelocatedAreTermFilters() throws IOException {
        for (String value : List.of("UNAVAILABLE", "RELOCATED")) {
            org.mockito.Mockito.clearInvocations(client);
            Query query = queryOf(value);
            assertTrue(query.bool().filter().stream().anyMatch(q -> q.isTerm() && "availability".equals(q.term().field())
                    && value.equals(q.term().value().stringValue())), value);
        }
    }

    @Test
    void availableMeansNoAvailabilityValueStored() throws IOException {
        Query query = queryOf("AVAILABLE");

        assertTrue(query.bool().mustNot().stream().anyMatch(q -> q.isExists() && "availability".equals(q.exists().field())));
    }

    @Test
    void noFilterLeavesTheQueryUnchanged() throws IOException {
        Query query = queryOf(null);

        assertEquals(0, query.bool().mustNot().size());
        assertTrue(query.bool().filter().stream().noneMatch(q -> q.isTerm() && "availability".equals(q.term().field())));
    }
}
