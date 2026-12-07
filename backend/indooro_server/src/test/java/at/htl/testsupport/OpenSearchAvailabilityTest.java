package at.htl.testsupport;

import at.htl.testsupport.OpenSearchAvailability.Decision;
import at.htl.testsupport.OpenSearchAvailability.Outcome;
import org.junit.jupiter.api.Test;
import org.opentest4j.AssertionFailedError;
import org.opentest4j.TestAbortedException;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Pure decision logic of {@link OpenSearchAvailability}; no socket, no environment, no Quarkus. */
class OpenSearchAvailabilityTest {

    private static final String[] CI_VALUES = {null, "", "false", "true", "TRUE"};

    @Test
    void reachableRunsWithAnyCiValue() {
        for (String ci : CI_VALUES) {
            Decision d = OpenSearchAvailability.decide(true, ci, 9200, "FooTest");
            assertEquals(Outcome.RUN, d.outcome(), "ci=" + ci);
        }
    }

    @Test
    void unreachableWithoutCiIsSkippedWithReasonNamingThePort() {
        for (String ci : new String[] {null, "", "false"}) {
            Decision d = OpenSearchAvailability.decide(false, ci, 9201, "FooTest");
            assertEquals(Outcome.SKIP, d.outcome(), "ci=" + ci);
            assertTrue(d.message().startsWith("OpenSearch nicht erreichbar"), d.message());
            assertTrue(d.message().contains("9201"), d.message());
        }
    }

    @Test
    void unreachableInCiFailsWithPortAndClassName() {
        for (String ci : new String[] {"true", "TRUE"}) {
            Decision d = OpenSearchAvailability.decide(false, ci, 9201, "FooTest");
            assertEquals(Outcome.FAIL, d.outcome(), "ci=" + ci);
            assertTrue(d.message().contains("9201"), d.message());
            assertTrue(d.message().contains("FooTest"), d.message());
            assertTrue(d.message().contains("darf in der CI nicht uebersprungen werden"), d.message());
        }
    }

    @Test
    void requireFailsForFailDecisionAsAssertionFailure() {
        Decision d = OpenSearchAvailability.decide(false, "true", 9200, "FooTest");
        assertThrows(AssertionFailedError.class, () -> OpenSearchAvailability.require(d));
    }

    @Test
    void requireAbortsForSkipDecision() {
        Decision d = OpenSearchAvailability.decide(false, null, 9200, "FooTest");
        assertThrows(TestAbortedException.class, () -> OpenSearchAvailability.require(d));
    }

    @Test
    void requireReturnsForRunDecision() {
        Decision d = OpenSearchAvailability.decide(true, "true", 9200, "FooTest");
        assertDoesNotThrow(() -> OpenSearchAvailability.require(d));
    }

    @Test
    void probeIsTrueForAListeningPortAndFalseAfterClose() throws java.io.IOException {
        int port = TestPorts.freePort();
        try (java.net.ServerSocket server = new java.net.ServerSocket(port, 1, java.net.InetAddress.getLoopbackAddress())) {
            assertTrue(OpenSearchAvailability.probe(port));
        }
        org.junit.jupiter.api.Assertions.assertFalse(OpenSearchAvailability.probe(port));
    }
}
