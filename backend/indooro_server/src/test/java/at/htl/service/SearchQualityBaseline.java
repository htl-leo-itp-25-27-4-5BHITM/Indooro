package at.htl.service;

import at.htl.service.SearchQualityMetrics.KindMetrics;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * Committed per-kind floor of the search quality test ({@code search-quality/baseline.json}). The values are
 * measured by the test on the self-written query set (demo catalogue plus invented extra products) and are not
 * production or user metrics. Comparison is pure and unit tested.
 */
final class SearchQualityBaseline {

    static final String ORIGIN = "demo-catalogue plus invented extra products, self-written queries";
    static final String RESOURCE = "/search-quality/baseline.json";
    private static final ObjectMapper JSON = new ObjectMapper();
    private static final List<String> METRICS = List.of("hitAt3", "precisionAt3", "mrr", "top1Rate");

    private SearchQualityBaseline() {
    }

    /** True when the baseline file holds per-kind values (an empty skeleton does not). */
    static boolean hasValues(JsonNode baseline) {
        return baseline != null && baseline.path("kinds").size() > 0;
    }

    /**
     * Failure messages: one per kind and metric that is lower than baseline minus tolerance, plus one per kind
     * that is missing from the baseline. Empty list means the gate passes.
     */
    static List<String> violations(JsonNode baseline, Map<String, KindMetrics> measured, KindMetrics global) {
        List<String> out = new ArrayList<>();
        double tolerance = baseline.path("tolerance").asDouble(0.02);
        JsonNode globalNode = baseline.path("global");
        for (String metric : METRICS) {
            if (globalNode.has(metric)) {
                check(out, "global", metric, globalNode.get(metric).asDouble(), value(global, metric), tolerance);
            }
        }
        JsonNode kinds = baseline.path("kinds");
        measured.forEach((kind, metrics) -> {
            JsonNode node = kinds.get(kind);
            if (node == null) {
                out.add("kind \"" + kind + "\" is not in baseline.json (add it with its measured values)");
                return;
            }
            for (String metric : METRICS) {
                if (node.has(metric)) {
                    check(out, kind, metric, node.get(metric).asDouble(), value(metrics, metric), tolerance);
                }
            }
        });
        return out;
    }

    /** The baseline a first run proposes: measured values, tolerance 0.02, origin label. */
    static String candidateJson(Map<String, KindMetrics> measured, KindMetrics global) throws IOException {
        ObjectNode root = JSON.createObjectNode();
        root.put("origin", ORIGIN);
        root.put("tolerance", 0.02);
        root.set("global", metricsNode(global, false));
        ObjectNode kinds = root.putObject("kinds");
        measured.forEach((kind, m) -> kinds.set(kind, metricsNode(m, true)));
        return JSON.writerWithDefaultPrettyPrinter().writeValueAsString(root) + "\n";
    }

    private static ObjectNode metricsNode(KindMetrics m, boolean withQueries) {
        ObjectNode n = JSON.createObjectNode();
        if (withQueries) n.put("queries", m.queries());
        n.put("hitAt3", round(m.hitAt3()));
        n.put("precisionAt3", round(m.precisionAt3()));
        n.put("mrr", round(m.mrr()));
        if (m.top1Queries() > 0) n.put("top1Rate", round(m.top1Rate()));
        return n;
    }

    private static void check(List<String> out, String kind, String metric, double floor, double actual, double tolerance) {
        if (actual < floor - tolerance) {
            out.add(String.format(Locale.ROOT, "kind %s: %s %.3f is below baseline %.3f minus tolerance %.2f",
                    kind, metric, actual, floor, tolerance));
        }
    }

    private static double value(KindMetrics m, String metric) {
        return switch (metric) {
            case "hitAt3" -> m.hitAt3();
            case "precisionAt3" -> m.precisionAt3();
            case "mrr" -> m.mrr();
            case "top1Rate" -> m.top1Rate();
            default -> throw new IllegalArgumentException(metric);
        };
    }

    private static double round(double v) {
        return Math.round(v * 1000.0) / 1000.0;
    }
}
