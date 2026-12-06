package at.htl.perf;

import org.junit.jupiter.api.Test;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Pure tests of the budget file rules and of the evaluation. No Quarkus, no OpenSearch. */
class PerfBudgetsTest {

    private static String file(String reason, int headroom, String scenarios, String relative) {
        return "{\"format\":\"indooro-perf-budgets/1\",\"revision\":1,\"changeReason\":\"" + reason
                + "\",\"provenance\":\"synthetic\",\"headroomPercent\":" + headroom
                + ",\"scenarios\":" + scenarios + ",\"relative\":" + relative + "}";
    }

    private static final String ONE = "{\"s\":{\"m\":{\"recorded\":1000,\"max\":1100}}}";

    private static PerfBudgets one() {
        return PerfBudgets.parse(file("test", 10, ONE, "[]"));
    }

    @Test
    void committedFileIsValid() throws Exception {
        PerfBudgets budgets = PerfBudgets.load(PerfBudgets.COMMITTED);
        assertEquals(List.of(), budgets.problems());
        assertTrue(budgets.revision() >= 1);
    }

    @Test
    void measuredValueWithinBudgetPasses() {
        assertEquals("pass", one().check("s", Map.of("m", 1080L)).status());
    }

    @Test
    void valueBelowRecordedIsImproved() {
        assertEquals("improved", one().check("s", Map.of("m", 900L)).status());
    }

    @Test
    void regressionMessageNamesScenarioMetricAndNumbers() {
        AssertionError error = assertThrows(AssertionError.class, () -> one().check("s", Map.of("m", 1101L)));
        String message = error.getMessage();
        assertTrue(message.contains("s") && message.contains("m"), message);
        assertTrue(message.contains("1101") && message.contains("1000") && message.contains("1100"), message);
        assertTrue(message.contains("README.md"), message);
    }

    @Test
    void messageListsEveryViolatedMetric() {
        PerfBudgets budgets = PerfBudgets.parse(file("test", 10,
                "{\"s\":{\"a\":{\"recorded\":10,\"max\":11},\"b\":{\"recorded\":20,\"max\":22}}}", "[]"));
        AssertionError error = assertThrows(AssertionError.class, () -> budgets.check("s", Map.of("a", 50L, "b", 60L)));
        assertTrue(error.getMessage().contains("a: measured 50") && error.getMessage().contains("b: measured 60"),
                error.getMessage());
    }

    @Test
    void unbudgetedMetricFails() {
        AssertionError error = assertThrows(AssertionError.class,
                () -> one().check("s", Map.of("m", 1000L, "tokens.compound", 5L)));
        assertTrue(error.getMessage().contains("no budget for tokens.compound"), error.getMessage());
    }

    @Test
    void unknownScenarioFails() {
        AssertionError error = assertThrows(AssertionError.class, () -> one().check("other", Map.of("m", 1L)));
        assertTrue(error.getMessage().contains("no budget for scenario other"), error.getMessage());
    }

    @Test
    void staleBudgetEntryFails() {
        AssertionError error = assertThrows(AssertionError.class, () -> one().check("s", Map.of()));
        assertTrue(error.getMessage().contains("stale budget for m"), error.getMessage());
    }

    @Test
    void minimumGuardsAgainstLostResults() {
        PerfBudgets budgets = PerfBudgets.parse(file("test", 10,
                "{\"s\":{\"hitsTotal\":{\"recorded\":100,\"max\":110,\"min\":90}}}", "[]"));
        assertEquals("improved", budgets.check("s", Map.of("hitsTotal", 95L)).status());
        AssertionError error = assertThrows(AssertionError.class, () -> budgets.check("s", Map.of("hitsTotal", 89L)));
        assertTrue(error.getMessage().contains("below minimum 90"), error.getMessage());
    }

    @Test
    void inflatedHeadroomIsRejected() {
        PerfBudgets budgets = PerfBudgets.parse(file("test", 10,
                "{\"s\":{\"m\":{\"recorded\":1000,\"max\":5000}}}", "[]"));
        assertTrue(budgets.problems().stream().anyMatch(p -> p.contains("exceeds 1200")), budgets.problems().toString());
    }

    @Test
    void maxBelowRecordedIsRejected() {
        PerfBudgets budgets = PerfBudgets.parse(file("test", 10,
                "{\"s\":{\"m\":{\"recorded\":1000,\"max\":999}}}", "[]"));
        assertTrue(budgets.problems().stream().anyMatch(p -> p.contains("below recorded")), budgets.problems().toString());
    }

    @Test
    void blankReasonIsRejected() {
        PerfBudgets budgets = PerfBudgets.parse(file("  ", 10, ONE, "[]"));
        assertTrue(budgets.problems().stream().anyMatch(p -> p.contains("changeReason")), budgets.problems().toString());
    }

    @Test
    void relativeRuleWithUnknownScenarioOrMetricIsRejected() {
        String twoScenarios = "{\"a\":{\"m\":{\"recorded\":10,\"max\":11}},\"b\":{\"m\":{\"recorded\":100,\"max\":110}}}";
        PerfBudgets unknownScenario = PerfBudgets.parse(file("test", 10, twoScenarios,
                "[{\"id\":\"r\",\"metric\":\"m\",\"numerator\":\"b\",\"denominator\":\"zzz\",\"expectedRatio\":10,\"maxRatio\":11}]"));
        assertTrue(unknownScenario.problems().stream().anyMatch(p -> p.contains("zzz")));
        PerfBudgets unknownMetric = PerfBudgets.parse(file("test", 10, twoScenarios,
                "[{\"id\":\"r\",\"metric\":\"other\",\"numerator\":\"b\",\"denominator\":\"a\",\"expectedRatio\":10,\"maxRatio\":11}]"));
        assertTrue(unknownMetric.problems().stream().anyMatch(p -> p.contains("other")));
        PerfBudgets maxBelowExpected = PerfBudgets.parse(file("test", 10, twoScenarios,
                "[{\"id\":\"r\",\"metric\":\"m\",\"numerator\":\"b\",\"denominator\":\"a\",\"expectedRatio\":10,\"maxRatio\":9}]"));
        assertTrue(maxBelowExpected.problems().stream().anyMatch(p -> p.contains("maxRatio")));
    }

    private static PerfBudgets linear() {
        return PerfBudgets.parse(file("test", 10,
                "{\"small\":{\"floodPops\":{\"recorded\":8000,\"max\":8800}},\"large\":{\"floodPops\":{\"recorded\":800000,\"max\":880000}}}",
                "[{\"id\":\"linear\",\"metric\":\"floodPops\",\"numerator\":\"large\",\"denominator\":\"small\",\"expectedRatio\":100,\"maxRatio\":110}]"));
    }

    @Test
    void linearGrowthPasses() {
        List<PerfBudgets.RelativeOutcome> outcomes = linear().checkRelative(Map.of(
                "small", Map.of("floodPops", 8000L), "large", Map.of("floodPops", 800000L)));
        assertEquals(1, outcomes.size());
        assertEquals(100.0, outcomes.get(0).ratio(), 1e-9);
    }

    @Test
    void superLinearGrowthFailsAndNamesBothScenarios() {
        AssertionError error = assertThrows(AssertionError.class, () -> linear().checkRelative(Map.of(
                "small", Map.of("floodPops", 8000L), "large", Map.of("floodPops", 1600000L))));
        assertTrue(error.getMessage().contains("large") && error.getMessage().contains("small")
                && error.getMessage().contains("200"), error.getMessage());
    }

    @Test
    void zeroDenominatorFailsWithMessage() {
        AssertionError error = assertThrows(AssertionError.class, () -> linear().checkRelative(Map.of(
                "small", Map.of("floodPops", 0L), "large", Map.of("floodPops", 10L))));
        assertTrue(error.getMessage().contains("denominator is 0"), error.getMessage());
    }

    @Test
    void ruleWithoutBothMeasuredScenariosIsSkipped() {
        assertTrue(linear().checkRelative(Map.of("small", Map.of("floodPops", 8000L))).isEmpty());
    }

    @Test
    void proposalHasMaxWithHeadroomAndNeverTouchesCommittedFile() throws Exception {
        Path committed = PerfBudgets.COMMITTED;
        String before = Files.readString(committed);
        PerfBudgets budgets = one();
        Path out = Files.createTempFile("perf-proposal", ".json");
        budgets.propose("s", Map.of("m", 2000L));
        budgets.writeProposal(out);
        String proposal = Files.readString(out);
        assertTrue(proposal.contains("\"recorded\" : 2000") && proposal.contains("\"max\" : 2200"), proposal);
        assertEquals(before, Files.readString(committed));
        assertFalse(out.equals(committed));
        Files.delete(out);
    }

    @Test
    void headroomMaxRoundsUp() {
        assertEquals(11, PerfBudgets.maxWithHeadroom(10, 10));
        assertEquals(2, PerfBudgets.maxWithHeadroom(1, 10));
        assertEquals(2, PerfBudgets.maxWithHeadroom(1, 100));
        assertEquals(0, PerfBudgets.maxWithHeadroom(0, 10));
        assertEquals(67358, PerfBudgets.maxWithHeadroom(61234, 10));
    }

    @Test
    void malformedFileFailsWithParseError() {
        assertThrows(IllegalStateException.class, () -> PerfBudgets.parse("{not json"));
    }
}
