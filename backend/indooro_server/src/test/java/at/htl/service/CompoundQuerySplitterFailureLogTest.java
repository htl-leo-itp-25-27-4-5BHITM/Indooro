package at.htl.service;

import at.htl.model.Product;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.query_dsl.Query;
import org.opensearch.client.opensearch.core.SearchRequest;
import org.opensearch.client.opensearch.core.SearchResponse;
import org.opensearch.client.opensearch.core.search.TotalHitsRelation;
import org.opensearch.client.opensearch.indices.GetMappingRequest;
import org.opensearch.client.opensearch.indices.GetMappingResponse;
import org.opensearch.client.opensearch.indices.OpenSearchIndicesClient;
import org.opensearch.client.opensearch.indices.get_mapping.IndexMappingRecord;

import java.io.IOException;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.logging.Handler;
import java.util.logging.Level;
import java.util.logging.LogRecord;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * EP-96 scenario "Splitter failure": the word list cannot be read, the search for "Erdbeerjoghurt" succeeds with the
 * single {@code name.compound} match and exactly one warning is logged. Pure unit test (mocked client, real mapping);
 * log capture with a {@code java.util.logging} handler as in {@code RequestContextFilterTest}.
 */
class CompoundQuerySplitterFailureLogTest {

    private final List<LogRecord> records = new CopyOnWriteArrayList<>();
    private final Handler handler = new Handler() {
        @Override
        public void publish(LogRecord record) {
            records.add(record);
        }

        @Override
        public void flush() {
        }

        @Override
        public void close() {
        }
    };
    private final java.util.logging.Logger rootLogger = java.util.logging.Logger.getLogger("");
    private Level previousLevel;

    private OpenSearchClient client;
    private OpenSearchService service;

    @BeforeEach
    void setUp() throws IOException {
        previousLevel = rootLogger.getLevel();
        rootLogger.addHandler(handler);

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
        GetMappingResponse mapping = mock(GetMappingResponse.class);
        org.opensearch.client.opensearch._types.mapping.TypeMapping typeMapping =
                ProductIndexDefinition.createIndexRequest("products").mappings();
        when(mapping.result()).thenReturn(Map.of("products", IndexMappingRecord.of(b -> b.mappings(typeMapping))));
        when(indices.getMapping(any(GetMappingRequest.class))).thenReturn(mapping);
        SearchResponse<Product> empty = SearchResponse.searchResponseOf(builder -> builder.took(1).timedOut(false)
                .shards(shards -> shards.total(1).successful(1).failed(0))
                .hits(hits -> hits.total(total -> total.value(0).relation(TotalHitsRelation.Eq)).hits(List.of())));
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenReturn(empty);
    }

    @AfterEach
    void tearDown() {
        rootLogger.removeHandler(handler);
        rootLogger.setLevel(previousLevel);
    }

    @Test
    void unreadableWordListLogsExactlyOneWarningAndTheSearchUsesTheSingleCompoundMatch() throws IOException {
        records.clear();
        // The word list cannot be read: loadWords fails open with the empty set (this is what the production holder does).
        java.util.Set<String> words = CompoundQuerySplitter.loadWords(() -> {
            throw new IOException("compound_words_de.txt unreadable");
        });
        service.compoundSplitter = term -> CompoundQuerySplitter.split(term, words);

        List<Product> result = service.searchProducts("Erdbeerjoghurt", 10, null, null);

        assertTrue(result.isEmpty(), "the search succeeds (empty mocked response)");
        ArgumentCaptor<SearchRequest> captor = ArgumentCaptor.forClass(SearchRequest.class);
        verify(client).search(captor.capture(), eq(Product.class));
        Query inner = captor.getValue().query().bool().must().get(0);
        Query compound = inner.bool().should().get(6);
        assertTrue(compound.isMatch(), "single name.compound match, no part-wise bool");
        assertEquals("name.compound", compound.match().field());
        assertEquals("Erdbeerjoghurt", compound.match().query().stringValue());
        assertEquals(2f, compound.match().boost());
        assertEquals(9, inner.bool().should().size());

        List<LogRecord> warnings = records.stream().filter(r -> r.getLevel().intValue() >= Level.WARNING.intValue()).toList();
        assertEquals(1, warnings.size(), "exactly one warning: " + messages(warnings));
        assertEquals(Level.WARNING, warnings.get(0).getLevel());
        assertTrue(message(warnings.get(0)).contains("Kompositaliste nicht lesbar"), message(warnings.get(0)));
        assertTrue(message(warnings.get(0)).contains("compound_words_de.txt unreadable"), message(warnings.get(0)));
    }

    private static String message(LogRecord record) {
        return record instanceof org.jboss.logmanager.ExtLogRecord ext ? ext.getFormattedMessage() : record.getMessage();
    }

    private static List<String> messages(List<LogRecord> list) {
        return list.stream().map(CompoundQuerySplitterFailureLogTest::message).toList();
    }
}
