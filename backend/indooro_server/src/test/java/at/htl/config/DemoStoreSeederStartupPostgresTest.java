package at.htl.config;

import at.htl.testsupport.RequiresPostgres;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;

/**
 * Boots the application with {@code indooro.demo-seed.enabled=true} and checks that the start-up hook seeded the
 * database part of the demo store (OpenSearch is not required here: the catalogue step fails softly at boot and is
 * covered by {@link DemoStoreSeederPostgresTest}). Removes its rows afterwards.
 */
@RequiresPostgres
@QuarkusTest
@TestProfile(DemoStoreSeederStartupPostgresTest.EnabledProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class DemoStoreSeederStartupPostgresTest {

    public static class EnabledProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of("quarkus.flyway.migrate-at-start", "true", "indooro.demo-seed.enabled", "true");
        }
    }

    @Inject
    EntityManager em;

    @Test
    void startUpHookSeededRegionStoreBeaconsAndLayout() {
        assertEquals(1L, count("select count(*) from stores where store_code = 'SYNTH-DEMO-001' and name like 'SYNTHETISCH%'"));
        assertEquals(4L, count("select count(*) from beacon_assignments a join beacons b on b.id = a.beacon_id "
                + "where a.is_active = true and b.beacon_code like 'SYNTH-B%'"));
        assertEquals(1L, count("select count(*) from layout_versions l join stores s on s.id = l.store_id "
                + "where s.store_code = 'SYNTH-DEMO-001' and l.status = 'ACTIVE'"));
    }

    @AfterAll
    @Transactional
    void cleanup() {
        em.createNativeQuery("delete from layout_publications where store_id in (select id from stores where store_code like 'SYNTH-%')").executeUpdate();
        em.createNativeQuery("delete from layout_versions where store_id in (select id from stores where store_code like 'SYNTH-%')").executeUpdate();
        em.createNativeQuery("delete from beacon_assignments where beacon_id in (select id from beacons where beacon_code like 'SYNTH-%')").executeUpdate();
        em.createNativeQuery("delete from beacons where beacon_code like 'SYNTH-%'").executeUpdate();
        em.createNativeQuery("delete from stores where store_code like 'SYNTH-%'").executeUpdate();
        em.createNativeQuery("delete from regions where code like 'SYNTH-%'").executeUpdate();
        em.createNativeQuery("delete from audit_logs where actor_subject = 'system:demo-seed'").executeUpdate();
    }

    private long count(String sql) {
        return ((Number) em.createNativeQuery(sql).getSingleResult()).longValue();
    }
}
