package at.htl.db;

import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import at.htl.testsupport.RequiresPostgres;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Migration V23 (scope columns, backfill, append-only trigger) against a real PostgreSQL database. Runs in
 * {@code mvn verify} like the other PostgreSQL ITs ({@link RequiresPostgres}: skipped locally without a reachable
 * database, failure when {@code CI=true}). The connection comes from {@code DB_HOST}, {@code DB_PORT},
 * {@code DB_NAME}, {@code DB_USERNAME}, {@code DB_PASSWORD} (CI defaults) or is overridden with
 * {@code -Dit.jdbc.url/user/password}. The test creates and drops its own schema.
 */
@RequiresPostgres
class AuditLogGuardPostgresIT {

    private static final UUID REGION = UUID.fromString("a1000000-0000-0000-0000-000000000001");
    private static final UUID STORE_A = UUID.fromString("a2000000-0000-0000-0000-000000000001");
    private static final UUID STORE_B = UUID.fromString("a2000000-0000-0000-0000-000000000002");
    private static final UUID LAYOUT = UUID.fromString("a3000000-0000-0000-0000-000000000001");
    private static final UUID BEACON = UUID.fromString("a4000000-0000-0000-0000-000000000001");

    private String url;
    private String user;
    private String password;
    private String schema;
    private Connection connection;

    @BeforeEach
    void migrateToV21AndSeed() throws Exception {
        url = System.getProperty("it.jdbc.url", "jdbc:postgresql://" + env("DB_HOST", "localhost") + ":"
                + env("DB_PORT", "5432") + "/" + env("DB_NAME", "indooro"));
        user = System.getProperty("it.jdbc.user", env("DB_USERNAME", "indooro"));
        password = System.getProperty("it.jdbc.password", env("DB_PASSWORD", "test-only-not-a-secret"));
        schema = "audit_it_" + UUID.randomUUID().toString().replace("-", "").substring(0, 8);

        flyway("21").migrate();
        connection = DriverManager.getConnection(url, user, password);
        connection.setAutoCommit(true);
        try (Statement s = connection.createStatement()) {
            s.execute("SET search_path TO " + schema);
            s.executeUpdate("INSERT INTO regions (id, code, name, status, created_at, updated_at) VALUES ('" + REGION
                    + "', 'it-region', 'IT', 'ACTIVE', now(), now())");
            for (UUID store : List.of(STORE_A, STORE_B)) {
                s.executeUpdate("INSERT INTO stores (id, region_id, store_code, name, street, zip_code, city, country, status, created_at, updated_at) VALUES ('"
                        + store + "', '" + REGION + "', 'it-" + store.toString().substring(32) + "', 'IT', 'Gasse 1', '4020', 'Linz', 'AT', 'ACTIVE', now(), now())");
            }
            s.executeUpdate("INSERT INTO layout_versions (id, store_id, version_no, layout_json, status, created_at, updated_at) VALUES ('"
                    + LAYOUT + "', '" + STORE_A + "', 1, '{}'::jsonb, 'DRAFT', now(), now())");
        }
    }

    @AfterEach
    void dropSchema() throws Exception {
        if (connection != null) {
            connection.close();
        }
        if (url != null && schema != null) {
            try (Connection c = DriverManager.getConnection(url, user, password); Statement s = c.createStatement()) {
                s.execute("DROP SCHEMA IF EXISTS " + schema + " CASCADE");
            }
        }
    }

    private static String env(String name, String fallback) {
        String value = System.getenv(name);
        return value == null || value.isBlank() ? fallback : value;
    }

    private Flyway flyway(String target) {
        return Flyway.configure()
                .dataSource(url, user, password)
                .schemas(schema)
                .defaultSchema(schema)
                .locations("classpath:db/migration")
                .placeholders(Map.of("demoAccess", "false"))
                .target(target)
                .load();
    }

    private void audit(UUID id, String type, UUID entityId, String action, String before, String after) throws SQLException {
        try (Statement s = connection.createStatement()) {
            s.executeUpdate("INSERT INTO audit_logs (id, entity_type, entity_id, action, actor_role, actor_label, summary, before_json, after_json, created_at, updated_at) VALUES ('"
                    + id + "', '" + type + "', '" + entityId + "', '" + action + "', 'admin', 'erik', 'x', "
                    + (before == null ? "NULL" : "'" + before + "'::jsonb") + ", " + (after == null ? "NULL" : "'" + after + "'::jsonb")
                    + ", now(), now())");
        }
    }

    private UUID row(String type, UUID entityId, String action, String before, String after) throws SQLException {
        UUID id = UUID.randomUUID();
        audit(id, type, entityId, action, before, after);
        return id;
    }

    private String scope(UUID id) throws SQLException {
        try (Statement s = connection.createStatement();
             ResultSet r = s.executeQuery("SELECT store_id, region_id FROM audit_logs WHERE id = '" + id + "'")) {
            r.next();
            return r.getString(1) + "/" + r.getString(2);
        }
    }

    @Test
    void existingRowsGetTheirScopeAndOthersStayGlobal() throws Exception {
        UUID store = row("STORE", STORE_A, "UPDATE", null, null);
        UUID region = row("REGION", REGION, "CREATE", null, null);
        UUID layout = row("LAYOUT", LAYOUT, "ACTIVATE", null, null);
        UUID underlay = row("LAYOUT_UNDERLAY", STORE_A, "CREATE", null, null);
        UUID catalog = row("PRODUCT_CATALOG", STORE_B, "BULK_IMPORT", null, null);
        UUID assign = row("BEACON", BEACON, "ASSIGN", null, "{\"storeId\":\"" + STORE_B + "\"}");
        UUID release = row("BEACON", BEACON, "RELEASE", "{\"storeId\":\"" + STORE_A + "\"}", "{\"released\":true}");
        UUID badJson = row("BEACON", BEACON, "ASSIGN", null, "{\"storeId\":\"not-a-uuid\"}");
        UUID category = row("CATEGORY", UUID.randomUUID(), "CREATE", null, null);
        UUID product = row("PRODUCT", UUID.randomUUID(), "UPSERT", null, null);
        UUID access = row("USER_ACCESS", UUID.randomUUID(), "CREATE", null, "{\"storeId\":\"" + STORE_A + "\"}");
        UUID unknownStore = row("STORE", UUID.randomUUID(), "UPDATE", null, null);

        flyway("latest").migrate();

        assertEquals(STORE_A + "/" + REGION, scope(store));
        assertEquals("null/" + REGION, scope(region));
        assertEquals(STORE_A + "/" + REGION, scope(layout));
        assertEquals(STORE_A + "/" + REGION, scope(underlay));
        assertEquals(STORE_B + "/" + REGION, scope(catalog));
        assertEquals(STORE_B + "/" + REGION, scope(assign));
        assertEquals(STORE_A + "/" + REGION, scope(release));
        for (UUID global : List.of(badJson, category, product, access, unknownStore)) {
            assertEquals("null/null", scope(global));
        }
    }

    @Test
    void updateIsRejectedAndTheRowIsUnchanged() throws Exception {
        UUID id = row("STORE", STORE_A, "UPDATE", null, null);
        flyway("latest").migrate();

        SQLException error = assertThrows(SQLException.class, () -> exec("UPDATE audit_logs SET summary = 'changed' WHERE id = '" + id + "'"));
        assertTrue(error.getMessage().contains("audit_logs is append-only"), error.getMessage());
        assertEquals("x", value("summary", id));
    }

    @Test
    void deleteIsRejectedWithoutTheSwitchAndAllowedWithIt() throws Exception {
        UUID id = row("STORE", STORE_A, "UPDATE", null, null);
        flyway("latest").migrate();

        SQLException error = assertThrows(SQLException.class, () -> exec("DELETE FROM audit_logs WHERE id = '" + id + "'"));
        assertTrue(error.getMessage().contains("audit_logs is append-only"), error.getMessage());
        assertEquals("x", value("summary", id));

        connection.setAutoCommit(false);
        try (Statement s = connection.createStatement()) {
            s.execute("SET LOCAL indooro.audit_purge = 'on'");
            assertEquals(1, s.executeUpdate("DELETE FROM audit_logs WHERE id = '" + id + "'"));
        }
        connection.commit();
        connection.setAutoCommit(true);
        assertNull(value("summary", id));
    }

    @Test
    void purgeSwitchDoesNotAllowUpdateAndDoesNotLeakOutOfTheTransaction() throws Exception {
        UUID id = row("STORE", STORE_A, "UPDATE", null, null);
        flyway("latest").migrate();

        connection.setAutoCommit(false);
        try (Statement s = connection.createStatement()) {
            s.execute("SET LOCAL indooro.audit_purge = 'on'");
            assertThrows(SQLException.class, () -> s.executeUpdate("UPDATE audit_logs SET summary = 'c' WHERE id = '" + id + "'"));
        }
        connection.rollback();
        connection.setAutoCommit(true);
        assertThrows(SQLException.class, () -> exec("DELETE FROM audit_logs WHERE id = '" + id + "'"));
    }

    @Test
    void anonymiseSwitchAllowsActorAndContentChangesOnly() throws Exception {
        UUID id = row("USER_ACCESS", UUID.randomUUID(), "CREATE", "{\"email\":\"a@b.c\"}", "{\"email\":\"a@b.c\"}");
        flyway("latest").migrate();

        connection.setAutoCommit(false);
        try (Statement s = connection.createStatement()) {
            s.execute("SELECT set_config('indooro.audit_anonymise', 'on', true)");
            assertEquals(1, s.executeUpdate("UPDATE audit_logs SET actor_label = '[anonymisiert]', actor_subject = NULL, "
                    + "before_json = NULL, after_json = NULL, summary = action WHERE id = '" + id + "'"));
            // structure stays immutable even with the switch
            assertThrows(SQLException.class, () -> s.executeUpdate("UPDATE audit_logs SET action = 'OTHER' WHERE id = '" + id + "'"));
        }
        connection.rollback();
        connection.setAutoCommit(true);

        connection.setAutoCommit(false);
        try (Statement s = connection.createStatement()) {
            s.execute("SELECT set_config('indooro.audit_anonymise', 'on', true)");
            s.executeUpdate("UPDATE audit_logs SET actor_label = '[anonymisiert]' WHERE id = '" + id + "'");
        }
        connection.commit();
        connection.setAutoCommit(true);
        assertEquals("[anonymisiert]", value("actor_label", id));
        assertThrows(SQLException.class, () -> exec("UPDATE audit_logs SET actor_label = 'x' WHERE id = '" + id + "'"));
    }

    @Test
    void newRowsCanStillBeInsertedAndKeysetPagesAreStable() throws Exception {
        flyway("latest").migrate();
        List<UUID> ids = new ArrayList<>();
        try (Statement s = connection.createStatement()) {
            for (int i = 0; i < 7; i++) {
                UUID id = UUID.fromString("b0000000-0000-0000-0000-00000000000" + i);
                ids.add(id);
                // identical timestamps for pairs: the id breaks the tie
                s.executeUpdate("INSERT INTO audit_logs (id, entity_type, entity_id, action, summary, store_id, region_id, created_at, updated_at) VALUES ('"
                        + id + "', 'STORE', '" + STORE_A + "', 'UPDATE', 'n" + i + "', '" + STORE_A + "', '" + REGION + "', "
                        + "timestamptz '2026-12-06 10:00:00+00' + interval '" + (i / 2) + " minutes', now())");
            }
        }
        List<UUID> seen = new ArrayList<>();
        String cursorTime = null;
        UUID cursorId = null;
        while (true) {
            String sql = "SELECT id, created_at FROM audit_logs WHERE store_id = '" + STORE_A + "'"
                    + (cursorTime == null ? "" : " AND (created_at < '" + cursorTime + "' OR (created_at = '" + cursorTime + "' AND id < '" + cursorId + "'))")
                    + " ORDER BY created_at DESC, id DESC LIMIT 3";
            int count = 0;
            try (Statement s = connection.createStatement(); ResultSet r = s.executeQuery(sql)) {
                while (r.next()) {
                    seen.add(UUID.fromString(r.getString(1)));
                    cursorId = UUID.fromString(r.getString(1));
                    cursorTime = r.getString(2);
                    count++;
                }
            }
            if (count < 3) {
                break;
            }
        }
        List<UUID> expected = new ArrayList<>(ids);
        java.util.Collections.reverse(expected);
        assertEquals(expected, seen);
    }

    private void exec(String sql) throws SQLException {
        try (Statement s = connection.createStatement()) {
            s.executeUpdate(sql);
        }
    }

    private String value(String column, UUID id) throws SQLException {
        try (Statement s = connection.createStatement();
             ResultSet r = s.executeQuery("SELECT " + column + " FROM audit_logs WHERE id = '" + id + "'")) {
            return r.next() ? r.getString(1) : null;
        }
    }
}
