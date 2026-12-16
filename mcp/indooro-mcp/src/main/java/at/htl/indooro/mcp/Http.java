package at.htl.indooro.mcp;

import java.io.IOException;
import java.net.ProxySelector;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;

/** One HTTP client without proxy and without redirects, so that no request can leave the loopback interface. */
final class Http {

    static final Duration TIMEOUT = Duration.ofSeconds(60);

    private final HttpClient client = HttpClient.newBuilder()
            .connectTimeout(Duration.ofSeconds(5))
            .followRedirects(HttpClient.Redirect.NEVER)
            .proxy(HttpClient.Builder.NO_PROXY)
            .build();

    HttpResponse<String> send(HttpRequest request, String target) {
        try {
            return client.send(request, HttpResponse.BodyHandlers.ofString());
        } catch (IOException exception) {
            throw new BackendException(0, target + " is not reachable. Is the local stack running?");
        } catch (InterruptedException exception) {
            Thread.currentThread().interrupt();
            throw new BackendException(0, "The call to " + target + " was interrupted.");
        }
    }
}
