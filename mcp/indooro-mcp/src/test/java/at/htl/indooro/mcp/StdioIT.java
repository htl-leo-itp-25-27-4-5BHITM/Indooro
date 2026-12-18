package at.htl.indooro.mcp;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.Timeout;

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.io.Writer;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.TimeUnit;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Starts the packaged adapter and speaks MCP over stdio. Every stdout line must be a protocol message. */
@Timeout(value = 90, unit = TimeUnit.SECONDS)
class StdioIT {

    private final ObjectMapper mapper = new ObjectMapper();

    private static ProcessBuilder adapter(Map<String, String> environment) {
        String java = Path.of(System.getProperty("java.home"), "bin", "java").toString();
        ProcessBuilder builder = new ProcessBuilder(java, "-jar", "target/indooro-mcp-0.1.0-SNAPSHOT-runner.jar");
        builder.environment().keySet().removeIf(name -> name.startsWith("INDOORO_MCP_"));
        builder.environment().putAll(environment);
        return builder;
    }

    private JsonNode call(Writer out, BufferedReader in, int id, String method, String params) throws IOException {
        out.write("{\"jsonrpc\":\"2.0\",\"id\":" + id + ",\"method\":\"" + method + "\",\"params\":" + params + "}\n");
        out.flush();
        while (true) {
            JsonNode message = mapper.readTree(in.readLine());
            assertEquals("2.0", message.path("jsonrpc").asText());
            if (message.path("id").asInt(-1) == id) {
                return message;
            }
        }
    }

    @Test
    void servesTheReadToolsOverStdio() throws Exception {
        try (FakeBackend fake = new FakeBackend()) {
            Process process = adapter(fake.environment()).redirectError(ProcessBuilder.Redirect.DISCARD).start();
            try (Writer out = new OutputStreamWriter(process.getOutputStream(), StandardCharsets.UTF_8);
                 BufferedReader in = new BufferedReader(
                         new InputStreamReader(process.getInputStream(), StandardCharsets.UTF_8))) {
                call(out, in, 1, "initialize", "{\"protocolVersion\":\"2025-03-26\",\"capabilities\":{},"
                        + "\"clientInfo\":{\"name\":\"it\",\"version\":\"1\"}}");
                out.write("{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}\n");

                List<String> names = new ArrayList<>();
                call(out, in, 2, "tools/list", "{}").path("result").path("tools")
                        .forEach(tool -> names.add(tool.path("name").asText()));
                assertEquals(List.of("analyze_store_layout", "check_beacon_configuration", "check_store_readiness",
                        "find_unroutable_products", "list_stores", "search_store_products"),
                        names.stream().sorted().toList());

                JsonNode hidden = call(out, in, 5, "tools/call", "{\"name\":\"prepare_product_import\","
                        + "\"arguments\":{\"store\":\"DEMO-MITTE\",\"corrections\":"
                        + "[{\"productId\":9100011,\"layoutCode\":\"540/1/1/1\"}]}}");
                assertTrue(hidden.has("error") || hidden.path("result").path("isError").asBoolean(),
                        hidden.toString());
                assertTrue(fake.postBodies.isEmpty());

                JsonNode ok = call(out, in, 3, "tools/call",
                        "{\"name\":\"check_store_readiness\",\"arguments\":{\"store\":\"DEMO-MITTE\"}}");
                assertFalse(ok.path("result").path("isError").asBoolean(), ok.toString());
                assertTrue(ok.toString().contains("PRODUCT_NO_SHELF"));

                fake.answers.put("/api/stores/" + FakeBackend.LEER + "/readiness",
                        new FakeBackend.Answer(403, "{}"));
                JsonNode denied = call(out, in, 4, "tools/call", "{\"name\":\"check_store_readiness\","
                        + "\"arguments\":{\"store\":\"" + FakeBackend.LEER + "\"}}");
                assertTrue(denied.path("result").path("isError").asBoolean(), denied.toString());
                assertTrue(denied.toString().contains("Access denied"));
            } finally {
                process.destroy();
            }
        }
    }

    @Test
    void preparationToolAppearsOnlyWithTheGateAndNeverApplies() throws Exception {
        try (FakeBackend fake = new FakeBackend()) {
            Map<String, String> env = new java.util.HashMap<>(fake.environment());
            env.put("INDOORO_MCP_ALLOW_PREPARE", "true");
            Process process = adapter(env).redirectError(ProcessBuilder.Redirect.DISCARD).start();
            try (Writer out = new OutputStreamWriter(process.getOutputStream(), StandardCharsets.UTF_8);
                 BufferedReader in = new BufferedReader(
                         new InputStreamReader(process.getInputStream(), StandardCharsets.UTF_8))) {
                call(out, in, 1, "initialize", "{\"protocolVersion\":\"2025-03-26\",\"capabilities\":{},"
                        + "\"clientInfo\":{\"name\":\"it\",\"version\":\"1\"}}");
                out.write("{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}\n");
                List<String> names = new ArrayList<>();
                call(out, in, 2, "tools/list", "{}").path("result").path("tools")
                        .forEach(tool -> names.add(tool.path("name").asText()));
                assertTrue(names.contains("prepare_product_import"), names.toString());
                assertEquals(7, names.size());

                JsonNode prepared = call(out, in, 3, "tools/call", "{\"name\":\"prepare_product_import\","
                        + "\"arguments\":{\"store\":\"DEMO-MITTE\",\"corrections\":"
                        + "[{\"productId\":9100011,\"layoutCode\":\"540/1/1/1\"}]}}");
                assertFalse(prepared.path("result").path("isError").asBoolean(), prepared.toString());
                assertTrue(prepared.toString().contains("5c0f3a9e-1b7d-4e55-9a41-2d6f8e3b7c10"));
                assertEquals(1, fake.postBodies.size());
            } finally {
                process.destroy();
            }
        }
    }


    private static final List<String> READ = List.of("analyze_store_layout", "check_beacon_configuration",
            "check_store_readiness", "find_unroutable_products", "list_stores", "search_store_products");

    private List<String> listedTools(Map<String, String> extra, JsonNode[] schemas) throws Exception {
        try (FakeBackend fake = new FakeBackend()) {
            Map<String, String> env = new java.util.HashMap<>(fake.environment());
            env.putAll(extra);
            Process process = adapter(env).redirectError(ProcessBuilder.Redirect.DISCARD).start();
            try (Writer out = new OutputStreamWriter(process.getOutputStream(), StandardCharsets.UTF_8);
                 BufferedReader in = new BufferedReader(
                         new InputStreamReader(process.getInputStream(), StandardCharsets.UTF_8))) {
                call(out, in, 1, "initialize", "{\"protocolVersion\":\"2025-03-26\",\"capabilities\":{},"
                        + "\"clientInfo\":{\"name\":\"it\",\"version\":\"1\"}}");
                out.write("{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}\n");
                List<String> names = new ArrayList<>();
                call(out, in, 2, "tools/list", "{}").path("result").path("tools").forEach(tool -> {
                    names.add(tool.path("name").asText());
                    if ("save_layout_version".equals(tool.path("name").asText()) && schemas != null) {
                        schemas[0] = tool.path("inputSchema");
                    }
                });
                return names.stream().sorted().toList();
            } finally {
                process.destroy();
            }
        }
    }

    @Test
    void toolListFollowsTheWriteLevel() throws Exception {
        assertEquals(READ, listedTools(Map.of(), null));
        assertEquals(READ, listedTools(Map.of("INDOORO_MCP_WRITE_LEVEL", "off"), null));
        assertEquals(java.util.stream.Stream.concat(READ.stream(), java.util.stream.Stream.of("prepare_product_import"))
                .sorted().toList(), listedTools(Map.of("INDOORO_MCP_ALLOW_PREPARE", "true"), null));

        List<String> edit = listedTools(Map.of("INDOORO_MCP_WRITE_LEVEL", "edit"), null);
        assertEquals(java.util.stream.Stream.concat(READ.stream(), WriteLevelTest.EDIT.stream()).sorted().toList(), edit);

        JsonNode[] schema = new JsonNode[1];
        List<String> full = listedTools(Map.of("INDOORO_MCP_WRITE_LEVEL", "full"), schema);
        assertEquals(31, full.size());
        assertTrue(full.containsAll(WriteLevelTest.FULL_ONLY), full.toString());
        assertEquals("object", schema[0].path("properties").path("layout").path("type").asText(), schema[0].toString());
    }

    @Test
    void aFullToolIsTwoStepOverStdioAndAboveTheLevelItDoesNotExist() throws Exception {
        String store = FakeBackend.MITTE;
        String detail = "{\"id\":\"" + store + "\",\"storeCode\":\"DEMO-MITTE\",\"name\":\"Markt\","
                + "\"status\":\"ACTIVE\",\"released\":false,\"activeLayout\":null}";
        try (FakeBackend fake = new FakeBackend()) {
            fake.ok("/api/stores/" + store, detail);
            fake.answer("PATCH", "/api/stores/" + store + "/archive", 200, detail, null);
            Map<String, String> env = new java.util.HashMap<>(fake.environment());
            env.put("INDOORO_MCP_WRITE_LEVEL", "full");
            Process process = adapter(env).redirectError(ProcessBuilder.Redirect.DISCARD).start();
            try (Writer out = new OutputStreamWriter(process.getOutputStream(), StandardCharsets.UTF_8);
                 BufferedReader in = new BufferedReader(
                         new InputStreamReader(process.getInputStream(), StandardCharsets.UTF_8))) {
                call(out, in, 1, "initialize", "{\"protocolVersion\":\"2025-03-26\",\"capabilities\":{},"
                        + "\"clientInfo\":{\"name\":\"it\",\"version\":\"1\"}}");
                out.write("{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}\n");

                String arguments = "\"arguments\":{\"store\":\"" + store + "\"";
                JsonNode preview = call(out, in, 2, "tools/call",
                        "{\"name\":\"archive_store\"," + arguments + "}}");
                assertFalse(preview.path("result").path("isError").asBoolean(), preview.toString());
                assertTrue(fake.writes.isEmpty(), fake.writes.toString());
                String text = preview.path("result").path("content").get(1).path("text").asText();
                String token = mapper.readTree(text).path("confirm_token").asText();
                assertFalse(token.isEmpty(), text);

                JsonNode wrong = call(out, in, 3, "tools/call", "{\"name\":\"archive_store\",\"arguments\":"
                        + "{\"store\":\"" + FakeBackend.LEER + "\",\"confirm_token\":\"" + token + "\"}}");
                assertTrue(wrong.path("result").path("isError").asBoolean(), wrong.toString());
                assertTrue(wrong.toString().contains("CONFIRM_TOKEN_MISMATCH"), wrong.toString());
                assertTrue(fake.writes.isEmpty(), fake.writes.toString());

                String second = mapper.readTree(call(out, in, 4, "tools/call",
                        "{\"name\":\"archive_store\"," + arguments + "}}").path("result").path("content").get(1)
                        .path("text").asText()).path("confirm_token").asText();
                JsonNode done = call(out, in, 5, "tools/call", "{\"name\":\"archive_store\"," + arguments
                        + ",\"confirm_token\":\"" + second + "\"}}");
                assertFalse(done.path("result").path("isError").asBoolean(), done.toString());
                assertEquals(1, fake.writes.size(), fake.writes.toString());
            } finally {
                process.destroy();
            }
        }

        try (FakeBackend fake = new FakeBackend()) {
            Map<String, String> env = new java.util.HashMap<>(fake.environment());
            env.put("INDOORO_MCP_WRITE_LEVEL", "edit");
            Process process = adapter(env).redirectError(ProcessBuilder.Redirect.DISCARD).start();
            try (Writer out = new OutputStreamWriter(process.getOutputStream(), StandardCharsets.UTF_8);
                 BufferedReader in = new BufferedReader(
                         new InputStreamReader(process.getInputStream(), StandardCharsets.UTF_8))) {
                call(out, in, 1, "initialize", "{\"protocolVersion\":\"2025-03-26\",\"capabilities\":{},"
                        + "\"clientInfo\":{\"name\":\"it\",\"version\":\"1\"}}");
                out.write("{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}\n");
                JsonNode unknown = call(out, in, 2, "tools/call", "{\"name\":\"archive_store\","
                        + "\"arguments\":{\"store\":\"" + store + "\"}}");
                assertTrue(unknown.has("error") || unknown.path("result").path("isError").asBoolean(),
                        unknown.toString());
                assertTrue(fake.writes.isEmpty());
            } finally {
                process.destroy();
            }
        }
    }

    @Test
    void refusesAnUnknownWriteLevelAndNamesTheVariable() throws Exception {
        Process process = adapter(Map.of("INDOORO_MCP_WRITE_LEVEL", "everything",
                "INDOORO_MCP_CLIENT_SECRET", "s3cret-client", "INDOORO_MCP_USERNAME", "u",
                "INDOORO_MCP_PASSWORD", "s3cret-password")).redirectErrorStream(true).start();
        String output = new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
        assertNotEquals(0, process.waitFor());
        assertTrue(output.contains("INDOORO_MCP_WRITE_LEVEL"), output);
        assertFalse(output.contains("s3cret"), output);
    }

    @Test
    void refusesARemoteBackendWithoutPrintingSecrets() throws Exception {
        Process process = adapter(Map.of("INDOORO_MCP_BACKEND_URL", "https://indooro.example.com",
                "INDOORO_MCP_CLIENT_SECRET", "s3cret-client", "INDOORO_MCP_USERNAME", "u",
                "INDOORO_MCP_PASSWORD", "s3cret-password")).redirectErrorStream(true).start();
        String output = new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
        assertNotEquals(0, process.waitFor());
        assertTrue(output.contains("INDOORO_MCP_BACKEND_URL"), output);
        assertFalse(output.contains("s3cret"), output);
    }
}
