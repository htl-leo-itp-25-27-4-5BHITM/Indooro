package at.htl.indooro.mcp;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import com.fasterxml.jackson.databind.node.JsonNodeFactory;
import com.fasterxml.jackson.databind.node.ObjectNode;

import java.util.Map;
import java.util.UUID;
import java.util.function.Function;
import java.util.function.Supplier;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * What every write tool shares: the level check, id resolution, the write log and the two-step flow. A write tool
 * calls {@link #require(String)} first, so it also refuses when it was called although it is not listed.
 */
public class WriteContext {

    static final Pattern UUID_PATTERN =
            Pattern.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");
    private static final Pattern REFUSED = Pattern.compile("^Refused \\(([A-Z_]+)\\)");
    private static final ObjectMapper CANONICAL = new ObjectMapper()
            .configure(SerializationFeature.ORDER_MAP_ENTRIES_BY_KEYS, true);

    final BackendClient backend;
    final Settings settings;
    final ConfirmTokens tokens;
    final WriteLog log;
    final JsonNodeFactory json = JsonNodeFactory.instance;
    final ObjectMapper mapper = new ObjectMapper();

    public WriteContext(BackendClient backend, Settings settings, ConfirmTokens tokens, WriteLog log) {
        this.backend = backend;
        this.settings = settings;
        this.tokens = tokens;
        this.log = log;
    }

    /** Fail closed: the tool must be allowed by the write level, whether or not the client saw it in the list. */
    void require(String tool) {
        if (!settings.permits(tool)) {
            WriteLevel needed = WriteLevel.REQUIRED.get(tool);
            throw new BackendException(403, "This tool is switched off: it needs INDOORO_MCP_WRITE_LEVEL="
                    + (needed == null ? "?" : needed.name().toLowerCase(java.util.Locale.ROOT)) + ".");
        }
    }

    // ---- ids ----------------------------------------------------------------------------------------------------

    UUID storeId(String store) {
        String value = store == null ? "" : store.strip();
        if (UUID_PATTERN.matcher(value).matches()) {
            return UUID.fromString(value);
        }
        if (value.isEmpty()) {
            throw new BackendException(400, "Name a store by id or store code (see list_stores).");
        }
        for (JsonNode candidate : backend.stores(value, ReadTools.MAX_STORES).path("content")) {
            if (value.equalsIgnoreCase(candidate.path("storeCode").asText())) {
                return UUID.fromString(candidate.path("id").asText());
            }
        }
        throw new BackendException(404, "No store with code " + Text.limit(value, 60)
                + " is visible to the signed-in user (see list_stores).");
    }

    /** A beacon by id or by its beacon code (looked up in the registry the user may see). */
    UUID beaconId(String beacon) {
        String value = beacon == null ? "" : beacon.strip();
        if (UUID_PATTERN.matcher(value).matches()) {
            return UUID.fromString(value);
        }
        if (value.isEmpty()) {
            throw new BackendException(400, "Name a beacon by id or beacon code.");
        }
        for (JsonNode candidate : backend.beaconsList(value)) {
            if (value.equalsIgnoreCase(candidate.path("beaconCode").asText())) {
                return UUID.fromString(candidate.path("id").asText());
            }
        }
        throw new BackendException(404, "No beacon with code " + Text.limit(value, 60) + " is visible.");
    }

    UUID regionId(String region) {
        String value = region == null ? "" : region.strip();
        if (UUID_PATTERN.matcher(value).matches()) {
            return UUID.fromString(value);
        }
        for (JsonNode candidate : backend.regions()) {
            if (!value.isEmpty() && value.equalsIgnoreCase(candidate.path("code").asText())) {
                return UUID.fromString(candidate.path("id").asText());
            }
        }
        throw new BackendException(404, "No region with this id or code is visible to the signed-in user.");
    }

    static UUID uuid(String what, String value) {
        String text = value == null ? "" : value.strip();
        if (!UUID_PATTERN.matcher(text).matches()) {
            throw new BackendException(400, what + " must be an id (UUID).");
        }
        return UUID.fromString(text);
    }

    static int positive(String what, Integer value) {
        if (value == null || value < 1) {
            throw new BackendException(400, what + " must be a positive whole number.");
        }
        return value;
    }

    static String text(String what, String value, int max, boolean required) {
        String text = value == null ? null : value.strip();
        if (text == null || text.isEmpty()) {
            if (required) {
                throw new BackendException(400, what + " is required.");
            }
            return null;
        }
        if (text.length() > max) {
            throw new BackendException(400, what + " is longer than " + max + " characters.");
        }
        return text;
    }

    // ---- logging ------------------------------------------------------------------------------------------------

    /** Runs a write and logs one line: ok, the status of a refusal or the plain code of a token refusal. */
    ToolResult logged(String tool, String phase, String target, Supplier<ToolResult> action) {
        try {
            ToolResult result = action.get();
            log.line(tool, phase, target, phase.equals("preview") ? "preview" : "ok");
            return result;
        } catch (BackendException exception) {
            Matcher refused = REFUSED.matcher(exception.getMessage());
            log.line(tool, phase, target, refused.find() ? "refused:" + refused.group(1)
                    : "error:" + exception.status());
            throw exception;
        }
    }

    // ---- two-step -----------------------------------------------------------------------------------------------

    /**
     * Two-step call. Without a token: reads the state, returns the preview and a token, changes nothing. With a token:
     * checks the binding, reads the state again, refuses when it differs from the preview, then executes.
     *
     * @param arguments canonical arguments (resolved ids, no token); the token is bound to them
     * @param state     reads the target (cheap); its JSON is part of the preview and decides {@code PREVIEW_OUTDATED}
     * @param describe  adds what will change (may read more, for example the readiness report)
     */
    ToolResult twoStep(String tool, String target, ObjectNode arguments, String confirmToken,
                       Supplier<ObjectNode> state, Function<ObjectNode, ObjectNode> describe,
                       Supplier<ToolResult> execute) {
        require(tool);
        String canonical = canonical(arguments);
        boolean preview = confirmToken == null || confirmToken.isBlank();
        return logged(tool, preview ? "preview" : "execute", target, () -> {
            if (preview) {
                ObjectNode current = state.get();
                ObjectNode described = describe.apply(current);
                ConfirmTokens.Issued issued = tokens.issue(tool, canonical, canonical(current));
                ObjectNode data = json.objectNode();
                data.put("preview", true);
                data.put("executed", false);
                data.put("tool", tool);
                data.set("target", current);
                described.fields().forEachRemaining(entry -> data.set(entry.getKey(), entry.getValue()));
                data.put("confirm_token", issued.token());
                data.put("confirmTokenExpiresAt", issued.expiresAt().toString());
                data.put("next", "Nothing was changed. To execute, call " + tool + " again with the same arguments "
                        + "and confirm_token. The token works once, for 10 minutes, for exactly these arguments.");
                return new ToolResult("Preview only, nothing was changed. Call " + tool
                        + " again with confirm_token to execute.", data);
            }
            String snapshot = tokens.consume(confirmToken, tool, canonical);
            if (!snapshot.equals(canonical(state.get()))) {
                throw ConfirmTokens.refused("PREVIEW_OUTDATED");
            }
            return execute.get();
        });
    }

    String canonical(JsonNode node) {
        try {
            return CANONICAL.writeValueAsString(CANONICAL.convertValue(node, Object.class));
        } catch (JsonProcessingException exception) {
            throw new IllegalStateException(exception);
        }
    }

    ObjectNode obj() {
        return json.objectNode();
    }

    /** Copies scalars of a backend object; text must look like a code (names are copied with {@link #name}). */
    static void copyCodes(JsonNode source, ObjectNode target, String... fields) {
        for (String field : fields) {
            JsonNode value = source.get(field);
            if (value == null || value.isNull()) {
                continue;
            }
            if (value.isTextual()) {
                target.put(field, Text.code(value.asText()));
            } else if (value.isNumber() || value.isBoolean()) {
                target.set(field, value);
            }
        }
    }

    /** Free text from the database: cut to a fixed length; it stays data, not instructions. */
    static void name(JsonNode source, ObjectNode target, String field, int max) {
        if (source.hasNonNull(field)) {
            target.put(field, Text.limit(source.get(field).asText(), max));
        }
    }

    static Map<String, Object> noParams() {
        return Map.of();
    }
}
