package at.htl.admin.service;

import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import io.quarkus.test.security.TestSecurity;
import io.restassured.response.ValidatableResponse;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.net.InetSocketAddress;
import java.net.Socket;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.empty;
import static org.hamcrest.Matchers.equalTo;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.hasSize;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;
import static org.mockito.Mockito.when;

/**
 * POST /api/beacons/inventory-import against a real PostgreSQL (Flyway migrations): dry run, all-or-nothing apply,
 * idempotent re-import, bounds and roles. Skipped locally when the database is unreachable, fails when
 * {@code CI=true}. Only rows with the code prefix {@code INVT-} are created and they are removed afterwards.
 */
@QuarkusTest
@TestProfile(BeaconInventoryImportTest.MigrateProfile.class)
class BeaconInventoryImportTest {

    public static class MigrateProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of("quarkus.flyway.migrate-at-start", "true");
        }
    }

    private static final String PATH = "/api/beacons/inventory-import";
    private static final String UUID_A = "11111111-2222-3333-4444-555555555555";
    private static final String UUID_B = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee";

    @Inject EntityManager em;
    @InjectMock AdminAccessService access;

    @BeforeAll
    static void requireDatabase() {
        String host = System.getenv().getOrDefault("DB_HOST", "localhost");
        int port = Integer.parseInt(System.getenv().getOrDefault("DB_PORT", "5432"));
        boolean reachable;
        try (Socket socket = new Socket()) {
            socket.connect(new InetSocketAddress(host, port), 1000);
            reachable = true;
        } catch (Exception e) {
            reachable = false;
        }
        if (!reachable && "true".equalsIgnoreCase(System.getenv("CI"))) {
            fail("PostgreSQL nicht erreichbar - in der CI darf BeaconInventoryImportTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "PostgreSQL nicht erreichbar - BeaconInventoryImportTest uebersprungen");
    }

    @BeforeEach
    void admin() {
        when(access.currentUser()).thenReturn(new CurrentAdminUser("admin", "admin", null, AdminRole.ADMIN, null));
        cleanup();
    }

    @AfterEach
    @Transactional
    void cleanup() {
        em.createNativeQuery("delete from audit_logs where entity_type = 'BEACON' and entity_id in "
                + "(select id from beacons where beacon_code like 'INVT-%')").executeUpdate();
        em.createNativeQuery("delete from beacons where beacon_code like 'INVT-%'").executeUpdate();
    }

    private static String row(int line, String code, String uuid, Object major, Object minor) {
        return "{\"line\":" + line + ",\"beaconCode\":\"" + code + "\",\"uuid\":\"" + uuid + "\",\"major\":" + major
                + ",\"minor\":" + minor + "}";
    }

    private static String body(boolean dryRun, String... rows) {
        return "{\"dryRun\":" + dryRun + ",\"rows\":[" + String.join(",", rows) + "]}";
    }

    private ValidatableResponse post(String body) {
        return given().contentType("application/json").body(body).when().post(PATH).then();
    }

    private long beaconCount() {
        return ((Number) em.createNativeQuery("select count(*) from beacons where beacon_code like 'INVT-%'")
                .getSingleResult()).longValue();
    }

    private long auditCount() {
        return ((Number) em.createNativeQuery("select count(*) from audit_logs where entity_type = 'BEACON' "
                + "and entity_id in (select id from beacons where beacon_code like 'INVT-%')").getSingleResult()).longValue();
    }

    @Test
    void anonymousIsUnauthorized() {
        post(body(true, row(2, "INVT-1", UUID_A, 1, 1))).statusCode(401);
    }

    @Test
    @TestSecurity(user = "store", roles = "store-manager")
    void storeManagerIsForbiddenForDryRunAndApply() {
        post(body(true, row(2, "INVT-1", UUID_A, 1, 1))).statusCode(403);
        post(body(false, row(2, "INVT-1", UUID_A, 1, 1))).statusCode(403);
        assertEquals(0, beaconCount());
    }

    @Test
    @TestSecurity(user = "region", roles = "region-manager")
    void regionManagerIsForbiddenForDryRunAndApply() {
        post(body(true, row(2, "INVT-1", UUID_A, 1, 1))).statusCode(403);
        post(body(false, row(2, "INVT-1", UUID_A, 1, 1))).statusCode(403);
        assertEquals(0, beaconCount());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void dryRunReportsEveryProblemAndWritesNothing() {
        post(body(false, row(2, "INVT-EXISTING", UUID_A, 1, 1))).statusCode(200).body("applied", equalTo(true));

        post(body(true,
                row(2, "INVT-OK", UUID_B, 2, 1),
                row(3, "INVT-BAD", "nope", 2, 2),
                row(4, "invt-existing", UUID_A, 1, 9)))
                .statusCode(200)
                .body("dryRun", equalTo(true), "applied", equalTo(false), "total", equalTo(3),
                        "newCount", equalTo(1), "rejectedCount", equalTo(2),
                        "rows.status", equalTo(List.of("NEW", "REJECTED", "REJECTED")),
                        "rows.code", equalTo(java.util.Arrays.asList(null, "UUID_INVALID", "CODE_TAKEN")),
                        "created", empty());
        assertEquals(1, beaconCount());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void applyCreatesBeaconsWithDifferentUuidsAndMajors() {
        post(body(false, row(2, "INVT-1", UUID_A, 1, 1), row(3, "INVT-2", UUID_B, 2, 1)))
                .statusCode(200)
                .body("applied", equalTo(true), "created", hasSize(2),
                        "created.identityKey", equalTo(List.of(
                                "11111111222233334444555555555555:1:1", "aaaaaaaabbbbccccddddeeeeeeeeeeee:2:1")));
        assertEquals(2, beaconCount());
        assertEquals(2, auditCount());
        given().when().get("/api/beacons").then().statusCode(200)
                .body("beaconCode", hasItem("INVT-1"))
                .body("beaconCode", hasItem("INVT-2"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void oneRejectedRowCreatesNothing() {
        List<String> rows = new ArrayList<>();
        for (int i = 1; i <= 5; i++) {
            rows.add(row(i + 1, "INVT-" + i, UUID_A, 1, i));
        }
        rows.add(row(7, "INVT-6", "bad", 1, 6));
        post(body(false, rows.toArray(String[]::new)))
                .statusCode(200)
                .body("applied", equalTo(false), "created", empty(), "rejectedCount", equalTo(1), "newCount", equalTo(5));
        assertEquals(0, beaconCount());
        assertEquals(0, auditCount());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void reImportIsUnchangedAndAddsNoBeaconOrAuditRow() {
        String payload = body(false, row(2, "INVT-1", UUID_A, 1, 1), row(3, "INVT-2", UUID_B, 2, 1));
        post(payload).statusCode(200).body("applied", equalTo(true));
        long audits = auditCount();

        post(payload).statusCode(200)
                .body("applied", equalTo(true), "unchangedCount", equalTo(2), "created", empty(),
                        "rows.status", equalTo(List.of("UNCHANGED", "UNCHANGED")));
        assertEquals(2, beaconCount());
        assertEquals(audits, auditCount());
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void sameCodeWithDifferentIdentityIsRejected() {
        post(body(false, row(2, "INVT-B-001", UUID_A, 1, 1))).statusCode(200);
        post(body(true, row(2, "invt-b-001", UUID_A, 1, 2)))
                .statusCode(200).body("rows[0].status", equalTo("REJECTED"), "rows[0].code", equalTo("CODE_TAKEN"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void radioValueIsEchoedAsNotStored() {
        post("{\"dryRun\":false,\"rows\":[{\"line\":2,\"beaconCode\":\"INVT-R\",\"uuid\":\"" + UUID_A
                + "\",\"major\":1,\"minor\":1,\"txPowerDbm\":-12}]}")
                .statusCode(200)
                .body("rows[0].status", equalTo("NEW"), "rows[0].warnings", equalTo(List.of("RADIO_NOT_STORED")),
                        "applied", equalTo(true));
        post("{\"dryRun\":true,\"rows\":[{\"line\":2,\"beaconCode\":\"INVT-R2\",\"uuid\":\"" + UUID_A
                + "\",\"major\":1,\"minor\":2,\"advIntervalMs\":5}]}")
                .statusCode(200).body("rows[0].code", equalTo("RADIO_OUT_OF_RANGE"));
    }

    @Test
    @TestSecurity(user = "admin", roles = "admin")
    void thousandRowsApplyAndThousandAndOneIsBadRequest() {
        long start = System.nanoTime();
        post(rowsBody(1000)).statusCode(200).body("applied", equalTo(true), "newCount", equalTo(1000));
        long seconds = (System.nanoTime() - start) / 1_000_000_000L;
        assertTrue(seconds < 10, "1000 rows took " + seconds + " s");
        assertEquals(1000, beaconCount());
        cleanup();

        post(rowsBody(1001)).statusCode(400).body(org.hamcrest.Matchers.containsString("Höchstens 1000 Zeilen"));
        post("{\"dryRun\":true,\"rows\":[]}").statusCode(400)
                .body(org.hamcrest.Matchers.containsString("Mindestens eine Zeile"));
        assertEquals(0, beaconCount());
    }

    private static String rowsBody(int n) {
        String[] rows = new String[n];
        for (int i = 0; i < n; i++) {
            rows[i] = row(i + 2, "INVT-" + i, UUID_A, i / 1000, i % 1000);
        }
        return body(false, rows);
    }
}
