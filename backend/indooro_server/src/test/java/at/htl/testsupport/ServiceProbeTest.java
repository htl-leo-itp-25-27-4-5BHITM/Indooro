package at.htl.testsupport;

import java.io.IOException;
import java.net.InetAddress;
import java.net.ServerSocket;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Socket probe of {@link ServiceProbe}; loopback only, free ports, no Quarkus. */
class ServiceProbeTest {

    @Test
    void listeningPortIsReachable() throws IOException {
        int port = TestPorts.freePort();
        try (ServerSocket server = new ServerSocket(port, 1, InetAddress.getLoopbackAddress())) {
            assertTrue(ServiceProbe.isReachable("localhost", port, 500));
            assertTrue(ServiceProbe.isLocalReachable(port));
        }
    }

    @Test
    void closedPortIsNotReachableAndDoesNotThrow() throws IOException {
        int port = TestPorts.freePort();
        assertFalse(ServiceProbe.isReachable("localhost", port, 500));
        assertFalse(ServiceProbe.isLocalReachable(port));
    }

    @Test
    void unresolvableHostIsNotReachable() {
        assertFalse(ServiceProbe.isReachable("no-such-host.invalid", 9200, 200));
    }

    @Test
    void unroutableHostIsNotReachable() {
        // TEST-NET-1 (RFC 5737); a sandbox may refuse at once or drop, both mean false
        assertFalse(ServiceProbe.isReachable("192.0.2.1", 9200, 50));
    }
}
