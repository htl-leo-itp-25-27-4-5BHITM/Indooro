package at.htl.config.health;

import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class DependencyProbeCacheTest {

    static final class FakeClock extends Clock {
        private long millis = 1_000_000;

        void advance(long ms) {
            millis += ms;
        }

        @Override
        public java.time.ZoneId getZone() {
            return ZoneOffset.UTC;
        }

        @Override
        public Clock withZone(java.time.ZoneId zone) {
            return this;
        }

        @Override
        public Instant instant() {
            return Instant.ofEpochMilli(millis);
        }
    }

    static final class CountingProbe implements DependencyProbe {
        final String name;
        final AtomicInteger calls = new AtomicInteger();
        volatile CountDownLatch gate;

        CountingProbe(String name) {
            this.name = name;
        }

        @Override
        public String name() {
            return name;
        }

        @Override
        public Result check() {
            calls.incrementAndGet();
            if (gate != null) {
                try {
                    gate.await();
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
            }
            return Result.up(1);
        }
    }

    @Test
    void resultIsCachedForTtl() {
        FakeClock clock = new FakeClock();
        DependencyProbeCache cache = new DependencyProbeCache(clock, 5000, 2000);
        CountingProbe probe = new CountingProbe("postgres");

        cache.getAll(List.of(probe));
        clock.advance(4000);
        cache.getAll(List.of(probe));
        clock.advance(2000);
        cache.getAll(List.of(probe));

        assertEquals(2, probe.calls.get());
    }

    @Test
    void peekNeverStartsAProbe() {
        DependencyProbeCache cache = new DependencyProbeCache(new FakeClock(), 5000, 2000);
        CountingProbe probe = new CountingProbe("postgres");

        assertTrue(cache.peek("postgres").isEmpty());
        cache.getAll(List.of(probe));
        assertTrue(cache.peek("postgres").orElseThrow().up());
        assertEquals(1, probe.calls.get());
    }

    @Test
    void concurrentCallersShareOneRun() throws Exception {
        DependencyProbeCache cache = new DependencyProbeCache(new FakeClock(), 5000, 5000);
        CountingProbe probe = new CountingProbe("postgres");
        probe.gate = new CountDownLatch(1);
        ExecutorService callers = Executors.newFixedThreadPool(4);
        try {
            List<Future<Map<String, DependencyProbe.Result>>> futures = List.of(
                    callers.submit(() -> cache.getAll(List.of(probe))),
                    callers.submit(() -> cache.getAll(List.of(probe))),
                    callers.submit(() -> cache.getAll(List.of(probe))),
                    callers.submit(() -> cache.getAll(List.of(probe))));
            Thread.sleep(300);
            probe.gate.countDown();
            for (Future<Map<String, DependencyProbe.Result>> future : futures) {
                assertTrue(future.get(5, TimeUnit.SECONDS).get("postgres").up());
            }
        } finally {
            callers.shutdownNow();
        }
        assertEquals(1, probe.calls.get());
    }

    @Test
    void slowProbeIsReportedAsTimeout() {
        DependencyProbeCache cache = new DependencyProbeCache(new FakeClock(), 5000, 200);
        CountingProbe probe = new CountingProbe("keycloak");
        probe.gate = new CountDownLatch(1);

        long start = System.nanoTime();
        DependencyProbe.Result result = cache.getAll(List.of(probe)).get("keycloak");
        long ms = (System.nanoTime() - start) / 1_000_000;

        assertFalse(result.up());
        assertEquals("timeout", result.detail());
        assertTrue(ms < 1500, "took " + ms);
    }

    @Test
    void saturatedExecutorKeepsPreviousValueAsStale() throws Exception {
        FakeClock clock = new FakeClock();
        DependencyProbeCache cache = new DependencyProbeCache(clock, 5000, 1500);
        CountingProbe fresh = new CountingProbe("postgres");
        cache.getAll(List.of(fresh));
        clock.advance(6000);

        CountDownLatch gate = new CountDownLatch(1);
        List<DependencyProbe> blockers = List.of(blocking("a", gate), blocking("b", gate), blocking("c", gate));
        ExecutorService other = Executors.newSingleThreadExecutor();
        try {
            Future<?> busy = other.submit(() -> cache.getAll(blockers));
            Thread.sleep(300);
            DependencyProbe.Result result = cache.getAll(List.of(fresh)).get("postgres");
            assertEquals("stale", result.detail());
            DependencyProbe.Result unknown = cache.getAll(List.of(new CountingProbe("opensearch"))).get("opensearch");
            assertFalse(unknown.up());
            gate.countDown();
            busy.get(5, TimeUnit.SECONDS);
        } finally {
            gate.countDown();
            other.shutdownNow();
        }
    }

    private static DependencyProbe blocking(String name, CountDownLatch gate) {
        CountingProbe probe = new CountingProbe(name);
        probe.gate = gate;
        return probe;
    }
}
