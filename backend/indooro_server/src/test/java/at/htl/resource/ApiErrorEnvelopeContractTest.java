package at.htl.resource;

import at.htl.admin.service.ErrorLogService;
import at.htl.admin.service.UpsellSuggestionService;
import at.htl.resource.admin.ApiErrorCode;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import io.restassured.response.Response;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.TreeSet;
import java.util.regex.Pattern;

import static io.restassured.RestAssured.given;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Replays the golden error bodies of scripts/contract/fixtures/error-envelope against live mapper output:
 * same member names, same status, code, type and title; volatile members only by form. A member added to the
 * error record without a fixture and contract change fails the member-name comparison.
 */
@QuarkusTest
@TestProfile(ApiErrorEnvelopeContractTest.TightLimits.class)
class ApiErrorEnvelopeContractTest {

    private static final Pattern UUID_PATTERN =
            Pattern.compile("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}");
    private static final Pattern INSTANT_PATTERN = Pattern.compile("\\d{4}-\\d{2}-\\d{2}T.*");
    private static final ObjectMapper MAPPER = new ObjectMapper();

    @InjectMock
    ErrorLogService errorLogService;

    @InjectMock
    UpsellSuggestionService upsellSuggestionService;

    @Test
    void badRequest() throws IOException {
        compare("bad-request", given().get("/api/test-error-probe/status/400"));
    }

    @Test
    void notFound() throws IOException {
        compare("not-found", given().get("/api/test-error-probe/status/404"));
    }

    @Test
    void conflictDuplicate() throws IOException {
        compare("conflict-duplicate", given().get("/api/test-error-probe/duplicate"));
    }

    @Test
    void validationFailed() throws IOException {
        compare("validation-failed", given().contentType("application/json").body("{\"name\":\"a\",\"label\":\"b\",\"title\":\"\"}")
                .post("/api/test-error-probe/validate"));
    }

    @Test
    void rateLimited() throws IOException {
        String body = "{\"eventType\":\"dismissed\",\"checkedProductId\":1,\"suggestedProductId\":2}";
        Response last = null;
        for (int i = 0; i < 3; i++) {
            last = given().contentType("application/json").header("X-Forwarded-For", "198.51.100.77")
                    .body(body).post("/api/mobile/upsell/events");
        }
        assertTrue(Integer.parseInt(last.getHeader("Retry-After")) > 0, "Retry-After is a positive integer");
        compare("rate-limited", last);
    }

    @Test
    void serverError() throws IOException {
        compare("server-error", given().get("/api/test-error-probe/boom"));
    }

    @Test
    void catalogBulk() throws IOException {
        compare("catalog-bulk", given().get("/api/test-error-probe/catalog-bulk"));
    }

    @Test
    void catalogUnavailableUsesItsSpecificCode() {
        JsonNode body = parse(given().get("/api/test-error-probe/catalog-unavailable"));
        assertEquals("CATALOG_UNAVAILABLE", body.get("code").asText());
        assertEquals(503, body.get("status").asInt());
    }

    @Test
    void everyErrorCodeIsInTheContractEnumeration() throws IOException {
        Path openapi = Path.of("../../openspec/specs/shared-api/openapi.yaml").toAbsolutePath().normalize();
        String yaml = Files.readString(openapi);
        int start = yaml.indexOf("    ApiErrorResponse:");
        int codeAt = yaml.indexOf("        code:", start);
        int end = yaml.indexOf("        violations:", codeAt);
        TreeSet<String> documented = new TreeSet<>();
        java.util.regex.Matcher entry = Pattern.compile("^\\s+- ([A-Z_]+)$", Pattern.MULTILINE)
                .matcher(yaml.substring(codeAt, end));
        while (entry.find()) {
            documented.add(entry.group(1));
        }
        TreeSet<String> implemented = new TreeSet<>();
        Arrays.stream(ApiErrorCode.values()).forEach(c -> implemented.add(c.name()));
        assertEquals(implemented, documented);
    }

    private void compare(String name, Response live) throws IOException {
        JsonNode expected = MAPPER.readTree(Files.readString(fixtureDir().resolve(name + ".json")));
        JsonNode actual = parse(live);

        assertEquals(names(expected), names(actual), name + ": member names differ");
        for (String stable : List.of("status", "code", "type", "title")) {
            assertEquals(expected.get(stable), actual.get(stable), name + ": " + stable);
        }
        assertEquals(live.statusCode(), actual.get("status").asInt());
        assertEquals(actual.get("error"), actual.get("detail"));
        assertEquals(actual.get("path"), actual.get("instance"));
        assertTrue(INSTANT_PATTERN.matcher(actual.get("timestamp").asText()).matches(), "timestamp form");
        assertTrue(actual.get("path").asText().startsWith("/") || actual.get("path").asText().startsWith("api/"),
                "path form: " + actual.get("path"));
        if (actual.has("correlationId")) {
            assertTrue(UUID_PATTERN.matcher(actual.get("correlationId").asText()).matches(), "correlationId form");
        }
        if (actual.has("violations")) {
            assertEquals(expected.get("violations").size() > 0, actual.get("violations").size() > 0);
        }
    }

    private static JsonNode parse(Response response) {
        try {
            return MAPPER.readTree(response.asString());
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    private static List<String> names(JsonNode node) {
        List<String> names = new ArrayList<>();
        for (Iterator<String> it = node.fieldNames(); it.hasNext(); ) {
            names.add(it.next());
        }
        names.sort(String::compareTo);
        return names;
    }

    private static Path fixtureDir() {
        String override = System.getProperty("contract.fixtures.dir");
        return override != null
                ? Path.of(override)
                : Path.of("../../scripts/contract/fixtures/error-envelope").toAbsolutePath().normalize();
    }

    /** Two upsell events per client and window, so the third request is rate limited. */
    public static class TightLimits implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of("indooro.ratelimit.upsell-event.max-requests", "2");
        }
    }
}
