package at.htl.config.health;

import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class DependencyGaugesTest {

    @Test
    void gaugeFollowsCachedResultAndNeverStartsAProbe() {
        AtomicInteger calls = new AtomicInteger();
        DependencyProbe probe = new DependencyProbe() {
            @Override
            public String name() {
                return "opensearch";
            }

            @Override
            public Result check() {
                calls.incrementAndGet();
                return Result.down(1, DETAIL_UNREACHABLE);
            }
        };
        SimpleMeterRegistry registry = new SimpleMeterRegistry();
        DependencyGauges gauges = new DependencyGauges();
        gauges.registry = registry;
        gauges.cache = new DependencyProbeCache();
        gauges.register("opensearch");

        assertTrue(Double.isNaN(registry.get("indooro.dependency.up").tag("dependency", "opensearch").gauge().value()));
        assertEquals(0, calls.get());

        gauges.cache.getAll(List.of(probe));
        assertEquals(0.0, registry.get("indooro.dependency.up").tag("dependency", "opensearch").gauge().value());
        registry.get("indooro.dependency.up").tag("dependency", "opensearch").gauge().value();
        assertEquals(1, calls.get());
    }
}
