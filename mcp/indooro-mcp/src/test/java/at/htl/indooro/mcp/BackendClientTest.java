package at.htl.indooro.mcp;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class BackendClientTest {

    private static final class MutableClock extends Clock {
        Instant now = Instant.parse("2026-12-16T08:00:00Z");

        @Override
        public ZoneId getZone() {
            return ZoneOffset.UTC;
        }

        @Override
        public Clock withZone(ZoneId zone) {
            return this;
        }

        @Override
        public Instant instant() {
            return now;
        }
    }

    private final MutableClock clock = new MutableClock();
    private FakeBackend fake;
    private BackendClient client;

    @BeforeEach
    void start() throws IOException {
        fake = new FakeBackend();
        Settings settings = Settings.from(fake.environment());
        client = new BackendClient(settings, new TokenProvider(settings, clock));
    }

    @AfterEach
    void stop() {
        fake.close();
    }

    private long logins() {
        return fake.requests.stream().filter(r -> r.contains("openid-connect/token")).count();
    }

    @Test
    void tokenIsReusedAndRenewedBeforeItExpires() {
        client.stores(null, 10);
        client.stores(null, 10);
        assertEquals(1, logins());
        clock.now = clock.now.plusSeconds(280);
        client.stores(null, 10);
        assertEquals(2, logins());
    }

    @Test
    void errorStatusesBecomeClearMessagesWithoutSecrets() {
        UUID store = UUID.fromString(FakeBackend.MITTE);
        for (int status : new int[] {401, 403, 404, 500}) {
            fake.answers.put("/api/stores/" + store + "/readiness",
                    new FakeBackend.Answer(status, "{\"detail\":\"internal test-password\"}"));
            BackendException error = assertThrows(BackendException.class, () -> client.readiness(store));
            assertEquals(status, error.status());
            assertTrue(error.getMessage().contains("(" + status + ")"), error.getMessage());
            if (status == 401 || status == 500) {
                assertFalse(error.getMessage().contains("test-password"));
            }
            assertFalse(error.getMessage().contains("token-1"));
        }
    }

    @Test
    void failedLoginDoesNotRepeatTheAnswerOrTheSecrets() {
        fake.answers.put("/realms/indooro/protocol/openid-connect/token",
                new FakeBackend.Answer(401, "{\"error_description\":\"bad test-password test-client-secret\"}"));
        BackendException error = assertThrows(BackendException.class, () -> client.stores(null, 10));
        assertFalse(error.getMessage().contains("test-password"));
        assertFalse(error.getMessage().contains("test-client-secret"));
    }
}
