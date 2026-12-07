package at.htl.testsupport;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.platform.engine.discovery.DiscoverySelectors.selectClass;

import at.htl.testsupport.harness.ShrinkingHarnessFixture;
import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.platform.engine.TestExecutionResult;
import org.junit.platform.engine.reporting.ReportEntry;
import org.junit.platform.launcher.TestExecutionListener;
import org.junit.platform.launcher.TestIdentifier;
import org.junit.platform.launcher.core.LauncherDiscoveryRequestBuilder;
import org.junit.platform.launcher.core.LauncherFactory;

/**
 * Proves the failure handling the property tests rely on: shrunk sample, seed in the report, replay from the
 * database and replay from the seed. The deliberately failing property lives in {@link ShrinkingHarnessFixture}
 * and is run here through the launcher with its own temporary jqwik database. The failure reports of the
 * fixture appear in the build log; that is expected.
 */
class JqwikFailureHandlingTest {

    private static final Pattern SEED = Pattern.compile("seed\\s*=\\s*(-?\\d+)");
    private static final Pattern ORIGINAL = Pattern.compile("Original Sample\\s*-+\\s*(.*?)(?:\\R\\s*\\R|$)", Pattern.DOTALL);

    @TempDir
    Path tmp;

    /** Everything the fixture run reported: failure messages and published entries. */
    private record Run(boolean failed, String report) {}

    private Run run(String afterFailure) {
        var builder = LauncherDiscoveryRequestBuilder.request()
                .selectors(selectClass(ShrinkingHarnessFixture.class))
                .configurationParameter("jqwik.database", tmp.resolve("jqwik-database").toString())
                .configurationParameter("jqwik.reporting.onlyfailures", "true");
        if (afterFailure != null) {
            builder.configurationParameter("jqwik.failures.after.default", afterFailure);
        }
        List<String> parts = new ArrayList<>();
        boolean[] failed = {false};
        TestExecutionListener listener = new TestExecutionListener() {
            @Override
            public void reportingEntryPublished(TestIdentifier id, ReportEntry entry) {
                parts.add(entry.getKeyValuePairs().toString());
            }

            @Override
            public void executionFinished(TestIdentifier id, TestExecutionResult result) {
                if (result.getStatus() == TestExecutionResult.Status.FAILED) {
                    failed[0] = true;
                    result.getThrowable().ifPresent(t -> parts.add(String.valueOf(t.getMessage())));
                }
            }
        };
        // jqwik writes the failure report to stdout; capture it and echo it so the build log keeps it.
        var original = System.out;
        var captured = new ByteArrayOutputStream();
        System.setOut(new PrintStream(captured, true, StandardCharsets.UTF_8));
        try {
            LauncherFactory.create().execute(builder.build(), listener);
        } finally {
            System.setOut(original);
        }
        String stdout = captured.toString(StandardCharsets.UTF_8);
        original.print(stdout);
        parts.add(stdout);
        return new Run(failed[0], String.join("\n", parts));
    }

    private static String seedOf(String report) {
        Matcher m = SEED.matcher(report);
        assertTrue(m.find(), "report has a seed line: " + report);
        return m.group(1);
    }

    private static String originalOf(String report) {
        Matcher m = ORIGINAL.matcher(report);
        assertTrue(m.find(), "report has an original sample: " + report);
        return m.group(1).trim();
    }

    @Test
    void failureReportsShrunkSampleAndSeedAndReplaysFromDatabaseAndSeed() {
        Run first = run(null);
        assertTrue(first.failed(), "fixture must fail: " + first.report());
        assertTrue(first.report().contains("Shrunk Sample"), first.report());
        assertTrue(first.report().contains("xs: [10]"), first.report());
        assertTrue(first.report().contains("Original Sample"), first.report());
        String seed = seedOf(first.report());
        String original = originalOf(first.report());
        assertTrue(Files.exists(tmp.resolve("jqwik-database")), "temp database was used");

        // Same database: the stored failing sample is retried (SAMPLE_FIRST is the jqwik default).
        Run second = run(null);
        assertTrue(second.failed(), second.report());
        assertTrue(second.report().contains("xs: [10]"), second.report());
        assertEquals(seed, seedOf(second.report()));

        // Same database, previous seed: the same original sample is generated again.
        Run third = run("PREVIOUS_SEED");
        assertTrue(third.failed(), third.report());
        assertEquals(seed, seedOf(third.report()));
        assertEquals(original, originalOf(third.report()));
        assertTrue(third.report().contains("xs: [10]"), third.report());
    }

    @Test
    void fixtureNameIsNotSelectedByTheDefaultSurefirePatterns() {
        String name = ShrinkingHarnessFixture.class.getSimpleName();
        assertFalse(name.startsWith("Test"), name);
        for (String suffix : new String[] {"Test", "Tests", "TestCase"}) {
            assertFalse(name.endsWith(suffix), name);
        }
        assertFalse(ShrinkingHarnessFixture.class.getName().contains("$"));
    }
}
