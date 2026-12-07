package at.htl.resource.admin;

import at.htl.testsupport.PostgresMigrateProfile;
import at.htl.testsupport.RequiresPostgres;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.TestProfile;
import io.quarkus.test.security.TestSecurity;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.junit.jupiter.api.Assertions.assertEquals;

/**
 * EP-49, scenario "Role in token differs from assignment" (EP-132). Nothing is mocked: the real
 * {@code AdminAccessService} looks the assignment up in PostgreSQL by the token subject and compares its role with the
 * realm roles of the token. The assignment says {@code store-viewer}, the token carries only {@code store-editor}.
 * The editor role passes the resource check, so the only guard left is the comparison in the service. Needs
 * PostgreSQL ({@code DB_HOST}, {@code DB_PORT}); skipped locally when unreachable, failure when {@code CI=true}.
 */
@RequiresPostgres
@QuarkusTest
@TestProfile(PostgresMigrateProfile.class)
class StoreStaffRoleTokenMismatchPostgresTest {

    private static final UUID REGION = UUID.fromString("a4900000-0000-4000-8000-0000000000a0");
    private static final UUID STORE = UUID.fromString("a4900000-0000-4000-8000-0000000000a1");
    private static final UUID ASSIGNMENT = UUID.fromString("a4900000-0000-4000-8000-0000000000a2");
    private static final String SUBJECT = "ep132-staff";
    private static final String LAYOUT_JSON = "{\"shopName\":\"Test\",\"gridSize\":{\"width\":10,\"height\":10},\"elements\":[]}";
    private static final String SAVE_BODY = "{\"layoutName\":\"Test\",\"changeNote\":\"Test\",\"activate\":false,\"layout\":" + LAYOUT_JSON + "}";

    @Inject EntityManager em;

    @BeforeEach
    @Transactional
    void seed() {
        wipe();
        em.createNativeQuery("insert into regions(id, code, name, status, created_at, updated_at) "
                + "values ('" + REGION + "', 'ep132', 'EP132', 'ACTIVE', now(), now())").executeUpdate();
        em.createNativeQuery("insert into stores(id, region_id, store_code, name, street, zip_code, city, country, status, created_at, updated_at) "
                + "values ('" + STORE + "', '" + REGION + "', 'ep132-store', 'ep132-store', 'Weg 1', '4020', 'Linz', 'AT', 'ACTIVE', now(), now())")
                .executeUpdate();
        em.createNativeQuery("insert into user_access_assignments(id, keycloak_subject, username, role, store_id, status, created_at, updated_at) "
                + "values ('" + ASSIGNMENT + "', '" + SUBJECT + "', 'ep132', 'store-viewer', '" + STORE + "', 'ACTIVE', now(), now())")
                .executeUpdate();
    }

    @AfterEach
    @Transactional
    void wipe() {
        // audit_logs is append-only (EP-48); deleting test rows needs the purge switch for this transaction.
        em.createNativeQuery("set local indooro.audit_purge = 'on'").executeUpdate();
        em.createNativeQuery("delete from audit_logs where actor_subject = '" + SUBJECT + "'").executeUpdate();
        em.createNativeQuery("delete from layout_versions where store_id = '" + STORE + "'").executeUpdate();
        em.createNativeQuery("delete from user_access_assignments where id = '" + ASSIGNMENT + "'").executeUpdate();
        em.createNativeQuery("delete from stores where id = '" + STORE + "'").executeUpdate();
        em.createNativeQuery("delete from regions where id = '" + REGION + "'").executeUpdate();
    }

    private long layoutVersions() {
        return ((Number) em.createNativeQuery("select count(*) from layout_versions where store_id = '" + STORE + "'")
                .getSingleResult()).longValue();
    }

    @Test
    @TestSecurity(user = SUBJECT, roles = "store-editor")
    void readIsForbiddenWhenTheTokenRoleDiffersFromTheAssignment() {
        given().get("/api/stores/" + STORE + "/layout/current").then().statusCode(403);
        given().get("/api/stores/" + STORE + "/layout/versions").then().statusCode(403);
    }

    @Test
    @TestSecurity(user = SUBJECT, roles = "store-editor")
    void writeIsForbiddenWhenTheTokenRoleDiffersFromTheAssignmentAndNothingIsStored() {
        given().contentType("application/json").body(SAVE_BODY).post("/api/stores/" + STORE + "/layout/versions")
                .then().statusCode(403);
        assertEquals(0L, layoutVersions(), "no layout version stored");
    }

    /** Control: with the matching realm role the same read works, so the 403 above comes from the mismatch. */
    @Test
    @TestSecurity(user = SUBJECT, roles = "store-viewer")
    void matchingViewerTokenReadsButStillCannotWrite() {
        given().get("/api/stores/" + STORE + "/layout/current").then().statusCode(200);
        given().contentType("application/json").body(SAVE_BODY).post("/api/stores/" + STORE + "/layout/versions")
                .then().statusCode(403);
        assertEquals(0L, layoutVersions());
    }
}
