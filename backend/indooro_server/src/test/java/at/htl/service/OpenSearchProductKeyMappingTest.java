package at.htl.service;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.mapping.TypeMapping;
import org.opensearch.client.opensearch.indices.GetMappingRequest;
import org.opensearch.client.opensearch.indices.GetMappingResponse;
import org.opensearch.client.opensearch.indices.OpenSearchIndicesClient;
import org.opensearch.client.opensearch.indices.PutMappingRequest;
import org.opensearch.client.opensearch.indices.get_mapping.IndexMappingRecord;

import java.io.IOException;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class OpenSearchProductKeyMappingTest {

    private OpenSearchIndicesClient indices;
    private OpenSearchService service;

    @BeforeEach
    void setUp() {
        OpenSearchClient client = mock(OpenSearchClient.class);
        indices = mock(OpenSearchIndicesClient.class);
        when(client.indices()).thenReturn(indices);
        service = new OpenSearchService();
        service.client = client;
        service.indexName = "products";
    }

    private void stubMapping(String index, TypeMapping mapping) throws IOException {
        GetMappingResponse response = mock(GetMappingResponse.class);
        when(response.result()).thenReturn(Map.of(index, IndexMappingRecord.of(b -> b.mappings(mapping))));
        when(indices.getMapping(any(GetMappingRequest.class))).thenReturn(response);
    }

    @Test
    void absentFieldIsAddedAsKeyword() throws IOException {
        stubMapping("products_v2", TypeMapping.of(m -> m.properties("name", p -> p.text(t -> t))));

        service.ensureProductKeyMapping();

        ArgumentCaptor<PutMappingRequest> captor = ArgumentCaptor.forClass(PutMappingRequest.class);
        verify(indices).putMapping(captor.capture());
        assertEquals(java.util.List.of("products_v2"), captor.getValue().index());
        assertTrue(captor.getValue().properties().get("productKey").isKeyword());
    }

    @Test
    void presentKeywordIsLeftAlone() throws IOException {
        stubMapping("products", TypeMapping.of(m -> m.properties("productKey", p -> p.keyword(k -> k))));

        service.ensureProductKeyMapping();

        verify(indices, never()).putMapping(any(PutMappingRequest.class));
    }

    @Test
    void presentTextFailsPreparationNamingTheField() throws IOException {
        stubMapping("products", TypeMapping.of(m -> m.properties("productKey", p -> p.text(t -> t))));

        IOException failure = assertThrows(IOException.class, () -> service.ensureProductKeyMapping());

        assertTrue(failure.getMessage().contains("productKey"));
        verify(indices, never()).putMapping(any(PutMappingRequest.class));
    }

    @Test
    void emptyMappingResultDoesNothing() throws IOException {
        GetMappingResponse response = mock(GetMappingResponse.class);
        when(response.result()).thenReturn(Map.of());
        when(indices.getMapping(any(GetMappingRequest.class))).thenReturn(response);

        service.ensureProductKeyMapping();

        verify(indices, never()).putMapping(any(PutMappingRequest.class));
    }
}
