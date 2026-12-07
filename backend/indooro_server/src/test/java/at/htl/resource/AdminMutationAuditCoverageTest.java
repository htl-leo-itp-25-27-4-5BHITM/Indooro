package at.htl.resource;

import jakarta.ws.rs.DELETE;
import jakarta.ws.rs.PATCH;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.PUT;
import org.junit.jupiter.api.Test;

import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.StringReader;
import java.lang.annotation.Annotation;
import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Properties;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.stream.Stream;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Every JAX-RS mutation method (POST, PUT, PATCH, DELETE) of the admin resources and of the resources directly in
 * {@code at.htl.resource} must be listed in {@code audit-coverage.properties}: {@code Class#method=ENTITY_TYPE} or
 * {@code Class#method=EXEMPT: reason}. The list proves that the author decided about auditing; the behaviour of each
 * writer is covered by its own test. The anonymous mobile package is not scanned.
 */
class AdminMutationAuditCoverageTest {

    private static final Path CLASS_ROOT = Path.of("target", "classes");
    private static final List<Class<? extends Annotation>> MUTATIONS = List.of(
            POST.class, PUT.class, PATCH.class, DELETE.class);

    @Test
    void everyMutationMethodIsListedAndEveryEntryExists() throws IOException {
        Map<String, String> entries = loadEntries("/audit-coverage.properties");
        TreeSet<String> found = scan();
        assertTrue(found.size() > 10, "Zu wenige Mutationsmethoden gefunden, Scan ist wirkungslos: " + found);

        Verdict verdict = check(found, entries);
        assertTrue(verdict.unlisted().isEmpty(), "Mutationsmethoden ohne Eintrag in audit-coverage.properties: " + verdict.unlisted());
        assertTrue(verdict.stale().isEmpty(), "Eintraege ohne Methode (veraltet): " + verdict.stale());
        assertTrue(verdict.withoutReason().isEmpty(), "EXEMPT ohne Begruendung: " + verdict.withoutReason());
        assertTrue(verdict.blank().isEmpty(), "Eintraege ohne Entitaetstyp: " + verdict.blank());
    }

    @Test
    void checkerFlagsMissingStaleAndUnexplainedEntries() {
        TreeSet<String> methods = new TreeSet<>(List.of("A#one", "A#two", "B#three", "B#four"));
        Map<String, String> entries = new TreeMap<>(Map.of(
                "A#one", "STORE",
                "A#two", "EXEMPT:",
                "B#three", "EXEMPT: converts a document",
                "B#gone", "STORE",
                "B#four", " "));

        Verdict verdict = check(methods, entries);

        assertEquals(List.of(), verdict.unlisted());
        assertEquals(List.of("B#gone"), verdict.stale());
        assertEquals(List.of("A#two"), verdict.withoutReason());
        assertEquals(List.of("B#four"), verdict.blank());

        entries.remove("B#four");
        assertEquals(List.of("B#four"), check(methods, entries).unlisted());
    }

    record Verdict(List<String> unlisted, List<String> stale, List<String> withoutReason, List<String> blank) {
    }

    static Verdict check(TreeSet<String> methods, Map<String, String> entries) {
        List<String> unlisted = new ArrayList<>();
        List<String> stale = new ArrayList<>();
        List<String> withoutReason = new ArrayList<>();
        List<String> blank = new ArrayList<>();
        for (String method : methods) {
            if (!entries.containsKey(method)) {
                unlisted.add(method);
            }
        }
        for (Map.Entry<String, String> entry : entries.entrySet()) {
            if (!methods.contains(entry.getKey())) {
                stale.add(entry.getKey());
                continue;
            }
            String value = entry.getValue().trim();
            if (value.isEmpty()) {
                blank.add(entry.getKey());
            } else if (value.startsWith("EXEMPT") && value.substring("EXEMPT".length()).replaceFirst("^:", "").trim().isEmpty()) {
                withoutReason.add(entry.getKey());
            }
        }
        return new Verdict(unlisted, stale, withoutReason, blank);
    }

    private static Map<String, String> loadEntries(String resource) throws IOException {
        try (InputStream in = AdminMutationAuditCoverageTest.class.getResourceAsStream(resource)) {
            assertNotNull(in, "Ressource fehlt: " + resource);
            Properties properties = new Properties();
            properties.load(new StringReader(new String(in.readAllBytes(), StandardCharsets.UTF_8)));
            Map<String, String> map = new TreeMap<>();
            properties.forEach((key, value) -> map.put(key.toString(), value.toString()));
            return map;
        }
    }

    private static TreeSet<String> scan() throws IOException {
        TreeSet<String> found = new TreeSet<>();
        Path root = CLASS_ROOT.resolve("at/htl/resource");
        assertTrue(Files.isDirectory(root), "Kompilierte Klassen fehlen: " + root.toAbsolutePath());
        List<Path> classFiles;
        try (Stream<Path> files = Files.walk(root)) {
            classFiles = files.filter(p -> p.toString().endsWith(".class")).sorted().toList();
        }
        for (Path classFile : classFiles) {
            String relative = CLASS_ROOT.relativize(classFile).toString().replace(File.separatorChar, '/');
            if (relative.startsWith("at/htl/resource/mobile/")) {
                continue;
            }
            Class<?> type = load(relative);
            if (!type.isAnnotationPresent(jakarta.ws.rs.Path.class)) {
                continue;
            }
            for (Method method : type.getDeclaredMethods()) {
                if (!method.isSynthetic() && MUTATIONS.stream().anyMatch(method::isAnnotationPresent)) {
                    found.add(type.getSimpleName() + "#" + method.getName());
                }
            }
        }
        return found;
    }

    private static Class<?> load(String relativeClassFile) {
        String className = relativeClassFile.substring(0, relativeClassFile.length() - ".class".length()).replace('/', '.');
        try {
            return Class.forName(className, false, AdminMutationAuditCoverageTest.class.getClassLoader());
        } catch (ClassNotFoundException | LinkageError e) {
            throw new IllegalStateException("Klasse konnte nicht geladen werden: " + className, e);
        }
    }
}
