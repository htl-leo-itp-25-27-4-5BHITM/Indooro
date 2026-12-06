package at.htl.perf;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import com.fasterxml.jackson.databind.node.ObjectNode;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import java.util.TreeMap;

/**
 * Report of the performance benchmarks, {@code target/perf-report.json}. Entries are merged by scenario id (the
 * benchmark classes run in one JVM in unspecified order); the whole file is rewritten on every change. Every
 * number is a work count on synthetic input.
 */
public final class PerfReport {

    public static final String FORMAT = "indooro-perf-report/1";
    public static final Path FILE = Path.of("target/perf-report.json");
    private static final ObjectMapper JSON = new ObjectMapper().enable(SerializationFeature.INDENT_OUTPUT);
    private static final PerfReport SHARED = new PerfReport(FILE);

    private final Path file;
    private final Map<String, Map<String, Object>> scenarios = new TreeMap<>();
    private final Map<String, Map<String, Object>> relative = new TreeMap<>();
    private final Map<String, Map<String, Object>> informational = new TreeMap<>();
    private final Map<String, String> notes = new TreeMap<>();

    public PerfReport(Path file) {
        this.file = file;
    }

    public static PerfReport shared() {
        return SHARED;
    }

    public synchronized void scenario(String id, Map<String, Long> metrics, String status) {
        Map<String, Object> entry = new TreeMap<>();
        entry.put("metrics", new TreeMap<>(metrics));
        entry.put("status", status);
        scenarios.put(id, entry);
        write();
    }

    public synchronized void relative(String id, double ratio, double maxRatio, String status) {
        Map<String, Object> entry = new TreeMap<>();
        entry.put("ratio", ratio);
        entry.put("maxRatio", maxRatio);
        entry.put("status", status);
        relative.put(id, entry);
        write();
    }

    public synchronized void informational(String scenario, long wallMillis) {
        Map<String, Object> entry = new TreeMap<>();
        entry.put("wallMillis", wallMillis);
        entry.put("note", "not a gate");
        informational.put(scenario, entry);
        write();
    }

    /** Free-text fact of the run (OpenSearch version, a skipped scenario, Lucene work not measured). */
    public synchronized void note(String key, String text) {
        notes.put(key, text);
        write();
    }

    synchronized ObjectNode toJson(int budgetRevision) {
        ObjectNode root = JSON.createObjectNode();
        root.put("format", FORMAT);
        root.put("origin", "synthetic");
        root.put("measure", "work-count");
        root.put("claims", "none (no production numbers)");
        root.put("budgetRevision", budgetRevision);
        root.set("scenarios", JSON.valueToTree(scenarios));
        root.set("relative", JSON.valueToTree(relative));
        root.set("informational", JSON.valueToTree(informational));
        root.set("notes", JSON.valueToTree(notes));
        return root;
    }

    private void write() {
        if (file == null) {
            return;
        }
        try {
            int revision = PerfBudgets.committed().revision();
            if (file.getParent() != null) {
                Files.createDirectories(file.getParent());
            }
            Files.writeString(file, JSON.writeValueAsString(toJson(revision)));
        } catch (IOException e) {
            throw new IllegalStateException("cannot write " + file + ": " + e.getMessage(), e);
        }
    }

    /** One line per scenario for the build log. */
    public synchronized String table() {
        StringBuilder out = new StringBuilder("perf scenario (synthetic work counts, no production numbers)\n");
        scenarios.forEach((id, entry) -> out.append(String.format("  %-34s %-9s %s%n", id, entry.get("status"),
                entry.get("metrics"))));
        relative.forEach((id, entry) -> out.append(String.format("  %-34s %-9s ratio %.3f (max %.3f)%n", id,
                entry.get("status"), entry.get("ratio"), entry.get("maxRatio"))));
        return out.toString();
    }
}
