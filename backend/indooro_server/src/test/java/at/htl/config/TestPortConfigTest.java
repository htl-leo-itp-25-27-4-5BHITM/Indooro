package at.htl.config;

import io.quarkus.test.junit.QuarkusTest;
import org.eclipse.microprofile.config.ConfigProvider;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * The HTTP test port is random (profile line {@code %test.quarkus.http.test-port=0}). Quarkus replaces the
 * configured 0 by the port it bound, so the value read here is a real port and never the old default 8081.
 */
@QuarkusTest
class TestPortConfigTest {

    @Test
    void serverRunsOnABoundRandomPort() {
        int port = ConfigProvider.getConfig().getValue("quarkus.http.test-port", Integer.class);
        assertTrue(port > 0, "test port must be a bound port, got " + port);
        assertNotEquals(8081, port);
    }
}
