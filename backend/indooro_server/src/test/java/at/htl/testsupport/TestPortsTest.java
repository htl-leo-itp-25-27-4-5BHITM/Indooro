package at.htl.testsupport;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class TestPortsTest {

    @Test
    void freePortIsInRangeAndBindableTwiceInARow() throws IOException {
        for (int i = 0; i < 2; i++) {
            int port = TestPorts.freePort();
            assertTrue(port >= 1 && port <= 65535, "port out of range: " + port);
            try (ServerSocket s = new ServerSocket(port, 1, InetAddress.getLoopbackAddress())) {
                assertEquals(port, s.getLocalPort());
            }
        }
    }

    @Test
    void sharedFreePortIsStablePerKey() throws IOException {
        int first = TestPorts.sharedFreePort("unit-test-key");
        assertEquals(first, TestPorts.sharedFreePort("unit-test-key"));
        assertEquals(first, Integer.parseInt(System.getProperty("indooro.test.port.unit-test-key")));
    }

    @Test
    void onlyCiVariableGivesItsValue() {
        assertEquals(9200, TestPorts.openSearchPort(Map.of("STORE_ISOLATION_OPENSEARCH_PORT", "9200")));
    }

    @Test
    void specificVariableWins() {
        assertEquals(9301, TestPorts.openSearchPort(
                Map.of("SEARCH_QUALITY_PORT", "9301", "STORE_ISOLATION_OPENSEARCH_PORT", "9200")));
    }

    @Test
    void defaultsTo9201WhenNothingOrBlankIsSet() {
        assertEquals(9201, TestPorts.openSearchPort(Map.of()));
        assertEquals(9201, TestPorts.openSearchPort(
                Map.of("SEARCH_QUALITY_PORT", " ", "STORE_ISOLATION_OPENSEARCH_PORT", "")));
    }

    @Test
    void blankSpecificVariableFallsThroughToCiVariable() {
        assertEquals(9200, TestPorts.openSearchPort(
                Map.of("SEARCH_QUALITY_PORT", " ", "STORE_ISOLATION_OPENSEARCH_PORT", "9200")));
    }

    @Test
    void invalidValuesNameTheVariable() {
        for (String bad : new String[] {"abc", "70000", "0", "-5"}) {
            IllegalArgumentException e = assertThrows(IllegalArgumentException.class,
                    () -> TestPorts.openSearchPort(Map.of("SEARCH_QUALITY_PORT", bad)));
            assertTrue(e.getMessage().contains("SEARCH_QUALITY_PORT"), e.getMessage());
        }
        IllegalArgumentException e = assertThrows(IllegalArgumentException.class,
                () -> TestPorts.openSearchPort(Map.of("STORE_ISOLATION_OPENSEARCH_PORT", "x")));
        assertTrue(e.getMessage().contains("STORE_ISOLATION_OPENSEARCH_PORT"), e.getMessage());
    }
}
