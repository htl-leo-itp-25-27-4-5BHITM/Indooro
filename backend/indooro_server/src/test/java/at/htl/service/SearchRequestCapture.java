package at.htl.service;

import at.htl.model.Product;
import jakarta.json.stream.JsonGenerator;
import org.mockito.ArgumentCaptor;
import org.opensearch.client.json.JsonpSerializable;
import org.opensearch.client.json.jackson.JacksonJsonpMapper;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.mapping.TypeMapping;
import org.opensearch.client.opensearch.core.SearchRequest;
import org.opensearch.client.opensearch.core.SearchResponse;
import org.opensearch.client.opensearch.core.search.TotalHitsRelation;
import org.opensearch.client.opensearch.indices.GetMappingRequest;
import org.opensearch.client.opensearch.indices.GetMappingResponse;
import org.opensearch.client.opensearch.indices.OpenSearchIndicesClient;
import org.opensearch.client.opensearch.indices.get_mapping.IndexMappingRecord;

import java.io.IOException;
import java.io.StringWriter;
import java.util.List;
import java.util.Map;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Builds the request of {@link OpenSearchService#searchProducts} for a query text with a mocked client and the real
 * index mapping of {@link ProductIndexDefinition} (setup as in {@code OpenSearchSearchQueryTest}, which stays
 * untouched). Test support of the performance benchmarks; not a test class.
 */
final class SearchRequestCapture {

    private static final JacksonJsonpMapper MAPPER = new JacksonJsonpMapper();

    private final OpenSearchClient client;
    private final OpenSearchService service;

    SearchRequestCapture() throws IOException {
        client = mock(OpenSearchClient.class);
        SearchCategoryHints hints = mock(SearchCategoryHints.class);
        when(hints.codesFor(any())).thenReturn(List.of());
        OpenSearchIndicesClient indices = mock(OpenSearchIndicesClient.class);
        when(client.indices()).thenReturn(indices);
        service = new OpenSearchService();
        service.client = client;
        service.indexName = "products";
        service.indexPrefix = "products_v";
        service.aliasName = "products_live";
        service.categoryHints = hints;
        GetMappingResponse response = mock(GetMappingResponse.class);
        TypeMapping mapping = ProductIndexDefinition.createIndexRequest("products").mappings();
        when(response.result()).thenReturn(Map.of("products", IndexMappingRecord.of(b -> b.mappings(mapping))));
        when(indices.getMapping(any(GetMappingRequest.class))).thenReturn(response);
        SearchResponse<Product> empty = SearchResponse.searchResponseOf(builder -> builder.took(1).timedOut(false)
                .shards(shards -> shards.total(1).successful(1).failed(0))
                .hits(hits -> hits.total(total -> total.value(0).relation(TotalHitsRelation.Eq)).hits(List.of())));
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenReturn(empty);
    }

    /** The request {@code searchProducts(query, size, null, null)} sends (the latest one). */
    SearchRequest requestFor(String query, int size) throws IOException {
        service.searchProducts(query, size, null, null);
        ArgumentCaptor<SearchRequest> captor = ArgumentCaptor.forClass(SearchRequest.class);
        verify(client, org.mockito.Mockito.atLeastOnce()).search(captor.capture(), eq(Product.class));
        return captor.getValue();
    }

    /** The query part of the request as JSON text. */
    String queryJson(String query, int size) throws IOException {
        StringWriter writer = new StringWriter();
        try (JsonGenerator generator = MAPPER.jsonProvider().createGenerator(writer)) {
            ((JsonpSerializable) requestFor(query, size).query()).serialize(generator, MAPPER);
        }
        return writer.toString();
    }
}
