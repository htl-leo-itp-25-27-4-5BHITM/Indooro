package at.htl.perf;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Stream;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Source scan: no clock and no timeout in benchmark sources except {@code Informational.java}. */
class NoWallClockInGatesTest {

    private static final Path TEST_SOURCES = Path.of("src/test/java");
    private static final Path PERF_DIR = TEST_SOURCES.resolve("at/htl/perf");
    private static final List<Path> BENCHMARK_CLASSES = List.of(
            TEST_SOURCES.resolve("at/htl/admin/readiness/SpatialModelWorkBenchmarkTest.java"),
            TEST_SOURCES.resolve("at/htl/service/SearchQueryShapeBenchmarkTest.java"),
            TEST_SOURCES.resolve("at/htl/service/SearchIndexWorkBenchmarkTest.java"),
            TEST_SOURCES.resolve("at/htl/service/route/ShoppingRouteOrderWorkBenchmarkTest.java"),
            TEST_SOURCES.resolve("at/htl/service/route/ShoppingRouteOrderPerformanceTest.java"));

    @Test
    void benchmarkSourcesContainNoClockOrTimeout() throws IOException {
        List<String> found = new ArrayList<>();
        List<Path> files = new ArrayList<>();
        try (Stream<Path> perf = Files.list(PERF_DIR)) {
            perf.filter(p -> p.toString().endsWith(".java")).forEach(files::add);
        }
        files.addAll(BENCHMARK_CLASSES);
        int scanned = 0;
        for (Path file : files) {
            String name = file.getFileName().toString();
            if (WallClockScan.isExempt(name)) {
                continue;
            }
            assertTrue(Files.exists(file), "benchmark source missing: " + file);
            found.addAll(WallClockScan.violations(file.toString(), Files.readString(file)));
            scanned++;
        }
        assertTrue(scanned >= 5, "the scan found only " + scanned + " files");
        assertEquals(List.of(), found);
    }

    @Test
    void scanRejectsEveryToken() {
        for (String token : WallClockScan.TOKENS) {
            List<String> hit = WallClockScan.violations("Fake.java", "class Fake { void f() { x = " + token + "; } }");
            assertEquals(1, hit.size(), token);
            assertTrue(hit.get(0).contains("Fake.java") && hit.get(0).contains(token), hit.get(0));
        }
    }

    @Test
    void scanRejectsNanoTimeCall() {
        List<String> hit = WallClockScan.violations("Slow.java", "long t = System.nano" + "Time();");
        assertFalse(hit.isEmpty());
    }

    @Test
    void informationalIsTheOnlyExemptSourceBesidesTheScanItself() {
        assertTrue(WallClockScan.isExempt("Informational.java"));
        assertFalse(WallClockScan.isExempt("PerfBudgets.java"));
        assertFalse(WallClockScan.isExempt("SpatialModelWorkBenchmarkTest.java"));
    }

    @Test
    void cleanSourcePasses() {
        assertEquals(List.of(), WallClockScan.violations("Ok.java", "class Ok { long n = 3; }"));
    }
}
