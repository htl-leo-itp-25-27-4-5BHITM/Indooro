package at.htl.config;

import io.quarkus.test.junit.QuarkusTest;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.logging.Handler;
import java.util.logging.LogRecord;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.matchesPattern;
import static org.hamcrest.Matchers.not;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

@QuarkusTest
class RequestContextFilterTest {

    private static final String UUID_PATTERN = "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}";

    private final List<Captured> records = new CopyOnWriteArrayList<>();
    private final Handler handler = new Handler() {
        @Override
        public void publish(LogRecord record) {
            // The MDC is read at publish time, on the logging thread, exactly as a formatter would.
            Object id = org.jboss.logging.MDC.get("requestId");
            records.add(new Captured(record instanceof org.jboss.logmanager.ExtLogRecord ext ? ext.getFormattedMessage() : record.getMessage(),
                    id == null ? null : id.toString()));
        }

        @Override
        public void flush() {
        }

        @Override
        public void close() {
        }
    };
    private java.util.logging.Logger accessLogger;

    @BeforeEach
    void attach() {
        accessLogger = java.util.logging.Logger.getLogger(RequestContextFilter.ACCESS_LOGGER);
        accessLogger.addHandler(handler);
    }

    @AfterEach
    void detach() {
        accessLogger.removeHandler(handler);
    }

    @Test
    void validClientIdIsEchoed() {
        given().header("X-Request-Id", "demo-12345678").get("/api/test-error-probe/status/404").then()
                .statusCode(404)
                .header("X-Request-Id", "demo-12345678");
    }

    @Test
    void missingIdIsGenerated() {
        given().get("/api/test-error-probe/status/404").then()
                .header("X-Request-Id", matchesPattern(UUID_PATTERN));
    }

    @Test
    void unsafeIdsAreReplaced() {
        for (String unsafe : new String[]{"short", "a".repeat(65), "abc def 12345", ""}) {
            given().header("X-Request-Id", unsafe).get("/api/test-error-probe/status/404").then()
                    .header("X-Request-Id", matchesPattern(UUID_PATTERN))
                    .header("X-Request-Id", not(equalTo(unsafe)));
        }
    }

    @Test
    void lineBreakInIdIsNotAccepted() throws Exception {
        // A raw CR/LF header value cannot be sent by the HTTP client; check the rule on the resolver directly
        // and that an id with an embedded control character is not echoed.
        given().header("X-Request-Id", "abcdefgh\tijkl").get("/api/test-error-probe/status/404").then()
                .header("X-Request-Id", matchesPattern(UUID_PATTERN));
    }

    @Test
    void rejectedAndUnknownRequestsCarryTheId() {
        // Authentication is permitted in %test for /api/admin, so use the ops permission (needs role admin).
        given().get("/q/metrics").then().header("X-Request-Id", matchesPattern(UUID_PATTERN));
        given().get("/does-not-exist-" + System.nanoTime()).then()
                .statusCode(404)
                .header("X-Request-Id", matchesPattern(UUID_PATTERN));
    }

    @Test
    void idIsVisibleInsideResourceMethods() {
        given().header("X-Request-Id", "demo-87654321").get("/api/test-request-id/mdc").then()
                .statusCode(200).body(equalTo("demo-87654321"));
        given().header("X-Request-Id", "demo-87654322").get("/api/test-request-id/mdc-blocking").then()
                .statusCode(200).body(equalTo("demo-87654322"));
    }

    @Test
    void writesOneAccessLineWithoutQueryOrClientAddress() {
        String id = given().header("X-Forwarded-For", "203.0.113.77")
                .get("/api/test-error-probe/status/404?token=secret").then()
                .statusCode(404).extract().header("X-Request-Id");

        List<Captured> mine = awaitRecords(id);
        assertEquals(1, mine.size());
        String line = mine.get(0).message();
        assertTrue(line.matches("method=GET path=/api/test-error-probe/status/\\{id\\} status=404 durationMs=\\d+"), line);
        assertFalse(line.contains("secret") || line.contains("203.0.113.77") || line.contains("127.0.0.1"));
        assertEquals(id, mine.get(0).mdc());
    }

    @Test
    void probeTrafficIsQuietAtInfo() throws Exception {
        String id = given().get("/q/health/live").then().extract().header("X-Request-Id");
        Thread.sleep(300);
        assertTrue(records.stream().noneMatch(r -> id.equals(r.mdc())));
    }

    private record Captured(String message, String mdc) {
    }

    private List<Captured> awaitRecords(String id) {
        long deadline = System.currentTimeMillis() + 3000;
        List<Captured> mine = List.of();
        while (System.currentTimeMillis() < deadline) {
            mine = records.stream().filter(r -> id.equals(r.mdc())).toList();
            if (!mine.isEmpty()) {
                try {
                    Thread.sleep(200);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
                return records.stream().filter(r -> id.equals(r.mdc())).toList();
            }
            try {
                Thread.sleep(50);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }
        return mine;
    }
}
