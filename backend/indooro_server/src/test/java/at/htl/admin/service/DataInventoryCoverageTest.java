package at.htl.admin.service;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.TreeSet;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Stream;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Keeps docs/privacy/DATA_INVENTORY.md complete: every table of a Flyway migration and every registry property must
 * appear in the document, and the legal columns must stay marked for the team (TD-15).
 */
class DataInventoryCoverageTest {

    static final String MARKER = "TEAM-ENTSCHEIDUNG";
    private static final Pattern CREATE_TABLE =
            Pattern.compile("(?i)create\\s+table\\s+(?:if\\s+not\\s+exists\\s+)?([a-z_][a-z0-9_]*)");
    private static final List<String> FORBIDDEN = List.of("DSGVO-konform", "rechtskonform", "datenschutzkonform");

    private static Path repositoryRoot() {
        Path dir = Path.of("").toAbsolutePath();
        while (dir != null && !Files.isDirectory(dir.resolve("openspec"))) {
            dir = dir.getParent();
        }
        if (dir == null) {
            throw new IllegalStateException("Repository root (directory containing openspec/) not found");
        }
        return dir;
    }

    private static Path inventoryPath() {
        return repositoryRoot().resolve("docs/privacy/DATA_INVENTORY.md");
    }

    private static Path migrationDir() {
        return repositoryRoot().resolve("backend/indooro_server/src/main/resources/db/migration");
    }

    /** Names of tables created in {@code migrations} that the inventory text does not name as a backticked word. */
    static List<String> missingTables(Path migrations, Path inventory) throws IOException {
        if (!Files.isRegularFile(inventory)) {
            throw new AssertionError("Inventory missing, expected at " + inventory);
        }
        String text = Files.readString(inventory);
        TreeSet<String> tables = new TreeSet<>();
        try (Stream<Path> files = Files.list(migrations)) {
            for (Path file : files.filter(f -> f.toString().endsWith(".sql")).toList()) {
                Matcher m = CREATE_TABLE.matcher(Files.readString(file));
                while (m.find()) {
                    tables.add(m.group(1).toLowerCase());
                }
            }
        }
        List<String> missing = new ArrayList<>();
        for (String table : tables) {
            if (!text.contains("`" + table + "`")) {
                missing.add(table);
            }
        }
        return missing;
    }

    @Test
    void everyFlywayTableIsInTheInventory() throws IOException {
        List<String> missing = missingTables(migrationDir(), inventoryPath());
        assertTrue(missing.isEmpty(), "Tables missing in " + inventoryPath() + ": " + missing);
    }

    @Test
    void everyRegistryPropertyIsInTheInventory() throws IOException {
        String text = Files.readString(inventoryPath());
        for (String property : RetentionPolicy.defaults().properties()) {
            assertTrue(text.contains("`" + property + "`"), "Property missing in inventory: " + property);
        }
    }

    @Test
    void legalColumnsAreMarkedAndNoComplianceIsClaimed() throws IOException {
        String text = Files.readString(inventoryPath());
        int entries = 0;
        for (String line : text.split("\n")) {
            if (!line.startsWith("| `") && !isStoreRow(line)) {
                continue;
            }
            String[] cells = line.split("\\|", -1);
            // leading and trailing empty cell around 10 columns
            if (cells.length != 12) {
                continue;
            }
            entries++;
            assertEquals(MARKER, cells[9].trim(), "Rechtsgrundlage not marked: " + line);
            assertEquals(MARKER, cells[10].trim(), "Rechtstext not marked: " + line);
        }
        assertTrue(entries >= 20, "Expected at least the table entries, found " + entries);
        assertTrue(text.split(MARKER, -1).length - 1 >= entries * 2, "Marker count below two per entry");
        for (String word : FORBIDDEN) {
            assertFalse(text.contains(word), "Inventory must not claim compliance: " + word);
        }
    }

    private static boolean isStoreRow(String line) {
        return line.startsWith("| ") && line.split("\\|", -1).length == 12 && !line.startsWith("| Speicher")
                && !line.startsWith("|---");
    }

    @Test
    void newTableWithoutInventoryEntryIsReported(@TempDir Path tmp) throws IOException {
        Path migrations = Files.createDirectory(tmp.resolve("migration"));
        Files.writeString(migrations.resolve("V1__a.sql"), "CREATE TABLE audit_logs (id UUID);\nCREATE TABLE IF NOT EXISTS foo_events (id UUID);");
        Path inventory = tmp.resolve("DATA_INVENTORY.md");
        Files.writeString(inventory, "| `audit_logs` | x |");

        assertEquals(List.of("foo_events"), missingTables(migrations, inventory));
    }

    @Test
    void missingInventoryFailsWithItsPath(@TempDir Path tmp) throws IOException {
        Path migrations = Files.createDirectory(tmp.resolve("migration"));
        Path inventory = tmp.resolve("nope.md");
        AssertionError failure = org.junit.jupiter.api.Assertions.assertThrows(AssertionError.class,
                () -> missingTables(migrations, inventory));
        assertTrue(failure.getMessage().contains(inventory.toString()));
    }

    @Test
    void registryStepWithoutInventoryEntryIsDetectable() {
        String text = "| `indooro.retention.upsell-events-days` |";
        List<String> missing = RetentionPolicy.defaults().properties().stream()
                .filter(p -> !text.contains("`" + p + "`")).toList();
        assertTrue(missing.contains("indooro.retention.audit-actor-days"));
        assertFalse(missing.contains("indooro.retention.upsell-events-days"));
    }
}
