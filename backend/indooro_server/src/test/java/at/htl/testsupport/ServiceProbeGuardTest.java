package at.htl.testsupport;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Keeps the socket probe of the test tree in {@link ServiceProbe}: no other test file may open a
 * {@code Socket} or declare its own {@code isReachable}. Pure scanner over (path, text) pairs plus one
 * test over the real tree. Does not catch HTTP based probes (documented in the change design).
 */
class ServiceProbeGuardTest {

    private static final String OWNER = "at/htl/testsupport/ServiceProbe.java";
    private static final String SELF = "at/htl/testsupport/ServiceProbeGuardTest.java";
    /** path -> reason. Adding an entry needs a reason a reviewer accepts. */
    private static final Map<String, String> ALLOWED = Map.of(
            "at/htl/fullrun/StoreOnboardingFullRunIT.java",
            "probe-or-fail of the manual full run, not an availability rule");

    private static final Pattern SOCKET = Pattern.compile("new\\s+(java\\.net\\.)?Socket\\s*\\(");
    private static final Pattern DECLARATION = Pattern.compile("\\bboolean\\s+isReachable\\s*\\(");

    static List<String> violations(Map<String, String> sources) {
        List<String> found = new ArrayList<>();
        for (Map.Entry<String, String> source : sources.entrySet()) {
            String path = source.getKey();
            if (path.equals(OWNER) || path.equals(SELF) || ALLOWED.containsKey(path)) {
                continue;
            }
            String code = strip(source.getValue());
            report(found, path, code, SOCKET, "opens a Socket; use ServiceProbe.isReachable or OpenSearchAvailability.probe");
            report(found, path, code, DECLARATION, "declares isReachable; use ServiceProbe");
        }
        return found;
    }

    private static void report(List<String> found, String path, String code, Pattern pattern, String message) {
        Matcher m = pattern.matcher(code);
        while (m.find()) {
            int line = 1;
            for (int i = 0; i < m.start(); i++) {
                if (code.charAt(i) == '\n') line++;
            }
            found.add(path + ":" + line + " " + message);
        }
    }

    /** Blanks comments and string/char literals, keeps newlines so line numbers stay correct. */
    static String strip(String text) {
        StringBuilder out = new StringBuilder(text.length());
        int i = 0;
        int n = text.length();
        while (i < n) {
            char c = text.charAt(i);
            char next = i + 1 < n ? text.charAt(i + 1) : '\0';
            if (c == '/' && next == '/') {
                while (i < n && text.charAt(i) != '\n') { out.append(' '); i++; }
            } else if (c == '/' && next == '*') {
                out.append("  ");
                i += 2;
                while (i < n && !(text.charAt(i) == '*' && i + 1 < n && text.charAt(i + 1) == '/')) {
                    out.append(text.charAt(i) == '\n' ? '\n' : ' ');
                    i++;
                }
                if (i < n) { out.append("  "); i += 2; }
            } else if (c == '"' && text.startsWith("\"\"\"", i)) {
                out.append("   ");
                i += 3;
                while (i < n && !text.startsWith("\"\"\"", i)) {
                    out.append(text.charAt(i) == '\n' ? '\n' : ' ');
                    i++;
                }
                if (i < n) { out.append("   "); i += 3; }
            } else if (c == '"' || c == '\'') {
                out.append(' ');
                i++;
                while (i < n && text.charAt(i) != c && text.charAt(i) != '\n') {
                    if (text.charAt(i) == '\\' && i + 1 < n) { out.append(' '); i++; }
                    out.append(' ');
                    i++;
                }
                if (i < n && text.charAt(i) == c) { out.append(' '); i++; }
            } else {
                out.append(c);
                i++;
            }
        }
        return out.toString();
    }

    // Fixtures are concatenated so that a plain grep of the tree does not hit this file's own text.
    private static final String SOCKET_CALL = "new " + "Socket(";
    private static final String DECLARE = "boolean " + "isReachable(";

    @Test
    void inlineProbeIsReportedWithFileAndLine() {
        String text = "class A {\n  " + DECLARE + "int p) {\n    try (var s = " + SOCKET_CALL + ")) { return true; }\n  }\n}\n";
        List<String> v = violations(Map.of("at/htl/service/A.java", text));
        assertEquals(2, v.size(), v.toString());
        assertTrue(v.stream().anyMatch(s -> s.startsWith("at/htl/service/A.java:2 ") && s.contains("ServiceProbe")), v.toString());
        assertTrue(v.stream().anyMatch(s -> s.startsWith("at/htl/service/A.java:3 ")), v.toString());
    }

    @Test
    void fullyQualifiedSocketIsReported() {
        String text = "class A { Object o = " + "new java.net." + "Socket(); }";
        assertEquals(1, violations(Map.of("at/htl/A.java", text)).size());
    }

    @Test
    void ownerAndAllowListedFileAreNotReported() {
        String text = DECLARE + "String h) { return " + SOCKET_CALL + ") != null; }";
        Map<String, String> sources = new LinkedHashMap<>();
        sources.put(OWNER, text);
        sources.put("at/htl/fullrun/StoreOnboardingFullRunIT.java", text);
        assertEquals(List.of(), violations(sources));
    }

    @Test
    void commentsAndStringLiteralsAreNotReported() {
        String text = "// " + SOCKET_CALL + ")\n/* " + DECLARE + " */\nclass A { String s = \"" + SOCKET_CALL + "\"; char c = '\"'; }\n"
                + "/** doc " + SOCKET_CALL + ") */\nclass B {}\n";
        assertEquals(List.of(), violations(Map.of("at/htl/A.java", text)));
    }

    @Test
    void lineNumbersSurviveStrippedComments() {
        String text = "/*\n * x\n */\nclass A { Object o = " + SOCKET_CALL + "); }\n";
        List<String> v = violations(Map.of("at/htl/A.java", text));
        assertEquals(1, v.size());
        assertTrue(v.get(0).startsWith("at/htl/A.java:4 "), v.get(0));
    }

    @Test
    void testTreeHasNoPrivateProbe() throws IOException {
        Path root = Path.of("src/test/java");
        assertTrue(Files.isDirectory(root), "src/test/java not found from " + Path.of("").toAbsolutePath()
                + "; the guard must run in the module directory");
        Map<String, String> sources = new LinkedHashMap<>();
        try (Stream<Path> files = Files.walk(root)) {
            files.filter(p -> p.toString().endsWith(".java")).sorted().forEach(p -> {
                try {
                    sources.put(root.relativize(p).toString().replace('\\', '/'), Files.readString(p));
                } catch (IOException e) {
                    throw new UncheckedIOException(e);
                }
            });
        }
        assertTrue(sources.containsKey(OWNER), "owner file missing: " + OWNER);
        assertEquals(List.of(), violations(sources),
                "socket probes belong in testsupport/ServiceProbe; see openspec change consolidate-backend-test-service-reachability-probes");
    }
}
