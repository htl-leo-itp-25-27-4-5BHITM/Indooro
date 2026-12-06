package at.htl.perf;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Labels and merge-by-id of the report; writes only to a temporary file. */
class PerfReportTest {

    @Test
    void reportCarriesLabelsRevisionAndStatusPerScenario() throws IOException {
        Path file = Files.createTempFile("perf-report", ".json");
        PerfReport report = new PerfReport(file);
        report.scenario("a", Map.of("m", 1L), "pass");
        report.scenario("b", Map.of("m", 2L), "improved");
        report.informational("a", 12);
        JsonNode json = new ObjectMapper().readTree(Files.readString(file));
        assertEquals("indooro-perf-report/1", json.get("format").asText());
        assertEquals("synthetic", json.get("origin").asText());
        assertEquals("work-count", json.get("measure").asText());
        assertTrue(json.get("claims").asText().contains("no production numbers"));
        assertEquals(PerfBudgets.committed().revision(), json.get("budgetRevision").asInt());
        assertEquals("pass", json.at("/scenarios/a/status").asText());
        assertEquals("improved", json.at("/scenarios/b/status").asText());
        assertEquals(2, json.at("/scenarios/b/metrics/m").asInt());
        assertEquals("not a gate", json.at("/informational/a/note").asText());
        assertEquals(12, json.at("/informational/a/wallMillis").asInt());
        Files.delete(file);
    }

    @Test
    void sameScenarioIdIsMergedNotDuplicated() throws IOException {
        Path file = Files.createTempFile("perf-report", ".json");
        PerfReport report = new PerfReport(file);
        report.scenario("a", Map.of("m", 1L), "fail");
        report.scenario("a", Map.of("m", 5L), "pass");
        JsonNode json = new ObjectMapper().readTree(Files.readString(file));
        assertEquals(1, json.get("scenarios").size());
        assertEquals(5, json.at("/scenarios/a/metrics/m").asInt());
        assertEquals("pass", json.at("/scenarios/a/status").asText());
        Files.delete(file);
    }

    @Test
    void tableMentionsTheScenariosAndTheLabel() {
        PerfReport report = new PerfReport(null);
        report.scenario("routing.x", Map.of("floodPops", 3L), "pass");
        report.relative("rule", 1.5, 2.0, "pass");
        String table = report.table();
        assertTrue(table.contains("routing.x") && table.contains("floodPops=3") && table.contains("rule"), table);
        assertTrue(table.contains("no production numbers"));
        assertFalse(table.contains("wallMillis"));
    }

    @Test
    void noteIsKept() throws IOException {
        Path file = Files.createTempFile("perf-report", ".json");
        PerfReport report = new PerfReport(file);
        report.note("search.work.luceneWork", "not measured");
        assertEquals("not measured", new ObjectMapper().readTree(Files.readString(file)).at("/notes/search.work.luceneWork").asText());
        Files.delete(file);
    }
}
