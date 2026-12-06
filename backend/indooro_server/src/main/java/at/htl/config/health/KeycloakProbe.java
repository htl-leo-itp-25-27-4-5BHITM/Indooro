package at.htl.config.health;

import jakarta.annotation.PostConstruct;
import jakarta.enterprise.context.ApplicationScoped;
import org.eclipse.microprofile.config.inject.ConfigProperty;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.http.HttpTimeoutException;
import java.time.Duration;

/** Fetches the OIDC discovery document of the configured realm. The URL is never part of the result. */
@ApplicationScoped
public class KeycloakProbe implements DependencyProbe {

    private static final Duration TIMEOUT = Duration.ofSeconds(2);

    @ConfigProperty(name = "quarkus.oidc.auth-server-url", defaultValue = "")
    String authServerUrl;

    @ConfigProperty(name = "quarkus.oidc.enabled", defaultValue = "true")
    boolean oidcEnabled;

    private HttpClient httpClient;

    @PostConstruct
    void init() {
        httpClient = HttpClient.newBuilder().connectTimeout(TIMEOUT).build();
    }

    @Override
    public String name() {
        return "keycloak";
    }

    @Override
    public Result check() {
        if (!oidcEnabled || authServerUrl == null || authServerUrl.isBlank()) {
            return Result.disabled();
        }
        long start = System.nanoTime();
        try {
            String base = authServerUrl.endsWith("/") ? authServerUrl.substring(0, authServerUrl.length() - 1) : authServerUrl;
            HttpRequest request = HttpRequest.newBuilder()
                    .uri(URI.create(base + "/.well-known/openid-configuration"))
                    .timeout(TIMEOUT)
                    .GET()
                    .build();
            HttpResponse<Void> response = httpClient.send(request, HttpResponse.BodyHandlers.discarding());
            long ms = (System.nanoTime() - start) / 1_000_000;
            int status = response.statusCode();
            return status >= 200 && status < 300 ? Result.up(ms) : Result.down(ms, DETAIL_HTTP_STATUS);
        } catch (HttpTimeoutException timeout) {
            return Result.down((System.nanoTime() - start) / 1_000_000, DETAIL_TIMEOUT);
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            return Result.down((System.nanoTime() - start) / 1_000_000, DETAIL_UNREACHABLE);
        } catch (IOException | RuntimeException failure) {
            return Result.down((System.nanoTime() - start) / 1_000_000, DETAIL_UNREACHABLE);
        }
    }
}
