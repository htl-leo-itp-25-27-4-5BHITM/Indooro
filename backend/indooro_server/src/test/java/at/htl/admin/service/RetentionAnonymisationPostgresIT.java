package at.htl.admin.service;

import at.htl.testsupport.PostgresMigrateProfile;
import at.htl.testsupport.RequiresPostgres;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.TestProfile;
import jakarta.inject.Inject;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import javax.sql.DataSource;
import java.sql.Connection;
import java.sql.ResultSet;
import java.sql.Statement;
import java.time.Instant;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

/**
 * Integration test against PostgreSQL with Flyway enabled. Run by {@code mvn -B verify} (failsafe); needs PostgreSQL
 * ({@code DB_HOST}, {@code DB_PORT}), skipped locally when it is unreachable, failure when {@code CI=true}.
 */
@RequiresPostgres
@QuarkusTest
@TestProfile(PostgresMigrateProfile.class)
class RetentionAnonymisationPostgresIT {

    private static final Instant NOW = Instant.parse("2026-12-06T03:15:00Z");
    private static final UUID OLD_HUMAN = UUID.fromString("a0000000-0000-0000-0000-000000000001");
    private static final UUID OLD_USER_ACCESS = UUID.fromString("a0000000-0000-0000-0000-000000000002");
    private static final UUID OLD_SYSTEM = UUID.fromString("a0000000-0000-0000-0000-000000000003");
    private static final UUID RECENT_HUMAN = UUID.fromString("a0000000-0000-0000-0000-000000000004");
    private static final UUID DISABLED_OLD = UUID.fromString("b0000000-0000-0000-0000-000000000001");
    private static final UUID ACTIVE_OLD = UUID.fromString("b0000000-0000-0000-0000-000000000002");
    private static final UUID DISABLED_RECENT = UUID.fromString("b0000000-0000-0000-0000-000000000003");

    @Inject DataSource dataSource;
    @Inject DataRetentionService service;

    @BeforeEach
    void seed() throws Exception {
        clean();
        try (Connection c = dataSource.getConnection(); Statement s = c.createStatement()) {
            audit(s, OLD_HUMAN, "STORE", "UPDATE", "admin", "erik", "abc", 400, "geaendert", null, null);
            audit(s, OLD_USER_ACCESS, "USER_ACCESS", "DEACTIVATE", "admin", "erik", "abc", 400, "Zugang deaktiviert",
                    "{\"email\":\"x@example.org\"}", "{\"email\":\"x@example.org\",\"status\":\"DISABLED\"}");
            audit(s, OLD_SYSTEM, "STORE", "UPDATE", "SYSTEM", "scheduler", null, 400, "auto", null, null);
            audit(s, RECENT_HUMAN, "STORE", "UPDATE", "admin", "erik", "abc", 10, "geaendert", null, null);
            access(s, DISABLED_OLD, "sub-1", "marta", "x@example.org", "DISABLED", 120);
            access(s, ACTIVE_OLD, "sub-2", "paul", "p@example.org", "ACTIVE", 500);
            access(s, DISABLED_RECENT, "sub-3", "lena", "l@example.org", "DISABLED", 10);
        }
    }

    @AfterEach
    void clean() throws Exception {
        try (Connection c = dataSource.getConnection(); Statement s = c.createStatement()) {
            // audit_logs is append-only; deleting test rows needs the purge switch inside one transaction.
            c.setAutoCommit(false);
            s.execute("SET LOCAL indooro.audit_purge = 'on'");
            s.executeUpdate("DELETE FROM audit_logs WHERE id::text LIKE 'a0000000-%'");
            s.executeUpdate("DELETE FROM user_access_assignments WHERE id::text LIKE 'b0000000-%'");
            c.commit();
        }
    }

    @Test
    void oldHumanAuditEntryIsAnonymisedAndStructureKept() throws Exception {
        service.anonymiseAuditActors(NOW, 365);

        Row row = auditRow(OLD_HUMAN);
        assertEquals("anonymisiert", row.label);
        assertNull(row.subject);
        assertEquals("admin", row.role);
        assertEquals("UPDATE", row.action);
        assertEquals("geaendert", row.summary);
    }

    @Test
    void userAccessEntryLosesPersonalContent() throws Exception {
        service.anonymiseAuditActors(NOW, 365);

        Row row = auditRow(OLD_USER_ACCESS);
        assertNull(row.before);
        assertNull(row.after);
        assertEquals("DEACTIVATE", row.summary);
    }

    @Test
    void systemAndRecentRowsStay() throws Exception {
        service.anonymiseAuditActors(NOW, 365);

        Row system = auditRow(OLD_SYSTEM);
        assertEquals("scheduler", system.label);
        Row recent = auditRow(RECENT_HUMAN);
        assertEquals("erik", recent.label);
        assertEquals("abc", recent.subject);
    }

    @Test
    void auditStepIsIdempotent() throws Exception {
        long first = service.anonymiseAuditActors(NOW, 365);
        long second = service.anonymiseAuditActors(NOW, 365);

        // old human, old user access (actor statement + content statement); at least these rows changed
        assertEquals(true, first >= 3);
        assertEquals(0, second);
    }

    @Test
    void disabledAssignmentIsAnonymisedWithoutChangingScopeOrStatus() throws Exception {
        service.anonymiseDisabledAccess(NOW, 90);

        try (Connection c = dataSource.getConnection(); Statement s = c.createStatement();
             ResultSet r = s.executeQuery("SELECT username, email, keycloak_subject, role, status, store_id, region_id FROM user_access_assignments WHERE id = '" + DISABLED_OLD + "'")) {
            r.next();
            assertEquals("anonymisiert", r.getString(1));
            assertNull(r.getString(2));
            assertEquals("anon-" + DISABLED_OLD, r.getString(3));
            assertEquals("admin", r.getString(4));
            assertEquals("DISABLED", r.getString(5));
            assertNull(r.getString(6));
            assertNull(r.getString(7));
        }
    }

    @Test
    void activeAndRecentlyDisabledAssignmentsAreNeverTouched() throws Exception {
        service.anonymiseDisabledAccess(NOW, 90);

        assertEquals("paul", username(ACTIVE_OLD));
        assertEquals("lena", username(DISABLED_RECENT));
    }

    @Test
    void disabledAccessStepIsIdempotent() {
        assertEquals(1, service.anonymiseDisabledAccess(NOW, 90));
        assertEquals(0, service.anonymiseDisabledAccess(NOW, 90));
    }

    private record Row(String label, String subject, String role, String action, String summary, String before, String after) {
    }

    private Row auditRow(UUID id) throws Exception {
        try (Connection c = dataSource.getConnection(); Statement s = c.createStatement();
             ResultSet r = s.executeQuery("SELECT actor_label, actor_subject, actor_role, action, summary, before_json::text, after_json::text FROM audit_logs WHERE id = '" + id + "'")) {
            r.next();
            return new Row(r.getString(1), r.getString(2), r.getString(3), r.getString(4), r.getString(5), r.getString(6), r.getString(7));
        }
    }

    private String username(UUID id) throws Exception {
        try (Connection c = dataSource.getConnection(); Statement s = c.createStatement();
             ResultSet r = s.executeQuery("SELECT username FROM user_access_assignments WHERE id = '" + id + "'")) {
            r.next();
            return r.getString(1);
        }
    }

    private static void audit(Statement s, UUID id, String type, String action, String role, String label, String subject,
                              int daysAgo, String summary, String before, String after) throws Exception {
        s.executeUpdate("INSERT INTO audit_logs (id, entity_type, entity_id, action, actor_role, actor_label, actor_subject, summary, before_json, after_json, created_at, updated_at) VALUES ('"
                + id + "','" + type + "','" + UUID.randomUUID() + "','" + action + "','" + role + "','" + label + "',"
                + (subject == null ? "NULL" : "'" + subject + "'") + ",'" + summary + "',"
                + (before == null ? "NULL" : "'" + before + "'::jsonb") + "," + (after == null ? "NULL" : "'" + after + "'::jsonb")
                + ", now() - interval '" + daysAgo + " days', now() - interval '" + daysAgo + " days')");
    }

    private static void access(Statement s, UUID id, String subject, String name, String email, String status, int daysAgo) throws Exception {
        s.executeUpdate("INSERT INTO user_access_assignments (id, keycloak_subject, username, email, role, status, created_at, updated_at) VALUES ('"
                + id + "','" + subject + "','" + name + "','" + email + "','admin','" + status + "', now() - interval '"
                + daysAgo + " days', now() - interval '" + daysAgo + " days')");
    }
}
