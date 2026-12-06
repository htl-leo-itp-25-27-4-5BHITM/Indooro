package at.htl.config.health;

import jakarta.enterprise.inject.Instance;
import org.eclipse.microprofile.health.HealthCheckResponse;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Optional;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class DependencyHealthCheckTest {

    private static DependencyProbe probe(String name, DependencyProbe.Result result) {
        return new DependencyProbe() {
            @Override
            public String name() {
                return name;
            }

            @Override
            public Result check() {
                return result;
            }
        };
    }

    @SuppressWarnings("unchecked")
    private static DependencyHealthCheck check(String openAiKey, boolean openAiEnabled, DependencyProbe... probes) {
        DependencyHealthCheck check = new DependencyHealthCheck();
        Instance<DependencyProbe> instance = mock(Instance.class);
        when(instance.iterator()).thenAnswer(inv -> List.of(probes).iterator());
        org.mockito.Mockito.doAnswer(inv -> {
            List.of(probes).forEach(inv.getArgument(0, java.util.function.Consumer.class));
            return null;
        }).when(instance).forEach(org.mockito.ArgumentMatchers.any());
        check.probes = instance;
        check.cache = new DependencyProbeCache();
        check.openAiEnabled = openAiEnabled;
        check.openAiApiKey = Optional.ofNullable(openAiKey);
        return check;
    }

    private static final DependencyProbe.Result UP = DependencyProbe.Result.up(3);

    @Test
    void allUp() {
        HealthCheckResponse response = check("", false, probe("postgres", UP), probe("opensearch", UP),
                probe("keycloak", UP)).call();
        assertEquals(HealthCheckResponse.Status.UP, response.getStatus());
        var data = response.getData().orElseThrow();
        for (String name : List.of("postgres", "opensearch", "keycloak")) {
            assertEquals("UP", data.get(name));
            assertTrue(data.containsKey(name + ".latencyMs"));
        }
        assertEquals("not-configured", data.get("openai"));
    }

    @Test
    void oneDownMakesGroupDownWithDetail() {
        HealthCheckResponse response = check("", false, probe("postgres", UP),
                probe("opensearch", DependencyProbe.Result.down(1, "unreachable")), probe("keycloak", UP)).call();
        assertEquals(HealthCheckResponse.Status.DOWN, response.getStatus());
        assertEquals("DOWN", response.getData().orElseThrow().get("opensearch"));
        assertEquals("unreachable", response.getData().orElseThrow().get("opensearch.detail"));
    }

    @Test
    void dataHasOnlyAllowedKeysAndDetailCodes() {
        HealthCheckResponse response = check("sk-test-secret", true, probe("postgres", UP),
                probe("opensearch", DependencyProbe.Result.down(1, "timeout")),
                probe("keycloak", DependencyProbe.Result.disabled())).call();
        Set<String> allowedSuffixes = Set.of("", ".latencyMs", ".detail");
        Set<String> allowedDetails = Set.of("ok", "timeout", "unreachable", "http_status", "stale", "disabled");
        response.getData().orElseThrow().forEach((key, value) -> {
            if (key.equals("openai")) {
                return;
            }
            String base = key.contains(".") ? key.substring(0, key.indexOf('.')) : key;
            assertTrue(Set.of("postgres", "opensearch", "keycloak").contains(base), key);
            assertTrue(allowedSuffixes.contains(key.substring(base.length())), key);
            if (key.endsWith(".detail")) {
                assertTrue(allowedDetails.contains(String.valueOf(value)), key);
            }
        });
    }

    @Test
    void noSecretOrAddressInResponseAndOpenAiConfigured() {
        HealthCheckResponse response = check("sk-test-secret", true, probe("postgres", UP),
                probe("opensearch", UP), probe("keycloak", UP)).call();
        String serialised = response.getName() + response.getData().orElseThrow();
        assertFalse(serialised.contains("sk-test-secret"));
        assertFalse(serialised.contains("keycloak.internal"));
        assertFalse(serialised.contains("8180"));
        assertEquals("configured", response.getData().orElseThrow().get("openai"));
    }

    @Test
    void openAiNeedsEnabledFlagAndKey() {
        assertEquals("not-configured", check("sk-x", false, probe("postgres", UP)).call()
                .getData().orElseThrow().get("openai"));
        assertEquals("not-configured", check("  ", true, probe("postgres", UP)).call()
                .getData().orElseThrow().get("openai"));
    }

    @Test
    void disabledKeycloakDoesNotMakeGroupDown() {
        HealthCheckResponse response = check("", false, probe("postgres", UP), probe("opensearch", UP),
                probe("keycloak", DependencyProbe.Result.disabled())).call();
        assertEquals(HealthCheckResponse.Status.UP, response.getStatus());
        assertEquals("disabled", response.getData().orElseThrow().get("keycloak.detail"));
    }
}
