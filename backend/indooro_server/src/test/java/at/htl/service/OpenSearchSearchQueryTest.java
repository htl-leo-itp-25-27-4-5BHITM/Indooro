package at.htl.service;

import at.htl.model.Product;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.opensearch.client.json.JsonpSerializable;
import org.opensearch.client.json.jackson.JacksonJsonpMapper;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.mapping.TypeMapping;
import org.opensearch.client.opensearch._types.query_dsl.Operator;
import org.opensearch.client.opensearch._types.query_dsl.Query;
import org.opensearch.client.opensearch.core.CountRequest;
import org.opensearch.client.opensearch.core.CountResponse;
import org.opensearch.client.opensearch.core.SearchRequest;
import org.opensearch.client.opensearch.core.SearchResponse;
import org.opensearch.client.opensearch.core.search.TotalHitsRelation;
import org.opensearch.client.opensearch.indices.GetIndexRequest;
import org.opensearch.client.opensearch.indices.GetIndexResponse;
import org.opensearch.client.opensearch.indices.GetMappingRequest;
import org.opensearch.client.opensearch.indices.GetMappingResponse;
import org.opensearch.client.opensearch.indices.IndexState;
import org.opensearch.client.opensearch.indices.OpenSearchIndicesClient;
import org.opensearch.client.opensearch.indices.get_mapping.IndexMappingRecord;

import jakarta.json.stream.JsonGenerator;
import java.io.IOException;
import java.io.StringWriter;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class OpenSearchSearchQueryTest {

    private static final String PILOT_CODE = "SPAR-Leonding-001";
    private static final String PILOT_ID = "6f1c2a5e-0000-4000-8000-000000000001";
    private static final JacksonJsonpMapper JSON_MAPPER = new JacksonJsonpMapper();

    private OpenSearchClient client;
    private OpenSearchIndicesClient indices;
    private OpenSearchService service;
    private SearchCategoryHints hints;

    @BeforeEach
    void setUp() throws IOException {
        client = mock(OpenSearchClient.class);
        hints = mock(SearchCategoryHints.class);
        when(hints.codesFor(any())).thenReturn(List.of());
        indices = mock(OpenSearchIndicesClient.class);
        when(client.indices()).thenReturn(indices);
        service = newService();
        // Standard: Index mit neuem Mapping, name hat prefix und parts
        stubMapping(ProductIndexDefinition.createIndexRequest("products").mappings());
        SearchResponse<Product> empty = SearchResponse.searchResponseOf(builder -> builder.took(1).timedOut(false)
                .shards(shards -> shards.total(1).successful(1).failed(0))
                .hits(hits -> hits.total(total -> total.value(0).relation(TotalHitsRelation.Eq)).hits(List.of())));
        when(client.search(any(SearchRequest.class), eq(Product.class))).thenReturn(empty);
    }

    @Test
    void shouldClausesContainSixGermanClausesRelaxedClauseAndLayoutCode() throws IOException {
        service.searchProducts("Backpulver", 10, null, null);

        List<Query> should = textClauses(capturedQuery());
        assertEquals(9, should.size());

        Query exact = should.get(0);
        assertTrue(exact.isTerm());
        assertEquals("name.keyword", exact.term().field());
        assertEquals(10f, exact.term().boost());

        Query phrase = should.get(1);
        assertTrue(phrase.isMatchPhrase());
        assertEquals("name", phrase.matchPhrase().field());
        assertEquals(6f, phrase.matchPhrase().boost());

        Query allWords = should.get(2);
        assertTrue(allWords.isMatch());
        assertEquals("name", allWords.match().field());
        assertEquals(Operator.And, allWords.match().operator());
        assertEquals(4f, allWords.match().boost());

        Query prefix = should.get(3);
        assertTrue(prefix.isMatch());
        assertEquals("name.prefix", prefix.match().field());
        assertEquals(Operator.And, prefix.match().operator());
        assertEquals(3f, prefix.match().boost());

        Query typo = should.get(4);
        assertTrue(typo.isMatch());
        assertEquals("name", typo.match().field());
        assertEquals("AUTO", typo.match().fuzziness());
        // EP-42: 0 (was 1) so that an error in the first letter ("Koghurt") is tolerated; measured by kind typo-first
        assertEquals(0, typo.match().prefixLength());
        assertEquals(1.5f, typo.match().boost());

        Query parts = should.get(5);
        assertTrue(parts.isMatch());
        assertEquals("name.parts", parts.match().field());
        assertEquals(Operator.And, parts.match().operator());
        assertEquals(1f, parts.match().boost());

        // 6c) EP-42: Kompositazerlegung, nur mit Subfeld name.compound; Boost 2 unter Wortvolltreffer (4)
        Query compound = should.get(6);
        assertTrue(compound.isMatch());
        assertEquals("name.compound", compound.match().field());
        assertEquals(Operator.And, compound.match().operator());
        assertEquals(2f, compound.match().boost());

        // 6b) Entspannte Wortsuche: OR mit minimum_should_match 75 %, niedriger Boost 0.6
        Query relaxed = should.get(7);
        assertTrue(relaxed.isMatch());
        assertEquals("name", relaxed.match().field());
        assertEquals(Operator.Or, relaxed.match().operator());
        assertEquals("75%", relaxed.match().minimumShouldMatch());
        assertEquals(0.6f, relaxed.match().boost());

        Query layoutCode = should.get(8);
        assertTrue(layoutCode.isTerm());
        assertEquals("layoutCode", layoutCode.term().field());
        assertEquals(6f, layoutCode.term().boost());
    }

    @Test
    void searchRequiresAtLeastOneShouldClause() throws IOException {
        service.searchProducts("milch", 10, null, null);

        // EP-42: minimum_should_match 1 now sits on the inner text bool (the only MUST of the outer bool)
        assertEquals("1", capturedQuery().bool().must().get(0).bool().minimumShouldMatch());
    }

    @Test
    void brandWordsDoNotDominateThroughWordLevelBoosts() throws IOException {
        service.searchProducts("SPAR", 10, null, null);

        // Wortweise Treffer im Namen hoechstens Boost 4 (Phrase 6 nur fuer ganze Phrasen, exakter Name 10).
        List<Query> should = textClauses(capturedQuery());
        assertTrue(should.stream().filter(Query::isMatch)
                .allMatch(clause -> clause.match().boost() <= 4f));
    }

    @Test
    void storeFilterStaysInFilterClausesAndQueryKeepsShouldPart() throws IOException {
        service.searchProducts("Backpulver", 10, null, PILOT_CODE);

        Query bool = capturedQuery();
        assertTrue(bool.bool().filter().stream().anyMatch(clause -> clause.isTerm()
                && "storeCode".equals(clause.term().field())
                && PILOT_CODE.equals(clause.term().value().stringValue())));
        assertEquals(9, textClauses(bool).size());
        assertTrue(textClauses(bool).stream().noneMatch(clause -> clause.isTerm()
                && "storeCode".equals(clause.term().field())));
    }

    @Test
    void storeIdAndStoreCodeBothBecomeFilters() throws IOException {
        service.searchProducts("milch", 10, PILOT_ID, PILOT_CODE);

        List<Query> filters = capturedQuery().bool().filter();
        assertTrue(filters.stream().anyMatch(clause -> clause.isTerm() && "storeId".equals(clause.term().field())));
        assertTrue(filters.stream().anyMatch(clause -> clause.isTerm() && "storeCode".equals(clause.term().field())));
    }

    @Test
    void withoutStoreNoFilterIsAdded() throws IOException {
        service.searchProducts("milch", 10, null, "   ");

        assertFalse(capturedQuery().bool().filter().stream().anyMatch(Query::isTerm));
    }

    @Test
    void sizeIsPassedThroughAndDefaultsToTen() throws IOException {
        service.searchProducts("milch", 25, null, null);
        assertEquals(25, capturedRequest().size());

        service.searchProducts("milch", null, null, null);
        ArgumentCaptor<SearchRequest> captor = captureAll();
        assertEquals(10, captor.getAllValues().get(1).size());
    }

    // ---- Subfelder name.prefix / name.parts abhaengig vom Mapping ----

    @Test
    void legacyMappingWithoutSubfieldsDropsOnlyPrefixAndPartsClauses() throws IOException {
        service.searchProducts("Backpulver", 10, null, null);
        stubMapping(legacyMapping());
        newService().searchProducts("Backpulver", 10, null, null);

        List<SearchRequest> requests = captureAll().getAllValues();
        Query withSubfields = requests.get(0).query();
        Query legacy = requests.get(1).query();

        assertEquals(9, textClauses(withSubfields).size());
        assertEquals(6, textClauses(legacy).size());
        assertTrue(json(withSubfields).contains("name.prefix"));
        assertTrue(json(withSubfields).contains("name.parts"));
        assertFalse(json(legacy).contains("name.prefix"));
        assertFalse(json(legacy).contains("name.parts"));
        assertFalse(json(legacy).contains("name.compound"));

        // Alle uebrigen Klauseln bleiben identisch und in gleicher Reihenfolge.
        List<String> expected = textClauses(withSubfields).stream()
                .filter(clause -> !isSubfieldClause(clause))
                .map(OpenSearchSearchQueryTest::json)
                .toList();
        List<String> actual = textClauses(legacy).stream()
                .map(OpenSearchSearchQueryTest::json)
                .toList();
        assertEquals(expected, actual);
    }

    @Test
    void mappingLookupIsCachedBetweenSearches() throws IOException {
        OpenSearchService cached = newService();
        cached.searchProducts("milch", 10, null, null);
        cached.searchProducts("milch", 10, null, null);

        verify(indices, times(1)).getMapping(any(GetMappingRequest.class));
        assertEquals(9, textClauses(capturedRequest().query()).size());
    }

    @Test
    void failedMappingLookupFallsBackWithoutCachingAndRecoversLater() throws IOException {
        when(indices.getMapping(any(GetMappingRequest.class))).thenThrow(new IOException("cluster down"));
        OpenSearchService retrying = newService();

        retrying.searchProducts("milch", 10, null, null);
        assertEquals(6, textClauses(capturedRequest().query()).size());

        retrying.searchProducts("milch", 10, null, null);
        verify(indices, times(2)).getMapping(any(GetMappingRequest.class));

        stubMapping(ProductIndexDefinition.createIndexRequest("products").mappings());
        retrying.searchProducts("milch", 10, null, null);
        assertEquals(9, textClauses(capturedRequest().query()).size());
    }

    @Test
    void nullMappingResponseFallsBackWithoutNullPointer() throws IOException {
        when(indices.getMapping(any(GetMappingRequest.class))).thenReturn(null);

        newService().searchProducts("milch", 10, null, null);

        assertEquals(6, textClauses(capturedRequest().query()).size());
    }

    @Test
    void activationInvalidatesCachedMapping() throws IOException {
        OpenSearchService switching = newService();
        switching.searchProducts("milch", 10, null, null);

        GetIndexResponse versions = mock(GetIndexResponse.class);
        when(versions.result()).thenReturn(Map.of("products_v1", IndexState.of(b -> b)));
        when(indices.get(any(GetIndexRequest.class))).thenReturn(versions);
        when(client.count(any(CountRequest.class))).thenReturn(
                CountResponse.of(b -> b.count(5).shards(s -> s.total(1).successful(1).failed(0).skipped(0))));
        switching.activateIndex("products_v1", false);

        switching.searchProducts("milch", 10, null, null);

        verify(indices, times(2)).getMapping(any(GetMappingRequest.class));
    }

    // ---- EP-42: name.compound nur mit passendem Mapping ----

    @Test
    void mappingWithPrefixAndPartsButWithoutCompoundOmitsOnlyTheCompoundClause() throws IOException {
        service.searchProducts("Vollmilchschokolade", 10, null, null);
        stubMapping(mappingWithoutCompound());
        newService().searchProducts("Vollmilchschokolade", 10, null, null);

        List<SearchRequest> requests = captureAll().getAllValues();
        Query full = requests.get(0).query();
        Query withoutCompound = requests.get(1).query();

        assertEquals(9, textClauses(full).size());
        assertEquals(8, textClauses(withoutCompound).size());
        assertTrue(json(full).contains("name.compound"));
        assertFalse(json(withoutCompound).contains("name.compound"));
        assertTrue(json(withoutCompound).contains("name.prefix"));
        assertTrue(json(withoutCompound).contains("name.parts"));

        List<String> expected = textClauses(full).stream()
                .filter(clause -> !isCompoundClause(clause))
                .map(OpenSearchSearchQueryTest::json)
                .toList();
        assertEquals(expected, textClauses(withoutCompound).stream().map(OpenSearchSearchQueryTest::json).toList());
    }

    @Test
    void compoundProbeIsReportedSeparately() throws IOException {
        assertTrue(service.nameSubfieldsAvailable());
        assertTrue(service.nameCompoundAvailable());

        stubMapping(mappingWithoutCompound());
        OpenSearchService old = newService();
        assertTrue(old.nameSubfieldsAvailable(), "prefix/parts behaviour unchanged");
        assertFalse(old.nameCompoundAvailable());
    }

    // ---- EP-96: part-wise clause 6d for split compound query terms ----

    @Test
    void splitCompoundTermReplacesClause6cByAnAllPartsBool() throws IOException {
        service.searchProducts("Erdbeerjoghurt", 10, null, null);

        List<Query> should = textClauses(capturedQuery());
        assertEquals(9, should.size());
        assertTrue(should.stream().noneMatch(c -> c.isMatch() && "name.compound".equals(c.match().field())),
                "single-match clause 6c is replaced");
        Query parts = should.get(6);
        assertTrue(parts.isBool());
        assertEquals(2f, parts.bool().boost());
        assertTrue(parts.bool().should().isEmpty());
        assertEquals(List.of("erdbeer", "joghurt"), compoundMustTexts(parts));
        parts.bool().must().forEach(m -> {
            assertEquals("name.compound", m.match().field());
            assertEquals(Operator.And, m.match().operator());
        });
        assertTrue(parts.bool().boost() < 4f, "below the whole-word match on name");
    }

    @Test
    void queryWithoutSplittableTermKeepsTheSingleCompoundMatch() throws IOException {
        service.searchProducts("milch 1l", 10, null, null);

        Query compound = textClauses(capturedQuery()).get(6);
        assertTrue(compound.isMatch());
        assertEquals("name.compound", compound.match().field());
        assertEquals("milch 1l", compound.match().query().stringValue());
        assertEquals(2f, compound.match().boost());
    }

    @Test
    void termOnlyPartlyCoveredByTheListIsNotSplit() throws IOException {
        service.searchProducts("Erdbeerxyzquark", 10, null, null);

        assertTrue(textClauses(capturedQuery()).get(6).isMatch());
    }

    @Test
    void oldIndexWithoutCompoundSubfieldHasNoCompoundClauseForASplitTerm() throws IOException {
        stubMapping(mappingWithoutCompound());
        newService().searchProducts("Erdbeerjoghurt", 10, null, null);

        assertEquals(8, textClauses(capturedQuery()).size());
        assertFalse(json(capturedQuery()).contains("name.compound"));
    }

    @Test
    void mixedQueryGivesOneUnitPerPartAndPerUnsplitTerm() throws IOException {
        service.searchProducts("milka vollmilchschokolade", 10, null, null);

        Query parts = textClauses(capturedQuery()).get(6);
        assertEquals(List.of("milka", "vollmilch", "schokolade"), compoundMustTexts(parts));
    }

    // ---- EP-172: edge punctuation of a query term ----

    @Test
    void trailingCommaGivesCompoundParts() throws IOException {
        service.searchProducts("Erdbeerjoghurt,", 10, null, null);

        assertEquals(List.of("erdbeer", "joghurt"), compoundMustTexts(textClauses(capturedQuery()).get(6)));
    }

    @Test
    void punctuationNextToOtherWords() throws IOException {
        service.searchProducts("Erdbeerjoghurt, 500g", 10, null, null);
        assertEquals(List.of("erdbeer", "joghurt", "500g"), compoundMustTexts(textClauses(capturedQuery()).get(6)));

        service.searchProducts("Milch ... Erdbeerjoghurt", 10, null, null);
        assertEquals(List.of("Milch", "erdbeer", "joghurt"), compoundMustTexts(textClauses(capturedQuery()).get(6)));
    }

    @Test
    void unsplitTermWithPunctuationKeepsClause6c() throws IOException {
        service.searchProducts("Milch,", 10, null, null);

        Query compound = textClauses(capturedQuery()).get(6);
        assertTrue(compound.isMatch());
        assertEquals(2f, compound.match().boost());
        assertEquals("Milch,", compound.match().query().stringValue());
    }

    @Test
    void interiorPunctuationIsNotChanged() throws IOException {
        service.searchProducts("Erdbeer.Joghurt", 10, null, null);

        assertTrue(textClauses(capturedQuery()).get(6).isMatch());
    }

    @Test
    void otherClausesKeepTheOriginalQueryText() throws IOException {
        service.searchProducts("Erdbeerjoghurt,", 10, null, null);

        assertEquals("Erdbeerjoghurt,", textClauses(capturedQuery()).get(0).term().value().stringValue());
    }

    @Test
    void typographicEdgeCharactersAreStripped() throws IOException {
        service.searchProducts("\u201EErdbeerjoghurt\u201C", 10, null, null);
        assertEquals(List.of("erdbeer", "joghurt"), compoundMustTexts(textClauses(capturedQuery()).get(6)));

        service.searchProducts("Erdbeerjoghurt\u2026", 10, null, null);
        assertEquals(List.of("erdbeer", "joghurt"), compoundMustTexts(textClauses(capturedQuery()).get(6)));
    }

    @Test
    void hyphenSeparatesTermsAndUnsplitLongTermStaysWhole() throws IOException {
        // EP-110 (spec-driven): "Mineralwasser" is split now, so the example of a term the list cannot cover
        // completely is "Klopapier" (klo is shorter than 4 letters); the intent of the test is unchanged.
        service.searchProducts("Bio-Erdbeerjoghurt Klopapier", 10, null, null);

        assertEquals(List.of("Bio", "erdbeer", "joghurt", "Klopapier"),
                compoundMustTexts(textClauses(capturedQuery()).get(6)));
    }

    @Test
    void throwingSplitterFallsBackToClause6cAndTheSearchSucceeds() throws IOException {
        service.compoundSplitter = term -> {
            throw new IllegalStateException("boom");
        };

        service.searchProducts("Erdbeerjoghurt", 10, null, null);

        Query compound = textClauses(capturedQuery()).get(6);
        assertTrue(compound.isMatch());
        assertEquals("Erdbeerjoghurt", compound.match().query().stringValue());
        assertEquals(2f, compound.match().boost());
    }

    /** Exactly the compound clauses: 6c (single match on name.compound) and EP-96 6d (bool of such matches only). */
    private static boolean isCompoundClause(Query clause) {
        if (clause.isMatch()) {
            return "name.compound".equals(clause.match().field());
        }
        return clause.isBool() && !clause.bool().must().isEmpty()
                && clause.bool().must().stream().allMatch(m -> m.isMatch() && "name.compound".equals(m.match().field()));
    }

    private static List<String> compoundMustTexts(Query bool) {
        return bool.bool().must().stream().map(m -> m.match().query().stringValue()).toList();
    }

    private static TypeMapping mappingWithoutCompound() {
        return TypeMapping.of(m -> m.properties("name", p -> p.text(t -> t
                .fields("prefix", f -> f.text(x -> x))
                .fields("parts", f -> f.text(x -> x)))));
    }

    /** The text clauses: one inner bool that is the only MUST of the outer bool. */
    private static List<Query> textClauses(Query root) {
        assertEquals(1, root.bool().must().size(), "text clauses live in one inner bool");
        Query inner = root.bool().must().get(0);
        assertTrue(inner.isBool());
        assertEquals("1", inner.bool().minimumShouldMatch());
        return inner.bool().should();
    }

    // ---- EP-42: category hint outside the text MUST ----

    @Test
    void categoryHintAddsPrefixAndTermShouldsOnTheOuterBoolOnly() throws IOException {
        when(hints.codesFor("nudeln")).thenReturn(List.of(430));

        service.searchProducts("nudeln", 10, null, PILOT_CODE);

        Query root = capturedQuery();
        assertEquals(9, textClauses(root).size());
        assertEquals(1, root.bool().must().size());
        List<Query> outerShould = root.bool().should();
        assertEquals(2, outerShould.size());
        assertTrue(outerShould.get(0).isPrefix());
        assertEquals("layoutCode", outerShould.get(0).prefix().field());
        assertEquals("430/", outerShould.get(0).prefix().value());
        assertEquals(2f, outerShould.get(0).prefix().boost());
        assertTrue(outerShould.get(1).isTerm());
        assertEquals("layoutCode", outerShould.get(1).term().field());
        assertEquals("430", outerShould.get(1).term().value().stringValue());
        assertEquals(2f, outerShould.get(1).term().boost());
        // the hint is no required clause and no part of the text clauses
        assertFalse(json(root.bool().must().get(0)).contains("430"));
        assertTrue(root.bool().minimumShouldMatch() == null || "0".equals(root.bool().minimumShouldMatch()));
        assertTrue(root.bool().filter().stream().anyMatch(clause -> clause.isTerm()
                && "storeCode".equals(clause.term().field())));
    }

    @Test
    void twoHintCodesGiveFourShoulds() throws IOException {
        when(hints.codesFor("getranke")).thenReturn(List.of(510, 515));

        service.searchProducts("getranke", 10, null, null);

        assertEquals(4, capturedQuery().bool().should().size());
    }

    @Test
    void withoutHintThereIsNoCategoryClause() throws IOException {
        service.searchProducts("nutella", 10, null, null);

        assertTrue(capturedQuery().bool().should().isEmpty());
        assertFalse(json(capturedQuery()).contains("prefix\":{\"layoutCode"));
    }

    @Test
    void failingHintSourceGivesTheSameQueryAsWithoutHint() throws IOException {
        service.searchProducts("nudeln", 10, null, PILOT_CODE);
        when(hints.codesFor("nudeln")).thenThrow(new IllegalStateException("categories down"));
        service.searchProducts("nudeln", 10, null, PILOT_CODE);

        List<SearchRequest> requests = captureAll().getAllValues();
        assertEquals(json(requests.get(0).query()), json(requests.get(1).query()));
        assertTrue(requests.get(1).query().bool().should().isEmpty());
    }

    @Test
    void serviceWithoutHintBeanBehavesLikeNoHint() throws IOException {
        OpenSearchService plain = newService();
        plain.categoryHints = null;

        plain.searchProducts("nudeln", 10, null, null);

        assertTrue(capturedQuery().bool().should().isEmpty());
    }

    private OpenSearchService newService() {
        OpenSearchService created = new OpenSearchService();
        created.client = client;
        created.indexName = "products";
        created.indexPrefix = "products_v";
        created.aliasName = "products_live";
        created.categoryHints = hints;
        return created;
    }

    private void stubMapping(TypeMapping mapping) throws IOException {
        GetMappingResponse response = mock(GetMappingResponse.class);
        when(response.result()).thenReturn(Map.of("products", IndexMappingRecord.of(b -> b.mappings(mapping))));
        when(indices.getMapping(any(GetMappingRequest.class))).thenReturn(response);
    }

    /** Altes Mapping wie vor der Einfuehrung der Subfelder: name ohne prefix und parts. */
    private static TypeMapping legacyMapping() {
        return TypeMapping.of(m -> m.properties("name", p -> p.text(t -> t)));
    }

    private static boolean isSubfieldClause(Query clause) {
        return clause.isMatch()
                && ("name.prefix".equals(clause.match().field()) || "name.parts".equals(clause.match().field())
                || "name.compound".equals(clause.match().field()));
    }

    private static String json(Query query) {
        return serialize(query);
    }

    private static String serialize(JsonpSerializable value) {
        StringWriter writer = new StringWriter();
        try (JsonGenerator generator = JSON_MAPPER.jsonProvider().createGenerator(writer)) {
            value.serialize(generator, JSON_MAPPER);
        }
        return writer.toString();
    }

    private Query capturedQuery() throws IOException {
        return capturedRequest().query();
    }

    private SearchRequest capturedRequest() throws IOException {
        ArgumentCaptor<SearchRequest> captor = captureAll();
        return captor.getValue();
    }

    private ArgumentCaptor<SearchRequest> captureAll() throws IOException {
        ArgumentCaptor<SearchRequest> captor = ArgumentCaptor.forClass(SearchRequest.class);
        verify(client, org.mockito.Mockito.atLeastOnce()).search(captor.capture(), eq(Product.class));
        return captor;
    }
}
