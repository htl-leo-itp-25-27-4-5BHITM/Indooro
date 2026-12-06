package at.htl.service;

import at.htl.service.SearchQualityMetrics.KindMetrics;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * The per-kind floor comparison of the search quality gate (spec scenario "A change makes a kind worse"),
 * checked without OpenSearch on hand-written baseline and measured values.
 */
class SearchQualityBaselineTest {

    private static final ObjectMapper JSON = new ObjectMapper();

    private static final String BASELINE = """
            {"tolerance":0.02,
             "global":{"hitAt3":0.9,"mrr":0.9},
             "kinds":{
               "synonym-multi":{"hitAt3":1.0,"precisionAt3":0.9,"mrr":0.9},
               "ranking":{"hitAt3":1.0,"mrr":0.8,"top1Rate":1.0}}}
            """;

    private static JsonNode baseline() throws IOException {
        return JSON.readTree(BASELINE);
    }

    private static KindMetrics metrics(double hit, double precision, double mrr, double top1Rate) {
        return new KindMetrics(5, hit, precision, mrr, top1Rate == 0 ? 0 : 5, top1Rate);
    }

    private static final KindMetrics GLOBAL_OK = metrics(0.95, 0.9, 0.95, 0);

    @Test
    void aKindThatLosesARelevantProductIsNamedWithItsMetric() throws IOException {
        // one of five synonym-multi queries lost its product: hit@3 1.0 -> 0.8
        Map<String, KindMetrics> measured = Map.of(
                "synonym-multi", metrics(0.8, 0.9, 0.9, 0),
                "ranking", metrics(1.0, 0.9, 0.8, 1.0));

        List<String> violations = SearchQualityBaseline.violations(baseline(), measured, GLOBAL_OK);

        assertEquals(1, violations.size(), violations.toString());
        assertTrue(violations.get(0).contains("synonym-multi"), violations.get(0));
        assertTrue(violations.get(0).contains("hitAt3"), violations.get(0));
    }

    @Test
    void aDropWithinTheToleranceAndAnImprovementPass() throws IOException {
        Map<String, KindMetrics> measured = Map.of(
                "synonym-multi", metrics(1.0, 0.88, 0.92, 0),   // precision 0.02 below the floor: still inside
                "ranking", metrics(1.0, 0.1, 0.95, 1.0));       // precision has no floor for this kind; mrr better

        assertEquals(List.of(), SearchQualityBaseline.violations(baseline(), measured, GLOBAL_OK));
    }

    @Test
    void aDropJustBeyondTheToleranceFails() throws IOException {
        Map<String, KindMetrics> measured = Map.of(
                "synonym-multi", metrics(1.0, 0.879, 0.9, 0),
                "ranking", metrics(1.0, 0.0, 0.8, 1.0));

        List<String> violations = SearchQualityBaseline.violations(baseline(), measured, GLOBAL_OK);

        assertEquals(1, violations.size(), violations.toString());
        assertTrue(violations.get(0).contains("precisionAt3"), violations.get(0));
    }

    @Test
    void aPinnedTop1MissLowersTheTop1RateBelowTheFloor() throws IOException {
        Map<String, KindMetrics> measured = Map.of(
                "synonym-multi", metrics(1.0, 0.9, 0.9, 0),
                "ranking", metrics(1.0, 0.0, 0.8, 0.8));

        List<String> violations = SearchQualityBaseline.violations(baseline(), measured, GLOBAL_OK);

        assertEquals(1, violations.size(), violations.toString());
        assertTrue(violations.get(0).contains("ranking") && violations.get(0).contains("top1Rate"), violations.get(0));
    }

    @Test
    void aKindMissingFromTheBaselineIsReportedInsteadOfIgnored() throws IOException {
        Map<String, KindMetrics> measured = Map.of(
                "synonym-multi", metrics(1.0, 0.9, 0.9, 0),
                "ranking", metrics(1.0, 0.0, 0.8, 1.0),
                "brand-new-kind", metrics(1.0, 1.0, 1.0, 0));

        List<String> violations = SearchQualityBaseline.violations(baseline(), measured, GLOBAL_OK);

        assertEquals(1, violations.size(), violations.toString());
        assertTrue(violations.get(0).contains("brand-new-kind"), violations.get(0));
    }

    @Test
    void theGlobalFloorIsCheckedToo() throws IOException {
        Map<String, KindMetrics> measured = Map.of(
                "synonym-multi", metrics(1.0, 0.9, 0.9, 0),
                "ranking", metrics(1.0, 0.0, 0.8, 1.0));

        List<String> violations = SearchQualityBaseline.violations(baseline(), measured, metrics(0.8, 0.9, 0.95, 0));

        assertEquals(1, violations.size(), violations.toString());
        assertTrue(violations.get(0).contains("global") && violations.get(0).contains("hitAt3"), violations.get(0));
    }

    @Test
    void anEmptySkeletonHasNoValuesAndTheCommittedBaselineHas() throws IOException {
        assertFalse(SearchQualityBaseline.hasValues(JSON.readTree("{\"kinds\":{}}")));
        assertFalse(SearchQualityBaseline.hasValues(JSON.createObjectNode()));
        try (var in = SearchQualityBaselineTest.class.getResourceAsStream(SearchQualityBaseline.RESOURCE)) {
            assertTrue(SearchQualityBaseline.hasValues(JSON.readTree(in)));
        }
    }
}
