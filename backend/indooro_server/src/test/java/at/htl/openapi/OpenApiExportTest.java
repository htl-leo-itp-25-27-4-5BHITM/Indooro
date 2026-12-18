package at.htl.openapi;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.security.Authenticated;
import io.quarkus.test.junit.QuarkusTest;
import jakarta.annotation.security.DenyAll;
import jakarta.annotation.security.PermitAll;
import jakarta.annotation.security.RolesAllowed;
import jakarta.ws.rs.HttpMethod;
import org.junit.jupiter.api.Test;

import java.io.File;
import java.lang.reflect.AnnotatedElement;
import java.lang.reflect.Method;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.stream.Collectors;
import java.util.stream.Stream;

import static io.restassured.RestAssured.given;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Exports the test profile's OpenAPI document and the compiled resources' access classes.
 * Run by scripts/contract/export-generated.mjs for the contract parity checks.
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

    @Test
    void exportResourceAccessClasses() throws Exception {
        Path classes = Path.of("target", "classes");
        Map<String, String> access = new TreeMap<>();
        try (Stream<Path> files = Files.walk(classes.resolve("at/htl/resource"))) {
            for (Path file : files.filter(p -> p.toString().endsWith(".class")).toList()) {
                String name = className(classes, file);
                Class<?> type = Class.forName(name, false, Thread.currentThread().getContextClassLoader());
                var classPath = type.getAnnotation(jakarta.ws.rs.Path.class);
                if (classPath == null) continue;

                for (Method method : type.getDeclaredMethods()) {
                    if (method.isSynthetic()) continue;
                    var methodPath = method.getAnnotation(jakarta.ws.rs.Path.class);
                    for (var annotation : method.getAnnotations()) {
                        HttpMethod verb = annotation.annotationType().getAnnotation(HttpMethod.class);
                        if (verb == null) continue;

                        String path = Stream.of(classPath.value(), methodPath == null ? "" : methodPath.value())
                                .map(value -> value.replaceAll("^/+|/+$", ""))
                                .filter(value -> !value.isEmpty())
                                .collect(Collectors.joining("/", "/", ""));
                        String route = verb.value() + " " + path;
                        String value = accessClass(method);
                        if (value == null) value = accessClass(type);
                        assertTrue(value != null, () -> "Missing security annotation for " + route + " (" + method + ")");
                        assertTrue(access.putIfAbsent(route, value) == null, () -> "Duplicate resource route " + route);
                    }
                }
            }
        }
        assertTrue(!access.isEmpty(), "No resource access classes found");
        Path target = Path.of("target", "openapi", "resource-access.json");
        Files.createDirectories(target.getParent());
        new ObjectMapper().writerWithDefaultPrettyPrinter().writeValue(target.toFile(), access);
    }

    private static String accessClass(AnnotatedElement element) {
        if (element.isAnnotationPresent(DenyAll.class)) {
            throw new IllegalStateException("No OpenAPI access class for @DenyAll on " + element);
        }
        var roles = element.getAnnotation(RolesAllowed.class);
        if (roles != null) return "role:" + String.join("|", roles.value());
        if (element.isAnnotationPresent(Authenticated.class)) return "authenticated";
        if (element.isAnnotationPresent(PermitAll.class)) return "public";
        return null;
    }

    private static String className(Path root, Path file) {
        return root.relativize(file).toString().replaceFirst("\\.class$", "").replace(File.separatorChar, '.');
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
                String name = className(testClasses, file);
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
