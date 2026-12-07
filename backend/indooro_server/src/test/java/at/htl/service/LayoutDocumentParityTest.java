package at.htl.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import jakarta.ws.rs.WebApplicationException;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DynamicTest;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestFactory;
import org.opentest4j.AssertionFailedError;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import java.util.stream.Stream;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Runs the shared cases of tools/sim-lab/storegen/parity/layout-document-parity.json (EP-94) through the publish
 * sequence of {@link LayoutDocumentValidator}. The Python copy (validate_backend_rules) runs the same file in
 * tools/sim-lab/tests/storegen/test_layout_parity.py. Plain JUnit, no Quarkus, no skip mechanism.
 */
class LayoutDocumentParityTest {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final Pattern ID = Pattern.compile("^[a-z0-9-]+$");
    private static final String FIX = "Fix LayoutDocumentValidator or edit expect.java of the case in layout-document-parity.json "
            + "(and then the Python copy in tools/sim-lab/indooro_sim/storegen/validate.py), or register a divergence.";
    private static final LayoutDocumentValidator VALIDATOR = new LayoutDocumentValidator();

    private static Path parityDir() {
        return Path.of(System.getProperty("layout.parity.dir", "../../tools/sim-lab/storegen/parity"));
    }

    private static JsonNode file;
    private static final Map<String, JsonNode> MESSAGES = new HashMap<>();
    private static final Map<String, JsonNode> DIVERGENCES = new HashMap<>();

    @BeforeAll
    static void load() throws IOException {
        file = JSON.readTree(Files.readString(parityDir().resolve("layout-document-parity.json")));
        assertEquals("indooro-layout-parity/1", file.get("schema").asText());
        for (JsonNode m : file.get("javaMessages")) {
            assertTrue(MESSAGES.put(m.get("id").asText(), m) == null, "duplicate message id " + m.get("id"));
        }
        for (JsonNode d : file.get("divergences")) {
            assertTrue(DIVERGENCES.put(d.get("id").asText(), d) == null, "duplicate divergence id " + d.get("id"));
        }
    }

    /** Result of the publish sequence: null message means accepted. */
    record Verdict(boolean accepted, String step, String message) {
        String word() {
            return accepted ? "accept" : "reject";
        }
    }

    static Verdict publish(JsonNode layout) {
        String step = "validate";
        try {
            VALIDATOR.validate(layout);
            step = "validateMobileElementIds";
            VALIDATOR.validateMobileElementIds(layout);
            step = "validatePublishedShelfRouting";
            VALIDATOR.validatePublishedShelfRouting(layout);
            step = "validateAnchors";
            VALIDATOR.validateAnchors(layout);
            return new Verdict(true, "-", null);
        } catch (WebApplicationException exception) {
            assertEquals(400, exception.getResponse().getStatus(), "case rejected with a status other than 400");
            return new Verdict(false, step, exception.getMessage());
        }
    }

    /** Same 12-line expansion as the Python runner: base plus count copies of the template with consecutive ids. */
    static JsonNode layoutOf(JsonNode testCase) {
        if (!testCase.has("expand")) {
            return testCase.get("layout");
        }
        JsonNode spec = testCase.get("expand");
        ObjectNode base = (ObjectNode) spec.get("base").deepCopy();
        ArrayNode elements = (ArrayNode) base.get("elements");
        int idFrom = spec.get("idFrom").asInt();
        for (int i = 0; i < spec.get("count").asInt(); i++) {
            ObjectNode element = (ObjectNode) spec.get("elementTemplate").deepCopy();
            element.put("id", idFrom + i);
            elements.add(element);
        }
        return base;
    }

    private static AssertionFailedError mismatch(String id, String rule, String expected, Verdict actual) {
        return new AssertionFailedError("parity mismatch: case " + id + " (rule " + rule + "): fixture expects java=" + expected
                + ", validator gave " + actual.word() + " [step " + actual.step() + ", message " + actual.message() + "]. " + FIX);
    }

    @Test
    void fileIsStructurallySound() {
        Set<String> cited = new HashSet<>();
        Set<String> ids = new HashSet<>();
        Set<String> citedMessages = new HashSet<>();
        for (JsonNode c : file.get("cases")) {
            String id = c.get("id").asText();
            assertTrue(ID.matcher(id).matches(), "case id pattern: " + id);
            assertTrue(ids.add(id), "duplicate case id " + id);
            assertTrue(c.has("layout") != c.has("expand"), "case " + id + " needs exactly one of layout and expand");
            String java = c.get("expect").get("java").asText();
            String python = c.get("expect").get("python").asText();
            assertTrue(Set.of("accept", "reject").containsAll(Set.of(java)) && Set.of("accept", "reject").contains(python), "case " + id + ": verdict words");
            assertEquals("reject".equals(java), c.has("message"), "case " + id + ": message is required exactly when java rejects");
            if (c.has("message")) {
                assertTrue(MESSAGES.containsKey(c.get("message").asText()), "case " + id + ": unknown message " + c.get("message"));
                citedMessages.add(c.get("message").asText());
            }
            assertEquals(!java.equals(python), c.has("divergence"),
                    "case " + id + ": a divergence is required exactly when expect.java != expect.python"
                            + (c.has("divergence") ? " (stale divergence " + c.get("divergence").asText() + ": the copy now agrees; remove it)" : ""));
            if (c.has("divergence")) {
                assertTrue(DIVERGENCES.containsKey(c.get("divergence").asText()), "case " + id + ": unknown divergence");
                cited.add(c.get("divergence").asText());
            }
        }
        assertEquals(new TreeSet<>(DIVERGENCES.keySet()), new TreeSet<>(cited), "every divergence must be cited by a case");
        for (JsonNode m : file.get("javaMessages")) {
            if (!"constant".equals(m.get("mirror").asText())) {
                assertTrue(citedMessages.contains(m.get("id").asText()), "message " + m.get("id") + " has no case");
            }
        }
    }

    @TestFactory
    Stream<DynamicTest> everyCaseMatchesTheFile() {
        List<DynamicTest> tests = new ArrayList<>();
        int divergent = 0;
        Set<String> divergenceIds = new TreeSet<>();
        for (JsonNode c : file.get("cases")) {
            String id = c.get("id").asText();
            if (c.has("divergence")) {
                divergent++;
                divergenceIds.add(c.get("divergence").asText());
            }
            tests.add(DynamicTest.dynamicTest(id, () -> checkCase(c)));
        }
        int total = file.get("cases").size();
        int min = file.get("minCases").asInt();
        final int divergentCount = divergent;
        tests.add(DynamicTest.dynamicTest("case count and summary", () -> {
            checkCaseCount(total, min);
            System.out.println("layout parity: " + total + " cases, " + divergentCount + " divergent (" + String.join(", ", divergenceIds) + ")");
        }));
        return tests.stream();
    }

    static void checkCaseCount(int total, int min) {
        assertTrue(total >= min, "layout parity: " + total + " cases, minCases is " + min
                + "; deleting cases needs a visible change of minCases in the same file");
    }

    private void checkCase(JsonNode c) {
        checkCase(c, MESSAGES);
    }

    private void checkCase(JsonNode c, Map<String, JsonNode> messages) {
        String id = c.get("id").asText();
        String expected = c.get("expect").get("java").asText();
        Verdict actual = publish(layoutOf(c));
        String rule = c.has("message") ? c.get("message").asText() : "-";
        if (!expected.equals(actual.word())) {
            throw mismatch(id, rule, expected, actual);
        }
        if (!actual.accepted()) {
            String text = messages.get(c.get("message").asText()).get("text").asText();
            if (!actual.message().endsWith(text)) {
                throw new AssertionFailedError("parity mismatch: case " + id + " (rule " + rule + "): the message must end with '" + text
                        + "' but is '" + actual.message() + "' [step " + actual.step() + "]. " + FIX);
            }
        }
    }

    // ---- negative controls (EP-140): one deliberate drift per test, the guard must fail with a useful message

    private static ObjectNode caseCopy(String id) {
        for (JsonNode c : file.get("cases")) {
            if (c.get("id").asText().equals(id)) {
                return (ObjectNode) c.deepCopy();
            }
        }
        throw new IllegalStateException("no case " + id);
    }

    @Test
    void unmutatedControlCasesPass() {
        checkCase(caseCopy("id-duplicate"));
        checkCase(caseCopy("elements-5000"));
    }

    /** Mutation: the listed literal of message id-duplicate is reworded; the real validator message no longer ends with it. */
    @Test
    void rewordedMessageLiteralFailsNamingTheCase() {
        Map<String, JsonNode> reworded = new HashMap<>(MESSAGES);
        ObjectNode message = (ObjectNode) MESSAGES.get("id-duplicate").deepCopy();
        message.put("text", ".id ist mehrfach vorhanden.");
        reworded.put("id-duplicate", message);
        AssertionFailedError error = assertThrows(AssertionFailedError.class, () -> checkCase(caseCopy("id-duplicate"), reworded));
        assertTrue(error.getMessage().contains("parity mismatch: case id-duplicate"), error.getMessage());
        assertTrue(error.getMessage().contains("the message must end with '.id ist mehrfach vorhanden.'"), error.getMessage());
        assertTrue(error.getMessage().contains("(rule id-duplicate)"), error.getMessage());
    }

    /** Mutation: expect.java of a rejected case says accept (as if the rule had been loosened or the fixture is wrong). */
    @Test
    void wrongExpectJavaAcceptFailsNamingTheCase() {
        ObjectNode drifted = caseCopy("id-duplicate");
        ((ObjectNode) drifted.get("expect")).put("java", "accept");
        AssertionFailedError error = assertThrows(AssertionFailedError.class, () -> checkCase(drifted));
        assertTrue(error.getMessage().contains("parity mismatch: case id-duplicate"), error.getMessage());
        assertTrue(error.getMessage().contains("fixture expects java=accept, validator gave reject"), error.getMessage());
        assertTrue(error.getMessage().contains("step validate"), error.getMessage());
        assertTrue(error.getMessage().contains("LayoutDocumentValidator"), error.getMessage());
    }

    /** Mutation: expect.java of an accepted case says reject (as if the backend rule had been tightened). */
    @Test
    void wrongExpectJavaRejectFailsNamingTheCase() {
        ObjectNode drifted = caseCopy("elements-5000");
        ((ObjectNode) drifted.get("expect")).put("java", "reject");
        AssertionFailedError error = assertThrows(AssertionFailedError.class, () -> checkCase(drifted));
        assertTrue(error.getMessage().contains("parity mismatch: case elements-5000"), error.getMessage());
        assertTrue(error.getMessage().contains("fixture expects java=reject, validator gave accept"), error.getMessage());
    }

    /** Mutation: minCases one above the number of cases (a case was deleted without lowering minCases visibly). */
    @Test
    void fewerCasesThanMinCasesFails() {
        int total = file.get("cases").size();
        AssertionError error = assertThrows(AssertionError.class, () -> checkCaseCount(total, total + 1));
        assertTrue(error.getMessage().contains("layout parity: " + total + " cases, minCases is " + (total + 1)), error.getMessage());
        assertTrue(error.getMessage().contains("deleting cases needs a visible change of minCases"), error.getMessage());
        checkCaseCount(total, total);
    }

    @TestFactory
    Stream<DynamicTest> committedGeneratorLayoutsArePublishable() throws IOException {
        Path dir = parityDir().resolve("../fixtures");
        List<Path> files;
        try (Stream<Path> listing = Files.list(dir)) {
            files = listing.filter(p -> p.getFileName().toString().endsWith(".layout.json")).sorted().collect(Collectors.toList());
        }
        assertEquals(5, files.size(), "expected the 5 committed generator layouts in " + dir);
        return files.stream().map(p -> DynamicTest.dynamicTest(p.getFileName().toString(), () -> {
            Verdict verdict = publish(JSON.readTree(Files.readString(p)));
            if (!verdict.accepted()) {
                throw new AssertionFailedError("generator layout " + p.getFileName() + " is rejected by the publish sequence at step "
                        + verdict.step() + ": " + verdict.message());
            }
        }));
    }
}
