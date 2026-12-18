package at.htl.indooro.mcp;

import java.util.Locale;
import java.util.Map;

/**
 * How much of the admin the adapter may change ({@code INDOORO_MCP_WRITE_LEVEL}). Tools above the level are not
 * listed and refuse a direct call.
 */
public enum WriteLevel {
    OFF, EDIT, FULL;

    /** The level a write tool needs. Tools that are not in this table are read tools and always available. */
    static final Map<String, WriteLevel> REQUIRED = Map.ofEntries(
            Map.entry("create_store", EDIT), Map.entry("update_store", EDIT),
            Map.entry("upsert_product", EDIT),
            Map.entry("prepare_product_import", EDIT), Map.entry("apply_product_import", EDIT),
            Map.entry("discard_product_import", EDIT),
            Map.entry("create_beacon", EDIT), Map.entry("update_beacon", EDIT), Map.entry("assign_beacon", EDIT),
            Map.entry("release_beacon", EDIT),
            Map.entry("get_layout", EDIT), Map.entry("save_layout_version", EDIT),
            Map.entry("create_category", EDIT), Map.entry("update_category", EDIT),
            Map.entry("create_offer", EDIT), Map.entry("update_offer", EDIT),
            Map.entry("release_store", FULL), Map.entry("withdraw_store", FULL), Map.entry("archive_store", FULL),
            Map.entry("activate_layout_version", FULL), Map.entry("restore_layout_version", FULL),
            Map.entry("delete_product", FULL), Map.entry("archive_beacon", FULL),
            Map.entry("rollback_product_import", FULL), Map.entry("withdraw_offer", FULL));

    /** Missing or blank means {@link #OFF}; anything else than off, edit, full is an error (the start fails). */
    static WriteLevel parse(String raw) {
        if (raw == null || raw.isBlank()) {
            return OFF;
        }
        try {
            return valueOf(raw.strip().toUpperCase(Locale.ROOT));
        } catch (IllegalArgumentException exception) {
            throw new IllegalStateException("INDOORO_MCP_WRITE_LEVEL rejected: use off, edit or full.");
        }
    }

    boolean atLeast(WriteLevel other) {
        return ordinal() >= other.ordinal();
    }
}
