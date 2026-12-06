package at.htl.openapi;

import io.quarkus.test.junit.QuarkusTest;
import org.junit.jupiter.api.Test;

import java.io.File;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.List;
import java.nio.file.Path;
import java.util.stream.Stream;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import static io.restassured.RestAssured.given;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Writes the generated OpenAPI document of the test profile to target/openapi/openapi.json.
 * Run by scripts/contract/export-generated.mjs; the contract parity check reads that file.
 */
@QuarkusTest
class OpenApiExportTest {

    @Test
    void exportGeneratedOpenApiDocument() throws Exception {
        String document = given()
                .accept("application/json")
                .when().get("/q/openapi?format=json")
                .then().statusCode(200)
                .extract().asString();

        Path target = Path.of("target", "openapi", "openapi.json");
        Files.createDirectories(target.getParent());
        Files.writeString(target, document);
    }

    /**
     * Guard: no class under src/test may contribute an operation to the generated document.
     * Test probe resources must be listed in mp.openapi.scan.exclude.classes (application.properties).
     */
    @Test
    void testClassesDoNotContributeOperations() throws Exception {
        String document = given()
                .accept("application/json")
                .when().get("/q/openapi?format=json")
                .then().statusCode(200)
                .extract().asString();
        JsonNode paths = new ObjectMapper().readTree(document).path("paths");

        Path testClasses = Path.of("target", "test-classes");
        List<String> leaked = new ArrayList<>();
        try (Stream<Path> files = Files.walk(testClasses)) {
            for (Path file : (Iterable<Path>) files.filter(f -> f.toString().endsWith(".class"))::iterator) {
                String name = testClasses.relativize(file).toString()
                        .replaceAll("\\.class$", "").replace(File.separatorChar, '.');
                Class<?> type;
                try {
                    type = Class.forName(name, false, Thread.currentThread().getContextClassLoader());
                } catch (Throwable e) {
                    continue;
                }
                jakarta.ws.rs.Path classPath = type.getAnnotation(jakarta.ws.rs.Path.class);
                if (classPath == null) continue;
                String prefix = "/" + classPath.value().replaceAll("^/+", "").replaceAll("/+$", "");
                paths.fieldNames().forEachRemaining(p -> {
                    if (p.equals(prefix) || p.startsWith(prefix + "/")) leaked.add(type.getName() + " -> " + p);
                });
            }
        }
        assertTrue(leaked.isEmpty(), "Test resources leak into the OpenAPI document: " + leaked);
    }
}
