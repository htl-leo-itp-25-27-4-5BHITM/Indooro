package at.htl.service;

import at.htl.model.Product;
import at.htl.service.SearchQualityData.QueryCase;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.stream.Collectors;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Consistency of the quality data without OpenSearch: ids, kinds, CSV formats, port resolution. */
class SearchQualityDataTest {

    @Test
    void everyRelevantAndTop1IdExistsInACatalogueFile() throws IOException {
        Set<Integer> ids = SearchQualityData.loadCatalog().stream().map(Product::getId).collect(Collectors.toSet());
        for (QueryCase q : SearchQualityData.loadQueries()) {
            for (Integer id : q.relevantIds()) {
                assertTrue(ids.contains(id), "unknown relevant id " + id + " for query \"" + q.query() + "\"");
            }
            if (q.top1() != null) {
                assertTrue(ids.contains(q.top1()), "unknown top1 id " + q.top1() + " for query \"" + q.query() + "\"");
                assertTrue(q.relevantIds().contains(q.top1()),
                        "top1 must be one of the relevant ids for query \"" + q.query() + "\"");
            }
        }
    }

    @Test
    void everyKindHasAtLeastFiveQueries() throws IOException {
        TreeMap<String, Integer> counts = new TreeMap<>();
        for (QueryCase q : SearchQualityData.loadQueries()) {
            counts.merge(q.kind(), 1, Integer::sum);
        }
        counts.forEach((kind, n) -> assertTrue(n >= SearchQualityData.MIN_QUERIES_PER_KIND,
                "kind " + kind + " has only " + n + " queries"));
        assertTrue(counts.keySet().containsAll(Set.of("compound-query", "category", "synonym-multi", "typo-first", "ranking")),
                "new kinds missing: " + counts.keySet());
    }

    @Test
    void extraProductIdsAreUniqueAndStartAt9001() throws IOException {
        List<Product> extra = SearchQualityData.parseNdjson(SearchQualityData.readResource(SearchQualityData.EXTRA_PRODUCTS_RESOURCE));
        assertTrue(extra.size() >= 10);
        assertEquals(extra.size(), extra.stream().map(Product::getId).collect(Collectors.toSet()).size());
        assertTrue(extra.stream().allMatch(p -> p.getId() >= 9001), "extra ids start at 9001");
        assertTrue(extra.stream().allMatch(p -> p.getLayoutCode() != null && p.getLayoutCode().matches("\\d{3}/.*")));
    }

    @Test
    void threeAndFourColumnRowsBothParse() {
        List<QueryCase> cases = SearchQualityData.parseQueries(
                "query,relevantIds,kind,top1\nmilch,86|87,plain\nrama,89,ranking,89\n");
        assertEquals(2, cases.size());
        assertNull(cases.get(0).top1());
        assertEquals(Set.of(86, 87), cases.get(0).relevantIds());
        assertEquals(89, cases.get(1).top1());
        assertEquals("ranking", cases.get(1).kind());
    }

    @Test
    void rowWithTooManyColumnsIsRejected() {
        try {
            SearchQualityData.parseQueries("query,relevantIds,kind,top1\na,1,plain,1,extra\n");
            throw new AssertionError("expected IllegalStateException");
        } catch (IllegalStateException expected) {
            assertTrue(expected.getMessage().contains("columns"));
        }
    }

    @Test
    void originalRowsAreStillThreeColumns() throws IOException {
        long old = SearchQualityData.loadQueries().stream().filter(q -> q.top1() == null).count();
        assertTrue(old >= 83);
    }

    @Test
    void portFallsBackToStoreIsolationVariable() {
        assertEquals(9200, SearchQualityData.resolvePort(Map.of("STORE_ISOLATION_OPENSEARCH_PORT", "9200")));
    }

    @Test
    void qualityPortWinsOverFallback() {
        assertEquals(9301, SearchQualityData.resolvePort(
                Map.of("SEARCH_QUALITY_PORT", "9301", "STORE_ISOLATION_OPENSEARCH_PORT", "9200")));
    }

    @Test
    void defaultPortIs9201AndBlankValuesAreIgnored() {
        assertEquals(9201, SearchQualityData.resolvePort(Map.of()));
        assertEquals(9201, SearchQualityData.resolvePort(Map.of("SEARCH_QUALITY_PORT", " ")));
    }
}
