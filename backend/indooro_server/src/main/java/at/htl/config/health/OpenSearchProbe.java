package at.htl.config.health;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.opensearch.client.opensearch.OpenSearchClient;

@ApplicationScoped
public class OpenSearchProbe implements DependencyProbe {

    @Inject
    OpenSearchClient client;

    @Override
    public String name() {
        return "opensearch";
    }

    @Override
    public Result check() {
        long start = System.nanoTime();
        try {
            boolean up = client.ping().value();
            long ms = (System.nanoTime() - start) / 1_000_000;
            return up ? Result.up(ms) : Result.down(ms, DETAIL_UNREACHABLE);
        } catch (Exception failure) {
            return Result.down((System.nanoTime() - start) / 1_000_000, DETAIL_UNREACHABLE);
        }
    }
}
