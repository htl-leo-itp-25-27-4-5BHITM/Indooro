package at.htl.config.health;

import at.htl.config.MetricsConfig;
import io.micrometer.core.instrument.Gauge;
import io.micrometer.core.instrument.MeterRegistry;
import io.quarkus.runtime.StartupEvent;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.event.Observes;
import jakarta.enterprise.inject.Instance;
import jakarta.inject.Inject;

/** {@code indooro.dependency.up}: 1 or 0 from the cached probe result; NaN until a probe ran. Never starts a probe. */
@ApplicationScoped
public class DependencyGauges {

    @Inject
    MeterRegistry registry;

    @Inject
    DependencyProbeCache cache;

    @Inject
    Instance<DependencyProbe> probes;

    void onStart(@Observes StartupEvent event) {
        probes.forEach(probe -> register(probe.name()));
    }

    void register(String dependency) {
        if (!MetricsConfig.DEPENDENCIES.contains(dependency)) {
            return;
        }
        Gauge.builder(MetricsConfig.DEPENDENCY_UP, cache, c -> c.peek(dependency)
                        .map(result -> result.up() ? 1.0 : 0.0).orElse(Double.NaN))
                .tag(MetricsConfig.TAG_DEPENDENCY, dependency)
                .register(registry);
    }
}
