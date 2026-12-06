package at.htl.config;

import org.junit.jupiter.api.Test;

import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class RequestIdsTest {

    @Test
    void acceptsSafeIds() {
        assertEquals("demo-12345678", RequestIds.resolve("demo-12345678"));
        assertEquals("A.b_c-1234", RequestIds.resolve("A.b_c-1234"));
        assertEquals("a".repeat(64), RequestIds.resolve("a".repeat(64)));
    }

    @Test
    void replacesUnsafeIdsByUuid() {
        String[] unsafe = {"short", "a".repeat(65), "abc def 12345", "abcdefgh\r\nX-Evil: 1", "", null, "{\"a\":\"bbbbbbbb\"}"};
        for (String value : unsafe) {
            String resolved = RequestIds.resolve(value);
            assertNotEquals(value, resolved);
            assertEquals(resolved, UUID.fromString(resolved).toString());
        }
    }

    @Test
    void currentIsEmptyOutsideARequest() {
        assertTrue(RequestIds.current().isEmpty());
    }
}
