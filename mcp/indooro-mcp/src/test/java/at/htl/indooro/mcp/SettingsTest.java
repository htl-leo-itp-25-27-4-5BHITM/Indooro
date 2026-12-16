package at.htl.indooro.mcp;

import org.junit.jupiter.api.Test;

import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.HashMap;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class SettingsTest {

    private static Map<String, String> env(String name, String value) {
        Map<String, String> env = new HashMap<>(Map.of("INDOORO_MCP_CLIENT_SECRET", "s3cret-client",
                "INDOORO_MCP_USERNAME", "u", "INDOORO_MCP_PASSWORD", "s3cret-password"));
        if (name != null) {
            env.put(name, value);
        }
        return env;
    }

    @Test
    void defaultsAreLoopback() {
        Settings settings = Settings.from(env(null, null));
        assertEquals("http://127.0.0.1:8080", settings.backendUrl().toString());
        assertEquals("http://127.0.0.1:8180", settings.keycloakUrl().toString());
    }

    @Test
    void remoteAndTrickAddressesAreRejected() {
        for (String variable : new String[] {"INDOORO_MCP_BACKEND_URL", "INDOORO_MCP_KEYCLOAK_URL"}) {
            for (String url : new String[] {"https://indooro.example.com", "http://192.168.1.10:8080",
                    "http://127.0.0.1.example.com", "http://localhost@example.com", "http://user:pw@127.0.0.1",
                    "ftp://127.0.0.1", "127.0.0.1:8080", "http://[::1", "http://0.0.0.0:8080"}) {
                IllegalStateException error = assertThrows(IllegalStateException.class,
                        () -> Settings.from(env(variable, url)), url);
                assertTrue(error.getMessage().startsWith(variable), error.getMessage());
                assertFalse(error.getMessage().contains("pw@"));
                assertFalse(error.getMessage().contains("s3cret"));
            }
        }
    }

    @Test
    void missingSecretNamesTheVariableOnly() {
        IllegalStateException error = assertThrows(IllegalStateException.class,
                () -> Settings.from(env("INDOORO_MCP_PASSWORD", " ")));
        assertTrue(error.getMessage().contains("INDOORO_MCP_PASSWORD"));
        assertFalse(error.getMessage().contains("s3cret"));
    }

    @Test
    void toStringHidesSecrets() {
        assertFalse(Settings.from(env(null, null)).toString().contains("s3cret"));
    }

    @Test
    void aNameThatResolvesOutsideLoopbackIsRejected() {
        InetAddress remote;
        InetAddress loopback;
        try {
            remote = InetAddress.getByAddress(new byte[] {10, 0, 0, 5});
            loopback = InetAddress.getByAddress(new byte[] {127, 0, 0, 1});
        } catch (UnknownHostException exception) {
            throw new AssertionError(exception);
        }
        Map<String, String> localhost = env("INDOORO_MCP_BACKEND_URL", "http://localhost:8080");
        IllegalStateException error = assertThrows(IllegalStateException.class,
                () -> Settings.from(localhost, host -> new InetAddress[] {loopback, remote}));
        assertTrue(error.getMessage().startsWith("INDOORO_MCP_BACKEND_URL"));
        assertThrows(IllegalStateException.class, () -> Settings.from(localhost, host -> new InetAddress[] {remote}));
        assertThrows(IllegalStateException.class, () -> Settings.from(localhost, host -> {
            throw new UnknownHostException(host);
        }));
        assertEquals("http://localhost:8080",
                Settings.from(localhost, host -> new InetAddress[] {loopback}).backendUrl().toString());
    }

    @Test
    void localhostResolvesToLoopbackOnThisMachine() {
        assertEquals("localhost", Settings.from(env("INDOORO_MCP_BACKEND_URL", "http://localhost:8080"))
                .backendUrl().getHost());
    }

    @Test
    void prepareLimitDefaultsToOneAndIsCutAtThree() {
        assertEquals(1, Settings.from(env(null, null)).prepareLimit());
        assertEquals(2, Settings.from(env("INDOORO_MCP_PREPARE_LIMIT", "2")).prepareLimit());
        assertEquals(3, Settings.from(env("INDOORO_MCP_PREPARE_LIMIT", "10")).prepareLimit());
        assertEquals(1, Settings.from(env("INDOORO_MCP_PREPARE_LIMIT", "0")).prepareLimit());
        assertEquals(1, Settings.from(env("INDOORO_MCP_PREPARE_LIMIT", "many")).prepareLimit());
    }
}
