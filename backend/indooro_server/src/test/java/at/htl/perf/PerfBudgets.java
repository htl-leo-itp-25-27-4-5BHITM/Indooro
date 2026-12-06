package at.htl.perf;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import com.fasterxml.jackson.databind.node.ObjectNode;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/**
 * Budget file of the performance benchmarks ({@code src/test/resources/perf/budgets.json}) and the rules that
 * compare measured work counts with it. Every value is an integer work metric on synthetic input; nothing here
 * reads a clock.
 */
public final class PerfBudgets {

    public static final String FORMAT = "indooro-perf-budgets/1";
    public static final Path COMMITTED = Path.of("src/test/resources/perf/budgets.json");
    public static final Path PROPOSAL = Path.of("target/perf-budgets.proposed.json");
    public static final String PROPOSE_PROPERTY = "perf.proposeBudgets";
    private static final ObjectMapper JSON = new ObjectMapper().enable(SerializationFeature.INDENT_OUTPUT);
    private static final String READ_ME = "see backend/indooro_server/src/test/resources/perf/README.md";

    public record Budget(long recorded, long max, Long min) {
    }

    public record Relative(String id, String metric, String numerator, String denominator, double expectedRatio,
                           double maxRatio) {
    }

    /** Outcome of one scenario check: {@code pass} or {@code improved} (a metric below its recorded value). */
    public record Result(String scenario, Map<String, Long> metrics, String status) {
    }

    public record RelativeOutcome(String id, double ratio, double maxRatio) {
    }

    private final String format;
    private final int revision;
    private final String changeReason;
    private final String provenance;
    private final int headroomPercent;
    private final Map<String, Map<String, Budget>> scenarios = new LinkedHashMap<>();
    private final List<Relative> relative = new ArrayList<>();
    private final Map<String, Map<String, Long>> proposed = new TreeMap<>();

    private final PerfReport report;

    private PerfBudgets(JsonNode root, PerfReport report) {
        this.report = report;
        format = text(root, "format");
        revision = root.path("revision").asInt(0);
        changeReason = text(root, "changeReason");
        provenance = text(root, "provenance");
        headroomPercent = root.path("headroomPercent").asInt(-1);
        Iterator<Map.Entry<String, JsonNode>> scenarioIt = root.path("scenarios").fields();
        while (scenarioIt.hasNext()) {
            Map.Entry<String, JsonNode> scenario = scenarioIt.next();
            Map<String, Budget> metrics = new LinkedHashMap<>();
            Iterator<Map.Entry<String, JsonNode>> metricIt = scenario.getValue().fields();
            while (metricIt.hasNext()) {
                Map.Entry<String, JsonNode> metric = metricIt.next();
                JsonNode node = metric.getValue();
                metrics.put(metric.getKey(), new Budget(node.path("recorded").asLong(-1), node.path("max").asLong(-1),
                        node.has("min") ? node.get("min").asLong() : null));
            }
            scenarios.put(scenario.getKey(), metrics);
        }
        for (JsonNode rule : root.path("relative")) {
            relative.add(new Relative(text(rule, "id"), text(rule, "metric"), text(rule, "numerator"),
                    text(rule, "denominator"), rule.path("expectedRatio").asDouble(Double.NaN),
                    rule.path("maxRatio").asDouble(Double.NaN)));
        }
    }

    private static String text(JsonNode node, String field) {
        return node.path(field).asText("");
    }

    /** Parses a budget document; results go to a private report that is never written (tests of the rules). */
    public static PerfBudgets parse(String json) {
        return parse(json, new PerfReport(null));
    }

    private static PerfBudgets parse(String json, PerfReport report) {
        try {
            return new PerfBudgets(JSON.readTree(json), report);
        } catch (IOException e) {
            throw new IllegalStateException("budget file is not valid JSON: " + e.getMessage(), e);
        }
    }

    public static PerfBudgets load(Path path) {
        return load(path, new PerfReport(null));
    }

    private static PerfBudgets load(Path path, PerfReport report) {
        try {
            return parse(Files.readString(path), report);
        } catch (IOException e) {
            throw new IllegalStateException("budget file cannot be read: " + path + ": " + e.getMessage(), e);
        } catch (IllegalStateException e) {
            throw new IllegalStateException(path + ": " + e.getMessage(), e);
        }
    }

    private static PerfBudgets cached;

    /** The committed file, loaded once per JVM. A missing or malformed file fails every benchmark. */
    public static synchronized PerfBudgets committed() {
        if (cached == null) {
            cached = load(COMMITTED, PerfReport.shared());
        }
        return cached;
    }

    public int revision() {
        return revision;
    }

    public static boolean proposing() {
        return Boolean.getBoolean(PROPOSE_PROPERTY);
    }

    /** {@code ceil(recorded * (100 + percent) / 100)} in integer arithmetic. */
    public static long maxWithHeadroom(long recorded, int percent) {
        return (recorded * (100L + percent) + 99L) / 100L;
    }

    /** Rule violations of the file itself (pure; the benchmarks do not need to run). Empty when valid. */
    public List<String> problems() {
        List<String> problems = new ArrayList<>();
        if (!FORMAT.equals(format)) {
            problems.add("format must be " + FORMAT + ", is '" + format + "'");
        }
        if (revision < 1) {
            problems.add("revision must be at least 1");
        }
        if (changeReason.isBlank()) {
            problems.add("changeReason must not be blank");
        }
        if (!"synthetic".equals(provenance)) {
            problems.add("provenance must be synthetic, is '" + provenance + "'");
        }
        if (headroomPercent < 0) {
            problems.add("headroomPercent must be 0 or more");
        }
        scenarios.forEach((scenario, metrics) -> metrics.forEach((metric, budget) -> {
            String where = scenario + "/" + metric;
            if (budget.recorded() < 0) {
                problems.add(where + ": recorded missing or negative");
            }
            if (budget.max() < budget.recorded()) {
                problems.add(where + ": max " + budget.max() + " is below recorded " + budget.recorded());
            }
            long limit = (budget.recorded() * (100L + 2L * Math.max(headroomPercent, 0)) + 99L) / 100L;
            if (budget.max() > limit) {
                problems.add(where + ": max " + budget.max() + " exceeds " + limit + " (twice the headroom)");
            }
            if (budget.min() != null && budget.min() > budget.recorded()) {
                problems.add(where + ": min " + budget.min() + " is above recorded " + budget.recorded());
            }
        }));
        java.util.Set<String> ids = new java.util.HashSet<>();
        for (Relative rule : relative) {
            String where = "relative " + rule.id();
            if (rule.id().isBlank() || !ids.add(rule.id())) {
                problems.add(where + ": id missing or duplicated");
            }
            for (String name : List.of(rule.numerator(), rule.denominator())) {
                Map<String, Budget> metrics = scenarios.get(name);
                if (metrics == null) {
                    problems.add(where + ": unknown scenario " + name);
                } else if (!metrics.containsKey(rule.metric())) {
                    problems.add(where + ": scenario " + name + " has no metric " + rule.metric());
                }
            }
            if (!(rule.maxRatio() >= rule.expectedRatio())) {
                problems.add(where + ": maxRatio must not be below expectedRatio");
            }
        }
        return problems;
    }

    /**
     * Compares the measured metrics of one scenario with the budget. Fails with one message that lists every
     * violated metric. In proposal mode the values are also collected for {@link #writeProposal}.
     */
    public Result check(String scenario, Map<String, Long> measured) {
        if (proposing()) {
            propose(scenario, measured);
        }
        Map<String, Budget> budget = scenarios.get(scenario);
        if (budget == null) {
            throw failed(scenario, measured, List.of("no budget for scenario " + scenario));
        }
        List<String> violations = new ArrayList<>();
        boolean improved = false;
        for (Map.Entry<String, Long> entry : new TreeMap<>(measured).entrySet()) {
            Budget b = budget.get(entry.getKey());
            long value = entry.getValue();
            if (b == null) {
                violations.add("no budget for " + entry.getKey() + " (measured " + value + "); add it to budgets.json");
                continue;
            }
            if (value > b.max()) {
                violations.add(entry.getKey() + ": measured " + value + " is above max " + b.max() + " (recorded "
                        + b.recorded() + ")");
            } else if (b.min() != null && value < b.min()) {
                violations.add(entry.getKey() + ": measured " + value + " is below minimum " + b.min()
                        + " (recorded " + b.recorded() + ")");
            } else if (value < b.recorded()) {
                improved = true;
            }
        }
        for (String metric : budget.keySet()) {
            if (!measured.containsKey(metric)) {
                violations.add("stale budget for " + metric + " (not measured)");
            }
        }
        if (!violations.isEmpty()) {
            throw failed(scenario, measured, violations);
        }
        String status = improved ? "improved" : "pass";
        report.scenario(scenario, measured, status);
        return new Result(scenario, measured, status);
    }

    private AssertionError failed(String scenario, Map<String, Long> measured, List<String> violations) {
        report.scenario(scenario, measured, "fail");
        return new AssertionError("performance budget violated in scenario " + scenario + " (budget revision "
                + revision + "):\n  " + String.join("\n  ", violations) + "\n" + READ_ME);
    }

    /**
     * Evaluates every relative rule whose two scenarios are both in {@code results}; rules for scenarios that
     * were not measured in this run (for example skipped OpenSearch scenarios) are not evaluated.
     */
    public List<RelativeOutcome> checkRelative(Map<String, Map<String, Long>> results) {
        List<RelativeOutcome> outcomes = new ArrayList<>();
        List<String> violations = new ArrayList<>();
        for (Relative rule : relative) {
            Map<String, Long> top = results.get(rule.numerator());
            Map<String, Long> bottom = results.get(rule.denominator());
            if (top == null || bottom == null) {
                continue;
            }
            Long numerator = top.get(rule.metric());
            Long denominator = bottom.get(rule.metric());
            if (numerator == null || denominator == null) {
                violations.add(rule.id() + ": metric " + rule.metric() + " not measured in both scenarios");
                continue;
            }
            if (denominator == 0) {
                violations.add(rule.id() + ": denominator is 0 (" + rule.denominator() + "/" + rule.metric()
                        + "), ratio undefined");
                continue;
            }
            double ratio = (double) numerator / (double) denominator;
            outcomes.add(new RelativeOutcome(rule.id(), ratio, rule.maxRatio()));
            if (ratio > rule.maxRatio()) {
                violations.add(rule.id() + ": " + rule.metric() + " " + rule.numerator() + "/" + rule.denominator()
                        + " = " + numerator + "/" + denominator + " = ratio " + ratio + " is above maxRatio "
                        + rule.maxRatio() + " (expected " + rule.expectedRatio() + ")");
            }
            report.relative(rule.id(), ratio, rule.maxRatio(), ratio > rule.maxRatio() ? "fail" : "pass");
        }
        if (!violations.isEmpty()) {
            throw new AssertionError("relative performance budget violated (budget revision " + revision + "):\n  "
                    + String.join("\n  ", violations) + "\n" + READ_ME);
        }
        return outcomes;
    }

    /** Remembers measured values for the proposal file. */
    public void propose(String scenario, Map<String, Long> measured) {
        proposed.put(scenario, new TreeMap<>(measured));
    }

    /** Writes the measured values with the headroom applied. Never touches the committed file. */
    public void writeProposal(Path target) throws IOException {
        if (target.toAbsolutePath().equals(COMMITTED.toAbsolutePath())) {
            throw new IllegalArgumentException("a proposal never overwrites the committed budget file");
        }
        ObjectNode root = JSON.createObjectNode();
        root.put("format", FORMAT);
        root.put("revision", revision);
        root.put("changeReason", "PROPOSAL: set a reason and raise the revision before committing");
        root.put("provenance", "synthetic");
        root.put("headroomPercent", headroomPercent);
        ObjectNode all = root.putObject("scenarios");
        proposed.forEach((scenario, metrics) -> {
            ObjectNode node = all.putObject(scenario);
            metrics.forEach((metric, value) -> {
                ObjectNode m = node.putObject(metric);
                m.put("recorded", value);
                m.put("max", maxWithHeadroom(value, headroomPercent));
            });
        });
        root.set("relative", JSON.valueToTree(relative));
        if (target.getParent() != null) {
            Files.createDirectories(target.getParent());
        }
        Files.writeString(target, JSON.writeValueAsString(root));
    }

    /** Writes the proposal to {@link #PROPOSAL} when {@code -Dperf.proposeBudgets=true}. */
    public void writeProposalIfRequested() {
        if (!proposing()) {
            return;
        }
        try {
            writeProposal(PROPOSAL);
        } catch (IOException e) {
            throw new IllegalStateException("cannot write " + PROPOSAL + ": " + e.getMessage(), e);
        }
    }
}
