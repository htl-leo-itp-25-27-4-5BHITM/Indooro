package at.htl.indooro.mcp;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.stream.Collectors;

/**
 * Access token of the one configured staff user (direct grant, local realm only). Renews with the refresh token and
 * falls back to a new login.
 */
public class TokenProvider {

    private static final long RENEW_BEFORE_SECONDS = 30;

    private final Settings settings;
    private final Clock clock;
    private final Http http = new Http();
    private final ObjectMapper mapper = new ObjectMapper();

    private String accessToken;
    private String refreshToken;
    private Instant expiresAt = Instant.MIN;

    public TokenProvider(Settings settings, Clock clock) {
        this.settings = settings;
        this.clock = clock;
    }

    public synchronized String accessToken() {
        if (accessToken != null && clock.instant().isBefore(expiresAt)) {
            return accessToken;
        }
        if (refreshToken != null) {
            Map<String, String> form = new LinkedHashMap<>();
            form.put("grant_type", "refresh_token");
            form.put("refresh_token", refreshToken);
            refreshToken = null;
            try {
                return request(form);
            } catch (BackendException expired) {
                // Session ended on the server: log in again below.
            }
        }
        Map<String, String> form = new LinkedHashMap<>();
        form.put("grant_type", "password");
        form.put("username", settings.username());
        form.put("password", settings.password());
        return request(form);
    }

    /** Forces a new token on the next call, for example after the backend answered 401. */
    public synchronized void invalidate() {
        accessToken = null;
    }

    private String request(Map<String, String> form) {
        form.put("client_id", settings.clientId());
        form.put("client_secret", settings.clientSecret());
        String body = form.entrySet().stream()
                .map(e -> encode(e.getKey()) + "=" + encode(e.getValue()))
                .collect(Collectors.joining("&"));
        URI uri = URI.create(settings.keycloakUrl() + "/realms/" + encode(settings.realm())
                + "/protocol/openid-connect/token");
        HttpRequest request = HttpRequest.newBuilder(uri)
                .timeout(Http.TIMEOUT)
                .header("Content-Type", "application/x-www-form-urlencoded")
                .POST(HttpRequest.BodyPublishers.ofString(body))
                .build();
        Instant sentAt = clock.instant();
        HttpResponse<String> response = http.send(request, "Keycloak");
        // The response body is never part of a message: an identity provider may echo request values.
        if (response.statusCode() != 200) {
            throw new BackendException(401, "Login of the configured staff user failed (Keycloak status "
                    + response.statusCode() + ").");
        }
        try {
            JsonNode json = mapper.readTree(response.body());
            String token = json.path("access_token").asText(null);
            if (token == null) {
                throw new BackendException(401, "Keycloak returned no access token.");
            }
            accessToken = token;
            refreshToken = json.path("refresh_token").asText(null);
            expiresAt = sentAt.plusSeconds(json.path("expires_in").asLong(60) - RENEW_BEFORE_SECONDS);
            return token;
        } catch (JsonProcessingException exception) {
            throw new BackendException(401, "Keycloak returned an unreadable answer.");
        }
    }

    private static String encode(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8);
    }
}
