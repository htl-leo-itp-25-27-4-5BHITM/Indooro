package at.htl.indooro.mcp;

import java.io.IOException;
import java.io.InputStream;
import java.net.ProxySelector;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;

/** One HTTP client without proxy and without redirects, so that no request can leave the loopback interface. */
final class Http {

    static final Duration TIMEOUT = Duration.ofSeconds(60);
    /** An answer larger than this is refused; a compromised or wrong server cannot fill the memory. */
    static final int MAX_BODY_BYTES = 8 * 1024 * 1024;

    /** Status and body of an answer; the body is never longer than {@link #MAX_BODY_BYTES}. */
    record Reply(int statusCode, String body, String location) {
    }

    private final HttpClient client = HttpClient.newBuilder()
            .connectTimeout(Duration.ofSeconds(5))
            .followRedirects(HttpClient.Redirect.NEVER)
            .proxy(HttpClient.Builder.NO_PROXY)
            .build();

    Reply send(HttpRequest request, String target) {
        try {
            HttpResponse<InputStream> response = client.send(request, HttpResponse.BodyHandlers.ofInputStream());
            try (InputStream in = response.body()) {
                byte[] bytes = in.readNBytes(MAX_BODY_BYTES + 1);
                if (bytes.length > MAX_BODY_BYTES) {
                    throw new BackendException(0, target + " sent an answer that is too large; it was not read.");
                }
                return new Reply(response.statusCode(), new String(bytes, StandardCharsets.UTF_8),
                        response.headers().firstValue("Location").orElse(null));
            }
        } catch (IOException exception) {
            throw new BackendException(0, target + " is not reachable. Is the local stack running?");
        } catch (InterruptedException exception) {
            Thread.currentThread().interrupt();
            throw new BackendException(0, "The call to " + target + " was interrupted.");
        }
    }
}
