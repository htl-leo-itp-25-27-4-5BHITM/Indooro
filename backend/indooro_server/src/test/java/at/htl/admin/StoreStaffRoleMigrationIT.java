package at.htl.admin;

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
import java.sql.SQLException;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

/**
 * Real PostgreSQL with Flyway: the constraints of user_access_assignments accept the two store staff roles with a
 * store only. Run by {@code mvn -B verify} (failsafe); skipped locally when PostgreSQL is unreachable.
 */
@RequiresPostgres
@QuarkusTest
@TestProfile(PostgresMigrateProfile.class)
class StoreStaffRoleMigrationIT {

    private static final UUID REGION = UUID.fromString("a9a9a9a9-0000-0000-0000-000000000001");
    private static final UUID STORE = UUID.fromString("a9a9a9a9-0000-0000-0000-000000000002");
    private static final String PREFIX = "staff-role-it-";

    @Inject DataSource dataSource;

    @BeforeEach
    void seed() throws Exception {
        clear();
        try (Connection connection = dataSource.getConnection(); var statement = connection.createStatement()) {
            statement.executeUpdate("INSERT INTO regions (id, code, name, status, created_at, updated_at) VALUES ('" + REGION + "', 'staff-role-it', 'Staff Role IT', 'ACTIVE', now(), now())");
            statement.executeUpdate("INSERT INTO stores (id, region_id, store_code, name, street, zip_code, city, country, status, created_at, updated_at) VALUES ('" + STORE + "', '" + REGION + "', 'staff-role-it', 'Staff Role IT', 'Testgasse 1', '4020', 'Linz', 'AT', 'ACTIVE', now(), now())");
        }
    }

    @AfterEach
    void clear() throws Exception {
        try (Connection connection = dataSource.getConnection(); var statement = connection.createStatement()) {
            statement.executeUpdate("DELETE FROM user_access_assignments WHERE keycloak_subject LIKE '" + PREFIX + "%'");
            statement.executeUpdate("DELETE FROM stores WHERE id = '" + STORE + "'");
            statement.executeUpdate("DELETE FROM regions WHERE id = '" + REGION + "'");
        }
    }

    private void insert(String subject, String role, UUID regionId, UUID storeId) throws SQLException {
        String sql = "INSERT INTO user_access_assignments (id, keycloak_subject, username, role, region_id, store_id, status, created_at, updated_at) VALUES ('"
                + UUID.randomUUID() + "', '" + PREFIX + subject + "', '" + subject + "', '" + role + "', "
                + (regionId == null ? "NULL" : "'" + regionId + "'") + ", " + (storeId == null ? "NULL" : "'" + storeId + "'")
                + ", 'ACTIVE', now(), now())";
        try (Connection connection = dataSource.getConnection(); var statement = connection.createStatement()) {
            statement.executeUpdate(sql);
        }
    }

    @Test
    void storeStaffRolesAcceptAStore() throws Exception {
        insert("viewer", "store-viewer", null, STORE);
        insert("editor", "store-editor", null, STORE);
        insert("manager", "store-manager", null, STORE);
        try (Connection connection = dataSource.getConnection(); var statement = connection.createStatement();
             var rows = statement.executeQuery("SELECT count(*) FROM user_access_assignments WHERE keycloak_subject LIKE '" + PREFIX + "%'")) {
            rows.next();
            assertEquals(3, rows.getInt(1));
        }
    }

    @Test
    void storeStaffRolesRejectMissingStoreOrARegion() {
        for (String role : new String[]{"store-viewer", "store-editor"}) {
            assertThrows(SQLException.class, () -> insert("no-store-" + role, role, null, null));
            assertThrows(SQLException.class, () -> insert("with-region-" + role, role, REGION, null));
        }
    }

    @Test
    void unknownRoleAndOldScopeRulesStillHold() throws Exception {
        assertThrows(SQLException.class, () -> insert("owner", "store-owner", null, STORE));
        assertThrows(SQLException.class, () -> insert("region-without-region", "region-manager", null, null));
        assertThrows(SQLException.class, () -> insert("admin-with-store", "admin", null, STORE));
        insert("region", "region-manager", REGION, null);
        insert("admin", "admin", null, null);
    }
}
