package at.htl.config.health;

import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.util.concurrent.Executors;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class KeycloakProbeTest {

    private HttpServer server;
    private volatile int status = 200;
    private volatile long delayMs = 0;
    private volatile String lastPath;
    private KeycloakProbe probe;

    @BeforeEach
    void setUp() throws IOException {
        server = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
        server.createContext("/", exchange -> {
            lastPath = exchange.getRequestURI().getPath();
            try {
                if (delayMs > 0) {
                    Thread.sleep(delayMs);
                }
                exchange.sendResponseHeaders(status, -1);
            } catch (Exception ignored) {
                // client gave up
            } finally {
                exchange.close();
            }
        });
        server.setExecutor(Executors.newCachedThreadPool());
        server.start();
        probe = probe("http://127.0.0.1:" + server.getAddress().getPort() + "/realms/indooro", true);
    }

    @AfterEach
    void tearDown() {
        server.stop(0);
    }

    private static KeycloakProbe probe(String url, boolean enabled) {
        KeycloakProbe p = new KeycloakProbe();
        p.authServerUrl = url;
        p.oidcEnabled = enabled;
        p.init();
        return p;
    }

    @Test
    void okForDiscoveryDocument() {
        DependencyProbe.Result result = probe.check();
        assertTrue(result.up());
        assertEquals("ok", result.detail());
        assertEquals("/realms/indooro/.well-known/openid-configuration", lastPath);
    }

    @Test
    void httpErrorIsHttpStatus() {
        status = 500;
        DependencyProbe.Result result = probe.check();
        assertFalse(result.up());
        assertEquals("http_status", result.detail());
    }

    @Test
    void slowAnswerTimesOutWithinTwoAndAHalfSeconds() {
        delayMs = 5000;
        long start = System.nanoTime();
        DependencyProbe.Result result = probe.check();
        long ms = (System.nanoTime() - start) / 1_000_000;
        assertFalse(result.up());
        assertEquals("timeout", result.detail());
        assertTrue(ms <= 2500, "took " + ms);
    }

    @Test
    void closedPortIsUnreachable() throws IOException {
        int port;
        try (ServerSocket socket = new ServerSocket(0)) {
            port = socket.getLocalPort();
        }
        DependencyProbe.Result result = probe("http://127.0.0.1:" + port + "/realms/indooro", true).check();
        assertFalse(result.up());
        assertEquals("unreachable", result.detail());
    }

    @Test
    void disabledOidcIsUpAndDisabled() {
        DependencyProbe.Result result = probe("http://127.0.0.1:1/realms/x", false).check();
        assertTrue(result.up());
        assertEquals("disabled", result.detail());
    }
}
