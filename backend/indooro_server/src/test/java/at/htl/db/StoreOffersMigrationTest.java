package at.htl.db;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Flyway is off in tests, so the migration text is checked. */
class StoreOffersMigrationTest {

    private static String migration() throws IOException {
        try (InputStream in = StoreOffersMigrationTest.class.getClassLoader()
                .getResourceAsStream("db/migration/V26__store_offers.sql")) {
            assertTrue(in != null, "V26 migration missing");
            return new String(in.readAllBytes(), StandardCharsets.UTF_8);
        }
    }

    @Test
    void createsTableWithForeignKeyAndChecks() throws IOException {
        String sql = migration();
        assertTrue(sql.contains("CREATE TABLE store_offers"));
        assertTrue(sql.contains("REFERENCES stores (id)"));
        assertTrue(sql.contains("CHECK (offer_price > 0)"));
        assertTrue(sql.contains("CHECK (valid_to >= valid_from)"));
        assertTrue(sql.contains("offer_price          NUMERIC(10, 2)") || sql.contains("NUMERIC(10, 2)"));
        assertTrue(sql.contains("route_stop            BOOLEAN        NOT NULL DEFAULT FALSE"));
    }

    @Test
    void createsBothIndexes() throws IOException {
        String sql = migration();
        assertTrue(sql.contains("ON store_offers (store_id, valid_to)"));
        assertTrue(sql.contains("ON store_offers (store_id, product_id)"));
    }

    @Test
    void usesNoExtensionAndNoPlaceholders() throws IOException {
        String code = migration().lines().filter(l -> !l.stripLeading().startsWith("--")).reduce("", (a, b) -> a + b + "\n");
        assertFalse(code.contains("btree_gist"));
        assertFalse(code.toUpperCase().contains("EXCLUDE"));
        assertFalse(code.contains("${"));
        assertFalse(code.toUpperCase().contains("DROP "));
    }
}
