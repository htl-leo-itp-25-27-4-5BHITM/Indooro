package at.htl.indooro.mcp;

import org.junit.jupiter.api.Test;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Which tools exist at which write level. The MCP filter {@link WriteGate} only calls {@link Settings#permits}. */
class WriteLevelTest {

    static final List<String> EDIT = List.of("create_store", "update_store", "upsert_product", "prepare_product_import",
            "apply_product_import", "discard_product_import", "create_beacon", "update_beacon", "assign_beacon",
            "release_beacon", "get_layout", "save_layout_version", "create_category", "update_category",
            "create_offer", "update_offer");
    static final List<String> FULL_ONLY = List.of("release_store", "withdraw_store", "archive_store",
            "activate_layout_version", "restore_layout_version", "delete_product", "archive_beacon",
            "rollback_product_import", "withdraw_offer");

    private static Settings settings(Map<String, String> extra) {
        Map<String, String> env = new HashMap<>(Map.of("INDOORO_MCP_CLIENT_SECRET", "s", "INDOORO_MCP_USERNAME", "u",
                "INDOORO_MCP_PASSWORD", "p"));
        env.putAll(extra);
        return Settings.from(env);
    }

    @Test
    void theTableHasExactlyTheAgreedTools() {
        assertEquals(EDIT.size() + FULL_ONLY.size(), WriteLevel.REQUIRED.size());
        EDIT.forEach(tool -> assertEquals(WriteLevel.EDIT, WriteLevel.REQUIRED.get(tool), tool));
        FULL_ONLY.forEach(tool -> assertEquals(WriteLevel.FULL, WriteLevel.REQUIRED.get(tool), tool));
    }

    @Test
    void defaultIsOffAndListsNoWriteTool() {
        Settings settings = settings(Map.of());
        assertEquals(WriteLevel.OFF, settings.writeLevel());
        WriteLevel.REQUIRED.keySet().forEach(tool -> assertFalse(settings.permits(tool), tool));
        assertTrue(settings.permits("list_stores"));
        assertTrue(settings.permits("check_store_readiness"));
    }

    @Test
    void editListsEditToolsOnly() {
        Settings settings = settings(Map.of("INDOORO_MCP_WRITE_LEVEL", "edit"));
        EDIT.forEach(tool -> assertTrue(settings.permits(tool), tool));
        FULL_ONLY.forEach(tool -> assertFalse(settings.permits(tool), tool));
    }

    @Test
    void fullListsEverythingAndIgnoresCase() {
        Settings settings = settings(Map.of("INDOORO_MCP_WRITE_LEVEL", " FULL "));
        WriteLevel.REQUIRED.keySet().forEach(tool -> assertTrue(settings.permits(tool), tool));
    }

    @Test
    void oldPrepareSwitchEnablesOnlyPrepareWhenTheLevelIsOff() {
        Settings settings = settings(Map.of("INDOORO_MCP_ALLOW_PREPARE", "true"));
        assertTrue(settings.permits("prepare_product_import"));
        WriteLevel.REQUIRED.keySet().stream().filter(tool -> !tool.equals("prepare_product_import"))
                .forEach(tool -> assertFalse(settings.permits(tool), tool));
        // The switch does not widen a level, and the level does not need the switch.
        assertFalse(settings(Map.of("INDOORO_MCP_ALLOW_PREPARE", "true", "INDOORO_MCP_WRITE_LEVEL", "off"))
                .permits("create_store"));
        assertTrue(settings(Map.of("INDOORO_MCP_WRITE_LEVEL", "edit")).permits("prepare_product_import"));
    }

    @Test
    void anUnknownLevelStopsTheStartAndNamesTheVariable() {
        for (String bad : new String[] {"everything", "all", "write", "1", "ful"}) {
            IllegalStateException error = assertThrows(IllegalStateException.class,
                    () -> settings(Map.of("INDOORO_MCP_WRITE_LEVEL", bad)), bad);
            assertTrue(error.getMessage().contains("INDOORO_MCP_WRITE_LEVEL"), error.getMessage());
            assertFalse(error.getMessage().contains(bad + "'"));
        }
    }

    @Test
    void noToolForForbiddenAreasExists() {
        for (String tool : WriteLevel.REQUIRED.keySet()) {
            for (String word : new String[] {"sql", "file", "shell", "assignment", "role", "region", "index",
                    "retention", "log"}) {
                assertFalse(tool.contains(word), tool);
            }
        }
    }
}
