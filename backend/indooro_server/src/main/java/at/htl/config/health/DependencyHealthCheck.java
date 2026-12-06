package at.htl.config.health;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.inject.Instance;
import jakarta.inject.Inject;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.eclipse.microprofile.health.HealthCheck;
import org.eclipse.microprofile.health.HealthCheckResponse;
import org.eclipse.microprofile.health.HealthCheckResponseBuilder;
import io.smallrye.health.api.HealthGroup;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * Health group {@code dependencies} at /q/health/group/dependencies (admin only). Neither liveness nor readiness:
 * a dependency outage must not take the pod out of the service. The response holds only names, UP/DOWN, latency
 * and a fixed detail code; OpenAI is reported as configured or not-configured and is never called.
 */
@HealthGroup("dependencies")
@ApplicationScoped
public class DependencyHealthCheck implements HealthCheck {

    @Inject
    Instance<DependencyProbe> probes;

    @Inject
    DependencyProbeCache cache;

    @ConfigProperty(name = "openai.upsell.enabled", defaultValue = "false")
    boolean openAiEnabled;

    @ConfigProperty(name = "openai.api-key")
    Optional<String> openAiApiKey;

    @Override
    public HealthCheckResponse call() {
        List<DependencyProbe> list = new ArrayList<>();
        probes.forEach(list::add);
        list.sort(java.util.Comparator.comparing(DependencyProbe::name));
        Map<String, DependencyProbe.Result> results = cache.getAll(list);

        HealthCheckResponseBuilder builder = HealthCheckResponse.named("dependencies");
        boolean allUp = true;
        for (DependencyProbe probe : list) {
            DependencyProbe.Result result = results.get(probe.name());
            allUp &= result.up();
            builder.withData(probe.name(), result.up() ? "UP" : "DOWN");
            builder.withData(probe.name() + ".latencyMs", result.latencyMs());
            builder.withData(probe.name() + ".detail", result.detail());
        }
        boolean configured = openAiEnabled && openAiApiKey.map(key -> !key.isBlank()).orElse(false);
        builder.withData("openai", configured ? "configured" : "not-configured");
        return builder.status(allUp).build();
    }
}
