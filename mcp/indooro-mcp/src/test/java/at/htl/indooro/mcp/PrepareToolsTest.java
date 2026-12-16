package at.htl.indooro.mcp;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.time.Clock;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PrepareToolsTest {

    private final ObjectMapper mapper = new ObjectMapper();
    private FakeBackend fake;
    private PrepareTools tools;

    @BeforeEach
    void start() throws IOException {
        fake = new FakeBackend();
        fake.ok("/api/admin/products/9100012",
                "{\"id\":9100012,\"name\":\"Vollkornbrot\",\"price\":2.49,\"layoutCode\":\"540/9/9/9\"}");
        Settings settings = Settings.from(fake.environment());
        tools = new PrepareTools(new BackendClient(settings, new TokenProvider(settings, Clock.systemUTC())));
    }

    @AfterEach
    void stop() {
        fake.close();
    }

    @Test
    void gateIsOffByDefaultAndOnlyTheExactWordTurnsItOn() {
        Map<String, String> env = new HashMap<>(fake.environment());
        assertFalse(Settings.from(env).allowPrepare());
        for (String value : new String[] {"", "false", "1", "yes"}) {
            env.put("INDOORO_MCP_ALLOW_PREPARE", value);
            assertFalse(Settings.from(env).allowPrepare(), value);
        }
        env.put("INDOORO_MCP_ALLOW_PREPARE", "true");
        assertTrue(Settings.from(env).allowPrepare());
    }

    @Test
    void preparationStoresASessionAndChangesNoProduct() throws Exception {
        ToolResult result = tools.prepareProductImport("DEMO-MITTE", List.of(
                new PrepareTools.Correction(9100011, "540/1/1/1"),
                new PrepareTools.Correction(9100012, "999/1/1/1")));

        JsonNode data = result.data();
        assertEquals("5c0f3a9e-1b7d-4e55-9a41-2d6f8e3b7c10", data.path("sessionId").asText());
        assertFalse(data.path("applied").asBoolean());
        assertEquals("CHANGED", data.path("rows").get(0).path("action").asText());
        assertEquals("540/9/9/9", data.path("rows").get(0).path("before").asText());
        assertEquals("LAYOUT_CODE_UNKNOWN", data.path("rows").get(1).path("reasonCode").asText());
        assertTrue(result.summary().contains("Nothing was applied"));
        // Products that were not named are not listed as work; the backend keeps them (removeMissing is false).
        assertEquals(2, data.path("rows").size());
        assertTrue(data.has("untouchedProducts"));

        // Exactly one write, to the session endpoint; nothing that applies, rolls back or edits a product.
        List<String> writes = fake.requests.stream()
                .filter(r -> !r.startsWith("GET ") && !r.contains("openid-connect")).toList();
        assertEquals(1, writes.size(), writes.toString());
        assertTrue(writes.get(0).endsWith("/catalog/import-sessions"), writes.get(0));
        JsonNode sent = mapper.readTree(fake.postBodies.get(0));
        assertFalse(sent.path("options").path("removeMissing").asBoolean());
        assertEquals("Roggenbrot", sent.path("rows").get(0).path("name").asText());
        assertEquals("540/1/1/1", sent.path("rows").get(0).path("layoutCode").asText());
    }

    @Test
    void invalidCorrectionsNeverReachTheBackend() {
        for (List<PrepareTools.Correction> bad : List.of(
                List.<PrepareTools.Correction>of(),
                List.of(new PrepareTools.Correction(9100011, "")),
                List.of(new PrepareTools.Correction(9100011, "a b; drop")),
                List.of(new PrepareTools.Correction(9100011, "1/1"), new PrepareTools.Correction(9100011, "2/2")))) {
            assertThrows(BackendException.class, () -> tools.prepareProductImport("DEMO-MITTE", bad));
        }
        assertTrue(fake.postBodies.isEmpty());
    }
}
