package at.htl.config;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import org.junit.jupiter.api.Test;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;

import static io.restassured.RestAssured.given;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** JSON logging (a run-time switch in Quarkus 3.6) to a file handler: the access line carries mdc.requestId. */
@QuarkusTest
@TestProfile(RequestContextJsonLogTest.JsonProfile.class)
class RequestContextJsonLogTest {

    static final Path LOG = Path.of("target/observability-json.log");

    public static class JsonProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "quarkus.flyway.migrate-at-start", "false",
                    "quarkus.log.file.enable", "true",
                    "quarkus.log.file.path", LOG.toString(),
                    "quarkus.log.file.json", "true",
                    "quarkus.log.console.json", "true");
        }
    }

    @Test
    void accessLineIsJsonWithRequestId() throws Exception {
        given().header("X-Request-Id", "demo-12345678").get("/api/test-error-probe/status/404").then().statusCode(404);
        ObjectMapper mapper = new ObjectMapper();
        long deadline = System.currentTimeMillis() + 5000;
        JsonNode found = null;
        while (found == null && System.currentTimeMillis() < deadline) {
            if (Files.exists(LOG)) {
                for (String line : Files.readAllLines(LOG)) {
                    if (!line.startsWith("{")) {
                        continue;
                    }
                    JsonNode node = mapper.readTree(line);
                    if ("indooro.access".equals(node.path("loggerName").asText())
                            && "demo-12345678".equals(node.path("mdc").path("requestId").asText())) {
                        found = node;
                    }
                }
            }
            if (found == null) {
                Thread.sleep(100);
            }
        }
        assertTrue(found != null, "no JSON access line with mdc.requestId found");
        assertEquals("indooro.access", found.get("loggerName").asText());
    }
}
