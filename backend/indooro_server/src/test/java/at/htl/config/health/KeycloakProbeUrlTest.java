package at.htl.config.health;

import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.Test;

import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** The Keycloak URL is an input of the real probe; the group response must not leak any part of it. */
class KeycloakProbeUrlTest {

    private static KeycloakProbe probeFor(String url) {
        KeycloakProbe probe = new KeycloakProbe();
        probe.authServerUrl = url;
        probe.oidcEnabled = true;
        probe.init();
        return probe;
    }

    private static String serialisedGroup(DependencyProbe keycloak) {
        DependencyHealthCheck check = new DependencyHealthCheck();
        jakarta.enterprise.inject.Instance<DependencyProbe> instance = org.mockito.Mockito.mock(jakarta.enterprise.inject.Instance.class);
        org.mockito.Mockito.doAnswer(inv -> {
            inv.getArgument(0, java.util.function.Consumer.class).accept(keycloak);
            return null;
        }).when(instance).forEach(org.mockito.ArgumentMatchers.any());
        check.probes = instance;
        check.cache = new DependencyProbeCache();
        check.openAiEnabled = false;
        check.openAiApiKey = java.util.Optional.empty();
        var response = check.call();
        return response.getName() + response.getStatus() + response.getData().orElseThrow();
    }

    @Test
    void reachableKeycloakIsUpAndItsUrlParts_doNotAppearInTheResponse() throws Exception {
        HttpServer server = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
        server.createContext("/realms/secret-realm-name/.well-known/openid-configuration", exchange -> {
            exchange.sendResponseHeaders(200, -1);
            exchange.close();
        });
        server.start();
        try {
            int port = server.getAddress().getPort();
            String url = "http://127.0.0.1:" + port + "/realms/secret-realm-name";
            KeycloakProbe probe = probeFor(url);
            assertTrue(probe.check().up());
            String serialised = serialisedGroup(probe);
            assertTrue(serialised.contains("keycloak"), serialised);
            assertFalse(serialised.contains("secret-realm-name"), serialised);
            assertFalse(serialised.contains("127.0.0.1"), serialised);
            assertFalse(serialised.contains(String.valueOf(port)), serialised);
            assertFalse(serialised.contains("http"), serialised);
        } finally {
            server.stop(0);
        }
    }

    @Test
    void unreachableKeycloakIsDownWithAFixedCodeAndNoUrl() throws Exception {
        int closedPort;
        try (java.net.ServerSocket s = new java.net.ServerSocket(0, 1, InetAddress.getLoopbackAddress())) {
            closedPort = s.getLocalPort();
        }
        String url = "http://127.0.0.1:" + closedPort + "/realms/secret-realm-name";
        KeycloakProbe probe = probeFor(url);
        DependencyProbe.Result result = probe.check();
        assertFalse(result.up());
        assertTrue(List.of("unreachable", "timeout").contains(result.detail()), result.detail());
        String serialised = serialisedGroup(probe);
        assertTrue(serialised.contains("DOWN"), serialised);
        assertFalse(serialised.contains("secret-realm-name"), serialised);
        assertFalse(serialised.contains(String.valueOf(closedPort)), serialised);
        assertFalse(serialised.contains("127.0.0.1"), serialised);
    }

    @Test
    void anErrorStatusFromKeycloakIsReportedAsHttpStatusWithoutTheCode() throws Exception {
        HttpServer server = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
        server.createContext("/", exchange -> {
            exchange.sendResponseHeaders(500, -1);
            exchange.close();
        });
        server.start();
        try {
            KeycloakProbe probe = probeFor("http://127.0.0.1:" + server.getAddress().getPort() + "/realms/x/");
            DependencyProbe.Result result = probe.check();
            assertFalse(result.up());
            assertEquals("http_status", result.detail());
        } finally {
            server.stop(0);
        }
    }
}
