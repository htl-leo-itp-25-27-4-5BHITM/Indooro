package at.htl.service.offline;

import at.htl.service.offline.OfflinePackageBuilder.BuiltPart;
import at.htl.testsupport.PostgresMigrateProfile;
import at.htl.testsupport.RequiresPostgres;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.TestProfile;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;

/**
 * EP-41, scenario "Assigned and archived beacons" (requirement "Beacons part lists the active beacons of the
 * store"), parts "beacon of another store" and "released assignment". Both rest on the query of
 * {@code BeaconAssignmentRepository.listActiveByStoreId} ({@code store.id = ?1 and isActive = true}); the service
 * tests mock the repository, so this one runs it against a real PostgreSQL. Two stores: store A has one active
 * assignment (beacon A1) and one released assignment (beacon A2), store B has one active assignment (beacon B1).
 * The beacons part of store A must list A1 only. Needs PostgreSQL ({@code DB_HOST}, {@code DB_PORT}); skipped
 * locally when unreachable, failure when {@code CI=true}.
 */
@RequiresPostgres
@QuarkusTest
@TestProfile(PostgresMigrateProfile.class)
class BeaconsPartStoreScopePostgresTest {

    private static final UUID REGION = UUID.fromString("a4100000-0000-4000-8000-0000000000a0");
    private static final UUID STORE_A = UUID.fromString("a4100000-0000-4000-8000-0000000000a1");
    private static final UUID STORE_B = UUID.fromString("a4100000-0000-4000-8000-0000000000b1");
    private static final UUID BEACON_A1 = UUID.fromString("a4100000-0000-4000-8000-000000000a11");
    private static final UUID BEACON_A2 = UUID.fromString("a4100000-0000-4000-8000-000000000a12");
    private static final UUID BEACON_B1 = UUID.fromString("a4100000-0000-4000-8000-000000000b11");
    private static final String UUID_A1 = "a4100000000040008000000000000a11";
    private static final String UUID_A2 = "a4100000000040008000000000000a12";
    private static final String UUID_B1 = "a4100000000040008000000000000b11";

    private static final ObjectMapper JSON = new ObjectMapper();

    @Inject EntityManager em;
    @Inject OfflinePackageService service;

    @BeforeEach
    @Transactional
    void seed() {
        wipe();
        em.createNativeQuery("insert into regions(id, code, name, status, created_at, updated_at) "
                + "values ('" + REGION + "', 'ep41-scope', 'EP41 Scope', 'ACTIVE', now(), now())").executeUpdate();
        store(STORE_A, "ep41-store-a");
        store(STORE_B, "ep41-store-b");
        beacon(BEACON_A1, "EP41-A1", UUID_A1);
        beacon(BEACON_A2, "EP41-A2", UUID_A2);
        beacon(BEACON_B1, "EP41-B1", UUID_B1);
        assignment(BEACON_A1, STORE_A, true);
        assignment(BEACON_A2, STORE_A, false);
        assignment(BEACON_B1, STORE_B, true);
    }

    @AfterEach
    @Transactional
    void wipe() {
        em.createNativeQuery("delete from beacon_assignments where store_id in ('" + STORE_A + "','" + STORE_B + "')").executeUpdate();
        em.createNativeQuery("delete from beacons where id in ('" + BEACON_A1 + "','" + BEACON_A2 + "','" + BEACON_B1 + "')").executeUpdate();
        em.createNativeQuery("delete from stores where id in ('" + STORE_A + "','" + STORE_B + "')").executeUpdate();
        em.createNativeQuery("delete from regions where id = '" + REGION + "'").executeUpdate();
    }

    /** THEN the beacons part lists exactly the active beacon of the store: not the one of store B, not the released one. */
    @Test
    void beaconsPartOfStoreAListsOnlyItsActiveAssignment() throws IOException {
        BuiltPart part = service.part(STORE_A, OfflinePackageDtos.PART_BEACONS);

        assertEquals(List.of("EP41-A1"), codes(part));
        assertEquals(1, part.count());
    }

    /** Control: store B sees only its own beacon, so the result above is the store condition and not an empty table. */
    @Test
    void beaconsPartOfStoreBListsOnlyItsOwnBeacon() throws IOException {
        assertEquals(List.of("EP41-B1"), codes(service.part(STORE_B, OfflinePackageDtos.PART_BEACONS)));
    }

    private static List<String> codes(BuiltPart part) throws IOException {
        JsonNode root = JSON.readTree(part.bytes());
        List<String> codes = new ArrayList<>();
        root.path("beacons").forEach(b -> codes.add(b.path("beaconCode").asText()));
        return codes;
    }

    private void store(UUID id, String code) {
        em.createNativeQuery("insert into stores(id, region_id, store_code, name, street, zip_code, city, country, status, created_at, updated_at) "
                + "values ('" + id + "', '" + REGION + "', '" + code + "', '" + code + "', 'Weg 1', '4020', 'Linz', 'AT', 'ACTIVE', now(), now())")
                .executeUpdate();
    }

    private void beacon(UUID id, String code, String uuid) {
        em.createNativeQuery("insert into beacons(id, beacon_code, identity_key, uuid, major, minor, status, created_at, updated_at) "
                + "values ('" + id + "', '" + code + "', '" + code + "-key', '" + uuid + "', 1, 1, 'ACTIVE', now(), now())")
                .executeUpdate();
    }

    private void assignment(UUID beaconId, UUID storeId, boolean active) {
        em.createNativeQuery("insert into beacon_assignments(id, beacon_id, store_id, assigned_at, released_at, is_active, created_at, updated_at) "
                + "values ('" + UUID.randomUUID() + "', '" + beaconId + "', '" + storeId + "', now(), "
                + (active ? "null" : "now()") + ", " + active + ", now(), now())")
                .executeUpdate();
    }
}
