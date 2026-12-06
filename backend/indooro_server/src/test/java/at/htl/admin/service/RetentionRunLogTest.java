package at.htl.admin.service;

import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class RetentionRunLogTest {

    private static final Instant T1 = Instant.parse("2026-12-06T02:15:00Z");
    private static final Instant T2 = Instant.parse("2026-12-07T02:15:00Z");

    @Test
    void noRunGivesNull() {
        assertNull(new RetentionRunLog().last("upsell-events"));
    }

    @Test
    void recordThenReadReturnsTimeCountAndResult() {
        RetentionRunLog log = new RetentionRunLog();
        log.record("upsell-events", T1, 12, true);

        RetentionRunLog.RunResult run = log.last("upsell-events");
        assertEquals(T1, run.at());
        assertEquals(12, run.changed());
        assertTrue(run.ok());
    }

    @Test
    void secondRecordReplacesFirstAndIdsAreIndependent() {
        RetentionRunLog log = new RetentionRunLog();
        log.record("a", T1, 1, true);
        log.record("b", T1, 2, true);
        log.record("a", T2, 0, false);

        assertEquals(T2, log.last("a").at());
        assertFalse(log.last("a").ok());
        assertEquals(2, log.last("b").changed());
        assertTrue(log.last("b").ok());
    }

    @Test
    void concurrentRecordsDoNotLoseAnId() throws Exception {
        RetentionRunLog log = new RetentionRunLog();
        ExecutorService pool = Executors.newFixedThreadPool(8);
        for (int i = 0; i < 8; i++) {
            int n = i;
            pool.submit(() -> log.record("step-" + n, T1, n, true));
        }
        pool.shutdown();
        assertTrue(pool.awaitTermination(10, TimeUnit.SECONDS));
        for (int i = 0; i < 8; i++) {
            assertNotNull(log.last("step-" + i));
            assertEquals(i, log.last("step-" + i).changed());
        }
    }
}
