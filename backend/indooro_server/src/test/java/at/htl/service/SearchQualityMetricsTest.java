package at.htl.service;

import at.htl.service.SearchQualityMetrics.KindMetrics;
import at.htl.service.SearchQualityMetrics.QueryResult;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Hand-computed values for the pure metric arithmetic; runs without OpenSearch. */
class SearchQualityMetricsTest {

    private static final double EPS = 1e-9;

    @Test
    void hitAt3IsTrueWhenARelevantIdIsInTheFirstThree() {
        assertTrue(SearchQualityMetrics.hitAtK(List.of(5, 6, 7, 8), Set.of(7), 3));
    }

    @Test
    void hitAt3IsFalseWhenTheRelevantIdIsFourth() {
        assertFalse(SearchQualityMetrics.hitAtK(List.of(5, 6, 7, 8), Set.of(8), 3));
    }

    @Test
    void strictPrecisionWithTwoRelevantIdsAndOneInTopThreeIsHalf() {
        assertEquals(0.5, SearchQualityMetrics.strictPrecisionAtK(List.of(1, 2, 3, 4), Set.of(2, 9), 3), EPS);
    }

    @Test
    void strictPrecisionDividesByMinOfKAndRelevantCount() {
        assertEquals(1.0, SearchQualityMetrics.strictPrecisionAtK(List.of(1, 2, 3), Set.of(1), 3), EPS);
        assertEquals(2.0 / 3.0, SearchQualityMetrics.strictPrecisionAtK(List.of(1, 2, 3), Set.of(1, 2, 8, 9), 3), EPS);
    }

    @Test
    void mrrWithFirstRelevantAtRankThreeIsOneThird() {
        assertEquals(1.0 / 3.0, SearchQualityMetrics.reciprocalRank(List.of(4, 5, 6, 7), Set.of(6, 7), 10), EPS);
    }

    @Test
    void mrrIsZeroWhenNoRelevantIdIsReturned() {
        assertEquals(0.0, SearchQualityMetrics.reciprocalRank(List.of(4, 5), Set.of(6), 10), EPS);
    }

    @Test
    void mrrIgnoresRelevantIdsBeyondTheDepth() {
        assertEquals(0.0, SearchQualityMetrics.reciprocalRank(List.of(1, 2, 3, 4), Set.of(4), 3), EPS);
    }

    @Test
    void top1HitAndMiss() {
        assertTrue(SearchQualityMetrics.top1Hit(List.of(9, 1), 9));
        assertFalse(SearchQualityMetrics.top1Hit(List.of(1, 9), 9));
        assertFalse(SearchQualityMetrics.top1Hit(List.of(), 9));
        assertFalse(SearchQualityMetrics.top1Hit(List.of(9), null));
    }

    @Test
    void top1MissInSecondPlaceLowersTheQueryMrrToOneHalf() {
        QueryResult second = new QueryResult("ranking", Set.of(9), 9, List.of(1, 9, 3));
        assertEquals(0.5, SearchQualityMetrics.queryReciprocalRank(second), EPS);
    }

    @Test
    void aggregationPerKindIsHandComputed() {
        List<QueryResult> results = List.of(
                new QueryResult("plain", Set.of(1), null, List.of(1, 2, 3)),          // hit, p=1, rr=1
                new QueryResult("plain", Set.of(7, 8), null, List.of(5, 6, 7)),       // hit, p=0.5, rr=1/3
                new QueryResult("ranking", Set.of(4), 4, List.of(3, 4)),              // hit, p=1, rr=1/2, top1 miss
                new QueryResult("ranking", Set.of(9), 9, List.of(1, 2, 3, 9)));       // miss, p=0, rr=1/4, top1 miss

        Map<String, KindMetrics> kinds = SearchQualityMetrics.byKind(results);

        KindMetrics plain = kinds.get("plain");
        assertEquals(2, plain.queries());
        assertEquals(1.0, plain.hitAt3(), EPS);
        assertEquals(0.75, plain.precisionAt3(), EPS);
        assertEquals((1.0 + 1.0 / 3.0) / 2.0, plain.mrr(), EPS);
        assertEquals(0, plain.top1Queries());

        KindMetrics ranking = kinds.get("ranking");
        assertEquals(0.5, ranking.hitAt3(), EPS);
        assertEquals(0.5, ranking.precisionAt3(), EPS);
        assertEquals((0.5 + 0.25) / 2.0, ranking.mrr(), EPS);
        assertEquals(2, ranking.top1Queries());
        assertEquals(0.0, ranking.top1Rate(), EPS);
    }

    @Test
    void emptyResultListGivesZeroes() {
        KindMetrics empty = SearchQualityMetrics.aggregate(List.of());
        assertEquals(0, empty.queries());
        assertEquals(0.0, empty.mrr(), EPS);
        assertTrue(SearchQualityMetrics.byKind(List.of()).isEmpty());
    }

    @Test
    void queryWithoutResultsCountsAsMiss() {
        KindMetrics m = SearchQualityMetrics.aggregate(List.of(new QueryResult("plain", Set.of(1), null, List.of())));
        assertEquals(0.0, m.hitAt3(), EPS);
        assertEquals(0.0, m.mrr(), EPS);
    }
}
