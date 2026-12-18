package at.htl.indooro.mcp;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.JsonNodeFactory;
import com.fasterxml.jackson.databind.node.ObjectNode;

import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.regex.Pattern;

/**
 * Gated preparation (design D6). Turns layout code corrections into an import session of the backend. The session
 * holds a validated plan; nothing is applied and no product changes. Applying stays in the admin panel.
 *
 * <p><b>Side effect on the backend:</b> the backend keeps at most 3 open import sessions per store and discards the
 * oldest open one when a new one is created. A call can therefore evict an open session that a person was about to
 * review. To limit this, one adapter start prepares at most {@link Settings#prepareLimit()} sessions (default 1,
 * maximum 3, {@code INDOORO_MCP_PREPARE_LIMIT}); further calls fail with a tool error. The tool also fails closed when
 * {@link Settings#allowPrepare()} is off, in addition to {@link WriteGate}.
 */
public class PrepareTools {

    static final int MAX_CORRECTIONS = 50;
    private static final Pattern LAYOUT_CODE = Pattern.compile("[0-9A-Za-z/_.-]{1,40}");
    private static final Pattern UUID_PATTERN =
            Pattern.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

    /** One wanted change: this product gets this layout code. */
    public record Correction(int productId, String layoutCode) {
    }

    private final BackendClient backend;
    private final Settings settings;
    private final AtomicInteger prepared = new AtomicInteger();
    private final JsonNodeFactory json = JsonNodeFactory.instance;

    private final WriteLog log;

    public PrepareTools(BackendClient backend, Settings settings) {
        this(backend, settings, WriteLog.system());
    }

    public PrepareTools(BackendClient backend, Settings settings, WriteLog log) {
        this.backend = backend;
        this.settings = settings;
        this.log = log;
    }

    public ToolResult prepareProductImport(String store, List<Correction> corrections) {
        if (!settings.permits(Settings.PREPARE_TOOL)) {
            throw new BackendException(403, "Preparing imports is switched off (INDOORO_MCP_WRITE_LEVEL is off and "
                    + "INDOORO_MCP_ALLOW_PREPARE is not true).");
        }
        try {
            ToolResult result = prepare(store, corrections);
            log.line(Settings.PREPARE_TOOL, "execute", "store:" + result.data().path("storeId").asText()
                    + ",session:" + result.data().path("sessionId").asText(), "ok");
            return result;
        } catch (BackendException exception) {
            log.line(Settings.PREPARE_TOOL, "execute", "store:" + Text.limit(String.valueOf(store), 40).replaceAll("[^0-9A-Za-z_.:-]", "_"),
                    "error:" + exception.status());
            throw exception;
        }
    }

    private ToolResult prepare(String store, List<Correction> corrections) {
        if (corrections == null || corrections.isEmpty() || corrections.size() > MAX_CORRECTIONS) {
            throw new BackendException(400, "Give 1 to " + MAX_CORRECTIONS + " corrections (productId, layoutCode).");
        }
        UUID storeId = storeId(store);
        ArrayNode rows = json.arrayNode();
        Set<Integer> seen = new LinkedHashSet<>();
        int line = 1;
        for (Correction correction : corrections) {
            if (correction == null || correction.layoutCode() == null
                    || !LAYOUT_CODE.matcher(correction.layoutCode().strip()).matches()) {
                throw new BackendException(400, "Every correction needs a productId and a layoutCode such as "
                        + "540/1/1/1.");
            }
            if (!seen.add(correction.productId())) {
                throw new BackendException(400, "Product " + correction.productId() + " appears twice.");
            }
            // The backend plan compares whole rows, so name and price are taken from the current product.
            JsonNode product = backend.product(storeId, correction.productId());
            ObjectNode row = rows.addObject();
            row.put("line", ++line);
            row.put("id", Integer.toString(correction.productId()));
            row.put("name", product.path("name").asText());
            if (product.hasNonNull("price")) {
                row.set("price", product.get("price"));
            }
            row.put("layoutCode", correction.layoutCode().strip());
        }
        ObjectNode body = json.objectNode();
        body.put("fileName", "indooro-mcp-prepare");
        body.set("rows", rows);
        body.putObject("options").put("removeMissing", false).put("skipRejected", false);

        // Reserve before the call, give back if it fails: the backend discards the oldest open session of the store.
        if (prepared.incrementAndGet() > settings.prepareLimit()) {
            prepared.decrementAndGet();
            throw new BackendException(429, "Limit reached: this adapter start may prepare " + settings.prepareLimit()
                    + " import session(s) (INDOORO_MCP_PREPARE_LIMIT, maximum " + Settings.MAX_PREPARE_LIMIT
                    + "), because every new session can make the backend discard an older open one. Ask a person to "
                    + "review or discard the prepared session in the admin panel and restart the adapter.");
        }
        JsonNode session;
        try {
            session = backend.createImportSession(storeId, body);
        } catch (RuntimeException exception) {
            prepared.decrementAndGet();
            throw exception;
        }
        String sessionId = Text.code(session.path("id").asText());
        if (!UUID_PATTERN.matcher(sessionId).matches()) {
            throw new BackendException(0, "The backend returned an unexpected session id. Check the import sessions "
                    + "of the store in the admin panel.");
        }
        ObjectNode data = json.objectNode();
        data.put("storeId", storeId.toString());
        data.put("sessionId", sessionId);
        data.put("status", Text.code(session.path("status").asText()));
        ReadTools.numbers(session.path("summary"), data.putObject("summary"));
        ArrayNode planned = data.putArray("rows");
        for (JsonNode row : backend.importRows(storeId, sessionId, MAX_CORRECTIONS).path("items")) {
            if ("MISSING".equals(row.path("action").asText())) {
                continue; // products not named in the corrections; removeMissing is off, so they stay as they are
            }
            ObjectNode entry = planned.addObject();
            entry.put("productId", row.path("productId").asInt());
            entry.put("action", Text.code(row.path("action").asText()));
            if (row.hasNonNull("reasonCode")) {
                entry.put("reasonCode", Text.code(row.get("reasonCode").asText()));
                entry.put("reason", Text.limit(row.path("reasonText").asText(), 240));
            }
            entry.put("before", Text.code(row.path("before").path("layoutCode").asText(null)));
            entry.put("after", Text.code(row.path("payload").path("layoutCode").asText(null)));
        }
        data.put("untouchedProducts", session.path("summary").path("missing").asInt());
        data.put("applied", false);
        data.put("next", "A person reviews session " + sessionId + " in the admin panel (catalog import) and "
                + "applies it there. This tool never applies. When applying, do not tick \"remove missing products\": "
                + "products that are not part of this session would be removed. The backend keeps only 3 open "
                + "sessions per store and discards the oldest when a new one is created.");
        return new ToolResult("Import session " + sessionId + " prepared: " + session.path("summary").path("changed")
                .asInt() + " changed, " + session.path("summary").path("rejected").asInt() + " rejected. "
                + "Nothing was applied; no product changed.", data);
    }

    private UUID storeId(String store) {
        String value = store == null ? "" : store.strip();
        if (UUID_PATTERN.matcher(value).matches()) {
            return UUID.fromString(value);
        }
        for (JsonNode candidate : backend.stores(value, ReadTools.MAX_STORES).path("content")) {
            if (!value.isEmpty() && value.equalsIgnoreCase(candidate.path("storeCode").asText())) {
                return UUID.fromString(candidate.path("id").asText());
            }
        }
        throw new BackendException(404, "No store with this id or code is visible to the signed-in user "
                + "(see list_stores).");
    }
}
