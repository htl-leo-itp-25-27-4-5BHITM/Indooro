package at.htl.service;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.TreeMap;

/**
 * Pure metric arithmetic for the search quality test (no CDI, no OpenSearch).
 *
 * <p>All numbers computed with it describe the self-written query set on the demo catalogue plus the invented
 * extra products. They are test-set numbers, not production or user metrics.
 */
final class SearchQualityMetrics {

    static final int TOP_K = 3;
    /** MRR looks at the first ten results (the size the quality test requests). */
    static final int MRR_DEPTH = 10;

    private SearchQualityMetrics() {
    }

    /** One executed query: the judgement and the ranked product ids that came back (best first). */
    record QueryResult(String kind, Set<Integer> relevantIds, Integer top1, List<Integer> rankedIds) {}

    record KindMetrics(int queries, double hitAt3, double precisionAt3, double mrr, int top1Queries, double top1Rate) {}

    /** At least one relevant id within the first {@code k} results. */
    static boolean hitAtK(List<Integer> ranked, Set<Integer> relevant, int k) {
        return relevantInTop(ranked, relevant, k) > 0;
    }

    /** Relevant ids in the first {@code k}, divided by min(k, number of relevant ids): strict precision. */
    static double strictPrecisionAtK(List<Integer> ranked, Set<Integer> relevant, int k) {
        int denominator = Math.min(k, relevant.size());
        return denominator == 0 ? 0.0 : relevantInTop(ranked, relevant, k) / (double) denominator;
    }

    /** 1/rank of the first relevant id within {@code depth} results, 0 when absent. */
    static double reciprocalRank(List<Integer> ranked, Set<Integer> relevant, int depth) {
        int limit = Math.min(depth, ranked.size());
        for (int i = 0; i < limit; i++) {
            if (relevant.contains(ranked.get(i))) {
                return 1.0 / (i + 1);
            }
        }
        return 0.0;
    }

    /** True when the required first product is first. */
    static boolean top1Hit(List<Integer> ranked, Integer top1) {
        return top1 != null && !ranked.isEmpty() && top1.equals(ranked.get(0));
    }

    /**
     * Reciprocal rank used for the MRR of a query: for rows with a {@code top1} id it is the rank of that id (so a
     * correct product in second place lowers the MRR), otherwise the rank of the first relevant id.
     */
    static double queryReciprocalRank(QueryResult result) {
        Set<Integer> target = result.top1() != null ? Set.of(result.top1()) : result.relevantIds();
        return reciprocalRank(result.rankedIds(), target, MRR_DEPTH);
    }

    static KindMetrics aggregate(List<QueryResult> results) {
        if (results.isEmpty()) {
            return new KindMetrics(0, 0, 0, 0, 0, 0);
        }
        double hits = 0;
        double precision = 0;
        double mrr = 0;
        int top1Queries = 0;
        int top1Hits = 0;
        for (QueryResult r : results) {
            if (hitAtK(r.rankedIds(), r.relevantIds(), TOP_K)) hits++;
            precision += strictPrecisionAtK(r.rankedIds(), r.relevantIds(), TOP_K);
            mrr += queryReciprocalRank(r);
            if (r.top1() != null) {
                top1Queries++;
                if (top1Hit(r.rankedIds(), r.top1())) top1Hits++;
            }
        }
        int n = results.size();
        return new KindMetrics(n, hits / n, precision / n, mrr / n, top1Queries,
                top1Queries == 0 ? 0.0 : top1Hits / (double) top1Queries);
    }

    static TreeMap<String, KindMetrics> byKind(List<QueryResult> results) {
        TreeMap<String, List<QueryResult>> grouped = new TreeMap<>();
        for (QueryResult r : results) {
            grouped.computeIfAbsent(r.kind(), k -> new ArrayList<>()).add(r);
        }
        TreeMap<String, KindMetrics> out = new TreeMap<>();
        grouped.forEach((kind, list) -> out.put(kind, aggregate(list)));
        return out;
    }

    private static int relevantInTop(List<Integer> ranked, Set<Integer> relevant, int k) {
        int count = 0;
        int limit = Math.min(k, ranked.size());
        for (int i = 0; i < limit; i++) {
            if (relevant.contains(ranked.get(i))) count++;
        }
        return count;
    }
}
