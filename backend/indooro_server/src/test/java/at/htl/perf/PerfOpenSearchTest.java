package at.htl.perf;

import org.junit.jupiter.api.Test;

import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Pure tests of the skip-or-fail decision and the index name guard. No OpenSearch needed. */
class PerfOpenSearchTest {

    @Test
    void reachableProceeds() {
        assertEquals(PerfOpenSearch.Decision.PROCEED, PerfOpenSearch.decide(true, Map.of("CI", "true")));
        assertEquals(PerfOpenSearch.Decision.PROCEED, PerfOpenSearch.decide(true, Map.of()));
    }

    @Test
    void unreachableOnDeveloperMachineSkips() {
        assertEquals(PerfOpenSearch.Decision.SKIP, PerfOpenSearch.decide(false, Map.of()));
        assertEquals(PerfOpenSearch.Decision.SKIP, PerfOpenSearch.decide(false, Map.of("CI", "false")));
        assertEquals(PerfOpenSearch.Decision.SKIP, PerfOpenSearch.decide(false, Map.of("CI", "")));
    }

    @Test
    void unreachableInCiFails() {
        assertEquals(PerfOpenSearch.Decision.FAIL, PerfOpenSearch.decide(false, Map.of("CI", "true")));
        assertEquals(PerfOpenSearch.Decision.FAIL, PerfOpenSearch.decide(false, Map.of("CI", "TRUE")));
    }

    @Test
    void failureMessageNamesThePort() {
        String message = PerfOpenSearch.unreachableMessage(9234);
        assertTrue(message.contains("9234"), message);
        assertTrue(message.contains("STORE_ISOLATION_OPENSEARCH_PORT"), message);
    }

    @Test
    void productionIndexNameIsRefused() {
        assertThrows(IllegalArgumentException.class, () -> PerfOpenSearch.requireTestIndex("products"));
        assertThrows(IllegalArgumentException.class, () -> PerfOpenSearch.requireTestIndex("products_live"));
        assertThrows(IllegalArgumentException.class, () -> PerfOpenSearch.requireTestIndex("anything_else"));
        assertEquals("products_perf_test", PerfOpenSearch.requireTestIndex("products_perf_test"));
    }
}
