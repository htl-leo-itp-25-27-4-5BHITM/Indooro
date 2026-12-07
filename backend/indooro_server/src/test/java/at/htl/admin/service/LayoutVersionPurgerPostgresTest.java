package at.htl.admin.service;

import at.htl.admin.dto.LayoutDtos;
import at.htl.admin.repository.LayoutVersionRepository;
import at.htl.testsupport.PostgresMigrateProfile;
import at.htl.testsupport.RequiresPostgres;
import io.quarkus.narayana.jta.QuarkusTransaction;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.TestProfile;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.security.TestSecurity;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.UUID;

import static io.restassured.RestAssured.given;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.Mockito.when;

/**
 * EP-90: purge of {@code layout_versions} per store against a real PostgreSQL (window function, foreign key from
 * {@code layout_publications}). Needs PostgreSQL ({@code DB_HOST}, {@code DB_PORT}); skipped locally when
 * unreachable, failure when {@code CI=true}.
 */
@RequiresPostgres
@QuarkusTest
@TestProfile(PostgresMigrateProfile.class)
class LayoutVersionPurgerPostgresTest {

    private static final UUID REGION = UUID.fromString("a9000000-0000-4000-8000-0000000000a0");
    private static final UUID STORE_A = UUID.fromString("a9000000-0000-4000-8000-0000000000a1");
    private static final UUID STORE_B = UUID.fromString("a9000000-0000-4000-8000-0000000000b1");
    private static final String DOC = "{\"shopName\":\"Testmarkt\",\"gridSize\":{\"width\":40,\"height\":60},\"elements\":[]}";

    @Inject EntityManager em;
    @Inject LayoutVersionPurger purger;
    @Inject LayoutVersionRetention retention;
    @Inject LayoutVersionRepository versions;
    @Inject StoreLayoutAdminService layouts;
    @InjectMock AdminAccessService access;

    @BeforeEach
    @Transactional
    void seed() {
        wipe();
        em.createNativeQuery("insert into regions(id, code, name, status, created_at, updated_at) "
                + "values ('" + REGION + "', 'ep90-purge', 'EP90 Purge', 'ACTIVE', now(), now())").executeUpdate();
        store(STORE_A, "ep90-store-a");
        store(STORE_B, "ep90-store-b");
    }

    @AfterEach
    @Transactional
    void wipe() {
        em.createNativeQuery("delete from layout_publications where store_id in ('" + STORE_A + "','" + STORE_B + "')").executeUpdate();
        em.createNativeQuery("delete from layout_versions where store_id in ('" + STORE_A + "','" + STORE_B + "')").executeUpdate();
        em.createNativeQuery("delete from stores where id in ('" + STORE_A + "','" + STORE_B + "')").executeUpdate();
        em.createNativeQuery("delete from regions where id = '" + REGION + "'").executeUpdate();
    }

    @Test
    void oldUnpublishedVersionsAreDeleted() {
        rows(STORE_A, 12, 12);

        assertEquals(7L, purge(STORE_A, 5));

        assertEquals(List.of(8, 9, 10, 11, 12), remaining(STORE_A));
    }

    @Test
    void activeVersionOutsideTheNewestNIsKept() {
        rows(STORE_A, 10, 2);

        purge(STORE_A, 3);

        assertEquals(List.of(2, 8, 9, 10), remaining(STORE_A));
    }

    @Test
    void publishedVersionIsKeptTogetherWithItsPublicationRow() {
        rows(STORE_A, 10, 10);
        publication(STORE_A, 3);

        purge(STORE_A, 2);

        assertEquals(List.of(3, 9, 10), remaining(STORE_A));
        assertEquals(1L, count("layout_publications", STORE_A));
        assertEquals(3, ((Number) em.createNativeQuery("select version_no from layout_publications where store_id = '"
                + STORE_A + "'").getSingleResult()).intValue());
    }

    @Test
    void freshRestoreCopyIsKept() {
        rows(STORE_A, 10, 9);
        QuarkusTransaction.requiringNew().run(() -> em.createNativeQuery(
                "update layout_versions set status = 'DRAFT', change_note = 'Wiederhergestellt aus Version 1' "
                + "where store_id = '" + STORE_A + "' and version_no = 10").executeUpdate());

        purge(STORE_A, 2);

        assertEquals(List.of(9, 10), remaining(STORE_A));
    }

    @Test
    void otherStoresAreNotTouched() {
        rows(STORE_A, 12, 12);
        rows(STORE_B, 3, 3);

        retention.purgeAll(5);

        assertEquals(List.of(8, 9, 10, 11, 12), remaining(STORE_A));
        assertEquals(List.of(1, 2, 3), remaining(STORE_B));
    }

    @Test
    void nextVersionNumberAfterAPurgeIsNotReused() {
        rows(STORE_A, 12, 12);
        purge(STORE_A, 5);

        int next = QuarkusTransaction.requiringNew().call(() -> versions.nextVersionNo(STORE_A));

        assertEquals(13, next);
    }

    @Test
    void saveAfterAPurgeTakesTheNumberAfterTheNewestAndNeverAPurgedOne() throws Exception {
        when(access.currentUser()).thenReturn(new CurrentAdminUser("ep141-test", "test", null, AdminRole.ADMIN, null));
        rows(STORE_A, 12, 12);
        purge(STORE_A, 5);
        assertEquals(List.of(8, 9, 10, 11, 12), remaining(STORE_A));

        LayoutDtos.StoreLayoutResponse saved = QuarkusTransaction.requiringNew()
                .call(() -> layouts.saveLayoutVersion(STORE_A, saveRequest()));

        assertEquals(13, saved.versionNo().intValue());
        assertEquals(List.of(8, 9, 10, 11, 12, 13), remaining(STORE_A));
    }

    @Test
    void restoreAfterAPurgeTakesTheNumberAfterTheNewestAndNeverAPurgedOne() {
        when(access.currentUser()).thenReturn(new CurrentAdminUser("ep141-test", "test", null, AdminRole.ADMIN, null));
        rows(STORE_A, 12, 12);
        UUID source = idOf(STORE_A, 10);
        purge(STORE_A, 5);

        LayoutDtos.StoreLayoutResponse restored = QuarkusTransaction.requiringNew()
                .call(() -> layouts.restoreLayoutVersion(STORE_A, source, null));

        assertEquals(13, restored.versionNo().intValue());
        assertEquals("Wiederhergestellt aus Version 10", em.createNativeQuery("select change_note from layout_versions where store_id = '"
                + STORE_A + "' and version_no = 13").getSingleResult());
        assertEquals(List.of(8, 9, 10, 11, 12, 13), remaining(STORE_A));
    }

    @Test
    void saveAndRestoreKeepCountingUpAcrossRepeatedPurges() throws Exception {
        when(access.currentUser()).thenReturn(new CurrentAdminUser("ep141-test", "test", null, AdminRole.ADMIN, null));
        rows(STORE_A, 12, 12);
        purge(STORE_A, 2);
        assertEquals(List.of(11, 12), remaining(STORE_A));

        int saved = QuarkusTransaction.requiringNew().call(() -> layouts.saveLayoutVersion(STORE_A, saveRequest())).versionNo();
        // Newest 2 are 12 and 13; 11 is purged, 12 is the active version and stays.
        purge(STORE_A, 1);
        UUID source = idOf(STORE_A, 12);
        int restored = QuarkusTransaction.requiringNew().call(() -> layouts.restoreLayoutVersion(STORE_A, source, null)).versionNo();
        purge(STORE_A, 1);
        int savedAgain = QuarkusTransaction.requiringNew().call(() -> layouts.saveLayoutVersion(STORE_A, saveRequest())).versionNo();

        assertEquals(13, saved);
        assertEquals(14, restored);
        assertEquals(15, savedAgain);
        assertEquals(List.of(12, 14, 15), remaining(STORE_A));
    }

    private static LayoutDtos.LayoutSaveRequest saveRequest() {
        try {
            return new LayoutDtos.LayoutSaveRequest("Testmarkt", "EP-141", false, new ObjectMapper().readTree(DOC));
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    @Test
    void keepZeroDeletesNothing() {
        rows(STORE_A, 12, 12);

        assertEquals(0L, purge(STORE_A, 0));

        assertEquals(12, remaining(STORE_A).size());
    }

    @Test
    void secondRunDeletesNothing() {
        rows(STORE_A, 12, 12);
        assertEquals(7L, purge(STORE_A, 5));

        assertEquals(0L, purge(STORE_A, 5));
        assertEquals(5, remaining(STORE_A).size());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void purgedVersionIsNotFoundThroughTheApi() {
        when(access.currentUser()).thenReturn(new CurrentAdminUser("ep90-test", "test", null, AdminRole.ADMIN, null));
        rows(STORE_A, 12, 12);
        UUID purged = idOf(STORE_A, 3);
        purge(STORE_A, 5);

        given().get("/api/stores/" + STORE_A + "/layout/versions/" + purged).then().statusCode(404);
    }

    private long purge(UUID storeId, int keep) {
        return purger.purgeStore(storeId, keep);
    }

    private List<Integer> remaining(UUID storeId) {
        @SuppressWarnings("unchecked")
        List<Number> numbers = em.createNativeQuery("select version_no from layout_versions where store_id = '"
                + storeId + "' order by version_no").getResultList();
        return numbers.stream().map(Number::intValue).toList();
    }

    private long count(String table, UUID storeId) {
        return ((Number) em.createNativeQuery("select count(*) from " + table + " where store_id = '" + storeId + "'")
                .getSingleResult()).longValue();
    }

    private UUID idOf(UUID storeId, int versionNo) {
        return (UUID) em.createNativeQuery("select id from layout_versions where store_id = '" + storeId
                + "' and version_no = " + versionNo).getSingleResult();
    }

    void rows(UUID storeId, int total, int activeNo) {
        QuarkusTransaction.requiringNew().run(() -> insertRows(storeId, total, activeNo));
    }

    private void insertRows(UUID storeId, int total, int activeNo) {
        for (int no = 1; no <= total; no++) {
            em.createNativeQuery("insert into layout_versions(id, store_id, version_no, layout_name, layout_json, status, created_at, updated_at) "
                    + "values (:id, :store, :no, 'Testmarkt', cast(:doc as jsonb), :status, now(), now())")
                    .setParameter("id", UUID.randomUUID()).setParameter("store", storeId).setParameter("no", no)
                    .setParameter("doc", DOC).setParameter("status", no == activeNo ? "ACTIVE" : "ARCHIVED")
                    .executeUpdate();
        }
    }

    void publication(UUID storeId, int versionNo) {
        QuarkusTransaction.requiringNew().run(() -> insertPublication(storeId, versionNo));
    }

    private void insertPublication(UUID storeId, int versionNo) {
        em.createNativeQuery("insert into layout_publications(id, store_id, layout_id, version_no, kind, published_at, created_at, updated_at) "
                + "values (:id, :store, :layout, :no, 'PUBLISH', now(), now(), now())")
                .setParameter("id", UUID.randomUUID()).setParameter("store", storeId)
                .setParameter("layout", idOf(storeId, versionNo)).setParameter("no", versionNo).executeUpdate();
    }

    private void store(UUID id, String code) {
        em.createNativeQuery("insert into stores(id, region_id, store_code, name, street, zip_code, city, country, status, created_at, updated_at) "
                + "values ('" + id + "', '" + REGION + "', '" + code + "', '" + code + "', 'Weg 1', '4020', 'Linz', 'AT', 'ACTIVE', now(), now())")
                .executeUpdate();
    }
}
