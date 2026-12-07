package at.htl.admin.repository;

import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.AdminRole;
import at.htl.admin.service.CurrentAdminUser;
import at.htl.testsupport.PostgresMigrateProfile;
import at.htl.testsupport.RequiresPostgres;
import io.quarkus.test.InjectMock;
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
import static org.hamcrest.Matchers.containsString;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.Mockito.when;

/**
 * EP-20, scenario "Version of another store": store scoping of restore lives in the query of
 * {@link LayoutVersionRepository#findByStoreAndId}, so it is tested against a real PostgreSQL (the service test
 * mocks the repository). Two stores, one version of store B, restored through the path of store A. Needs
 * PostgreSQL ({@code DB_HOST}, {@code DB_PORT}); skipped locally when unreachable, failure when {@code CI=true}.
 */
@RequiresPostgres
@QuarkusTest
@TestProfile(PostgresMigrateProfile.class)
class LayoutVersionStoreScopePostgresTest {

    private static final UUID REGION = UUID.fromString("a2000000-0000-4000-8000-0000000000a0");
    private static final UUID STORE_A = UUID.fromString("a2000000-0000-4000-8000-0000000000a1");
    private static final UUID STORE_B = UUID.fromString("a2000000-0000-4000-8000-0000000000b1");
    private static final UUID VERSION_A = UUID.fromString("a2000000-0000-4000-8000-0000000000a2");
    private static final UUID VERSION_B = UUID.fromString("a2000000-0000-4000-8000-0000000000b2");
    private static final String DOC = "{\"shopName\":\"Testmarkt\",\"gridSize\":{\"width\":40,\"height\":60},"
            + "\"elements\":[{\"id\":1,\"type\":\"shelf\",\"x\":1,\"y\":2,\"width\":3,\"height\":4}],\"exportDate\":\"2026-10-11\"}";

    @Inject EntityManager em;
    @InjectMock AdminAccessService access;

    @BeforeEach
    @Transactional
    void seed() {
        when(access.currentUser()).thenReturn(new CurrentAdminUser("ep20-scope-test", "test", null, AdminRole.ADMIN, null));
        wipe();
        em.createNativeQuery("insert into regions(id, code, name, status, created_at, updated_at) "
                + "values ('" + REGION + "', 'ep20-scope', 'EP20 Scope', 'ACTIVE', now(), now())").executeUpdate();
        store(STORE_A, "ep20-store-a");
        store(STORE_B, "ep20-store-b");
        version(VERSION_A, STORE_A);
        version(VERSION_B, STORE_B);
    }

    @AfterEach
    @Transactional
    void wipe() {
        // audit_logs is append-only (EP-48); deleting test rows needs the purge switch for this transaction.
        em.createNativeQuery("set local indooro.audit_purge = 'on'").executeUpdate();
        em.createNativeQuery("delete from audit_logs where actor_subject = 'ep20-scope-test'").executeUpdate();
        em.createNativeQuery("delete from layout_versions where store_id in ('" + STORE_A + "','" + STORE_B + "')").executeUpdate();
        em.createNativeQuery("delete from stores where id in ('" + STORE_A + "','" + STORE_B + "')").executeUpdate();
        em.createNativeQuery("delete from regions where id = '" + REGION + "'").executeUpdate();
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void restoreOfAVersionOfAnotherStoreIsNotFoundAndChangesNothing() {
        String before = snapshot();
        assertEquals(1L, versions(STORE_A));
        assertEquals(1L, versions(STORE_B));

        given().contentType("application/json").body("{}")
                .post("/api/stores/" + STORE_A + "/layout/versions/" + VERSION_B + "/restore")
                .then().statusCode(404).body(containsString("Layout-Version nicht gefunden"));

        assertEquals(1L, versions(STORE_A), "no version created for the store in the path");
        assertEquals(1L, versions(STORE_B), "no version created for the store that owns the version");
        assertEquals(before, snapshot(), "no layout version row changed");
        assertEquals(0L, ((Number) em.createNativeQuery("select count(*) from audit_logs where actor_subject = 'ep20-scope-test'")
                .getSingleResult()).longValue(), "nothing audited");
    }

    /** Control: the same version restored through the path of its own store works, so the 404 above is the scope. */
    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void restoreOfAVersionThroughItsOwnStoreCreatesADraftOnlyThere() {
        given().contentType("application/json").body("{}")
                .post("/api/stores/" + STORE_B + "/layout/versions/" + VERSION_B + "/restore")
                .then().statusCode(201);
        assertEquals(2L, versions(STORE_B));
        assertEquals(1L, versions(STORE_A));
    }

    private long versions(UUID storeId) {
        return ((Number) em.createNativeQuery("select count(*) from layout_versions where store_id = '" + storeId + "'")
                .getSingleResult()).longValue();
    }

    private String snapshot() {
        return em.createNativeQuery("select string_agg(id || '|' || store_id || '|' || version_no || '|' || status || '|'"
                        + " || cast(layout_json as text) || '|' || updated_at, ';' order by id) from layout_versions "
                        + "where store_id in ('" + STORE_A + "','" + STORE_B + "')")
                .getSingleResult().toString();
    }

    private void store(UUID id, String code) {
        em.createNativeQuery("insert into stores(id, region_id, store_code, name, street, zip_code, city, country, status, created_at, updated_at) "
                + "values ('" + id + "', '" + REGION + "', '" + code + "', '" + code + "', 'Weg 1', '4020', 'Linz', 'AT', 'ACTIVE', now(), now())")
                .executeUpdate();
    }

    private void version(UUID id, UUID storeId) {
        em.createNativeQuery("insert into layout_versions(id, store_id, version_no, layout_name, layout_json, status, created_at, updated_at) "
                + "values ('" + id + "', '" + storeId + "', 1, 'Testmarkt', cast(:doc as jsonb), 'ARCHIVED', now(), now())")
                .setParameter("doc", DOC).executeUpdate();
    }
}
