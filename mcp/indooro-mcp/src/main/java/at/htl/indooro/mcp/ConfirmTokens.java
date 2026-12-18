package at.htl.indooro.mcp;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.HashMap;
import java.util.HexFormat;
import java.util.Iterator;
import java.util.Map;

/**
 * One-time confirm tokens of the two-step tools. A token comes from a preview, is bound to the tool name and the
 * canonical arguments, is valid for {@link #TTL}, works once and lives in memory only. It is a binding to what was
 * previewed, not an authentication: the model receives the token itself.
 */
public class ConfirmTokens {

    static final Duration TTL = Duration.ofMinutes(10);
    static final int MAX_OUTSTANDING = 200;
    static final String UNKNOWN = "CONFIRM_TOKEN_UNKNOWN";
    static final String USED = "CONFIRM_TOKEN_USED";
    static final String EXPIRED = "CONFIRM_TOKEN_EXPIRED";
    static final String MISMATCH = "CONFIRM_TOKEN_MISMATCH";

    /** A token and the time it stops working. */
    public record Issued(String token, Instant expiresAt) {
    }

    private record Entry(String binding, String snapshot, Instant expiresAt, boolean used) {
    }

    private final Clock clock;
    private final SecureRandom random = new SecureRandom();
    private final Map<String, Entry> entries = new HashMap<>();

    public ConfirmTokens(Clock clock) {
        this.clock = clock;
    }

    /** @param canonicalArguments the resolved arguments in canonical form; @param snapshot what the preview showed */
    public synchronized Issued issue(String tool, String canonicalArguments, String snapshot) {
        Instant now = clock.instant();
        purge(now);
        byte[] bytes = new byte[16];
        random.nextBytes(bytes);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        Instant expiresAt = now.plus(TTL);
        entries.put(token, new Entry(binding(tool, canonicalArguments), snapshot, expiresAt, false));
        return new Issued(token, expiresAt);
    }

    /**
     * Uses the token. Returns the snapshot of the preview. A token for other arguments is burned too, so a changed
     * request needs a new preview.
     *
     * @throws BackendException with a plain code when the token is unknown, used, expired or bound to other arguments
     */
    public synchronized String consume(String token, String tool, String canonicalArguments) {
        Entry entry = token == null ? null : entries.get(token.strip());
        if (entry == null) {
            throw refused(UNKNOWN);
        }
        String key = token.strip();
        if (entry.used()) {
            throw refused(USED);
        }
        if (!clock.instant().isBefore(entry.expiresAt())) {
            throw refused(EXPIRED);
        }
        entries.put(key, new Entry(entry.binding(), entry.snapshot(), entry.expiresAt(), true));
        if (!entry.binding().equals(binding(tool, canonicalArguments))) {
            throw refused(MISMATCH);
        }
        return entry.snapshot();
    }

    /** Number of tokens that still work; for tests and diagnostics. */
    synchronized int outstanding() {
        Instant now = clock.instant();
        return (int) entries.values().stream().filter(e -> !e.used() && now.isBefore(e.expiresAt())).count();
    }

    private void purge(Instant now) {
        for (Iterator<Map.Entry<String, Entry>> it = entries.entrySet().iterator(); it.hasNext();) {
            if (!now.isBefore(it.next().getValue().expiresAt())) {
                it.remove();
            }
        }
        if (entries.size() >= MAX_OUTSTANDING) {
            entries.entrySet().stream().min(Map.Entry.comparingByValue(
                    java.util.Comparator.comparing(Entry::expiresAt))).map(Map.Entry::getKey).ifPresent(entries::remove);
        }
    }

    static BackendException refused(String code) {
        return new BackendException(409, "Refused (" + code + "): nothing was executed. Call the tool again without "
                + "confirm_token to get a new preview and token.");
    }

    private static String binding(String tool, String canonicalArguments) {
        try {
            byte[] hash = MessageDigest.getInstance("SHA-256")
                    .digest((tool + "\n" + canonicalArguments).getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(hash);
        } catch (NoSuchAlgorithmException exception) {
            throw new IllegalStateException(exception);
        }
    }
}
