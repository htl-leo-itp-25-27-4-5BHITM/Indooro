package at.htl.admin.catalogimport;

import at.htl.admin.catalogimport.belegplan.BelegplanReportStore;
import at.htl.admin.catalogimport.belegplan.PanacheBelegplanReportStore;
import at.htl.admin.catalogimport.persistence.PanacheImportSessionStore;
import at.htl.service.PdfImportService.HeaderInfo;
import at.htl.service.PdfImportService.IgnoredLine;
import at.htl.service.PdfImportService.ParseReport;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

import java.net.InetSocketAddress;
import java.net.Socket;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Migration V22, round trip of the stored report, foreign key and cascade on session removal. Skipped locally when the
 * database is unreachable, fails when {@code CI=true} (same rule as {@link CatalogImportSessionPostgresTest}).
 */
@QuarkusTest
@TestProfile(BelegplanReportPostgresTest.MigrateProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class BelegplanReportPostgresTest {

    public static class MigrateProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of("quarkus.flyway.migrate-at-start", "true");
        }
    }

    private static final UUID REGION = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000e1");
    private static final UUID STORE = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000e2");
    private static final Instant NOW = Instant.parse("2026-12-05T10:00:00Z");

    @Inject
    PanacheImportSessionStore sessions;

    @Inject
    PanacheBelegplanReportStore reports;

    @Inject
    EntityManager em;

    @BeforeAll
    static void requireDatabase() {
        boolean reachable = reachable();
        if (!reachable && "true".equalsIgnoreCase(System.getenv("CI"))) {
            fail("PostgreSQL nicht erreichbar - in der CI darf BelegplanReportPostgresTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "PostgreSQL nicht erreichbar - BelegplanReportPostgresTest uebersprungen");
    }

    private static boolean reachable() {
        String host = System.getenv().getOrDefault("DB_HOST", "localhost");
        int port = Integer.parseInt(System.getenv().getOrDefault("DB_PORT", "5432"));
        try (Socket socket = new Socket()) {
            socket.connect(new InetSocketAddress(host, port), 1000);
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    @BeforeEach
    @Transactional
    void seed() {
        cleanup();
        em.createNativeQuery("insert into regions(id, code, name, status, created_at, updated_at) values (?1, 'BELEG-TEST', 'Beleg Test', 'ACTIVE', now(), now())")
                .setParameter(1, REGION).executeUpdate();
        em.createNativeQuery("insert into stores(id, region_id, store_code, name, street, zip_code, city, country, status, created_at, updated_at) "
                        + "values (?1, ?2, 'BELEG-TEST-1', 'Beleg Test', 'Weg 1', '4060', 'Leonding', 'AT', 'ACTIVE', now(), now())")
                .setParameter(1, STORE).setParameter(2, REGION).executeUpdate();
    }

    @AfterEach
    @Transactional
    void cleanup() {
        em.createNativeQuery("delete from catalog_import_sessions where store_id = ?1").setParameter(1, STORE).executeUpdate();
        em.createNativeQuery("delete from stores where id = ?1").setParameter(1, STORE).executeUpdate();
        em.createNativeQuery("delete from regions where id = ?1").setParameter(1, REGION).executeUpdate();
    }

    private ImportSession session() {
        ImportSession s = new ImportSession();
        s.id = UUID.randomUUID();
        s.storeId = STORE;
        s.storeCode = "BELEG-TEST-1";
        s.status = SessionStatus.OPEN;
        s.sourceFileName = "belegplan.pdf";
        s.rowsSha256 = "r".repeat(64);
        s.baseHash = "b".repeat(64);
        s.options = new ImportOptions(false, false, List.of("310/2"), "BELEGPLAN_UNPARSED_LINES");
        s.summary = new ImportSummary(1, 1, 0, 0, 0, 0, Map.of(), ImportSummary.FACH_REIHE_FORMAT_ONLY);
        s.createdAt = NOW;
        s.updatedAt = NOW;
        s.expiresAt = NOW.plusSeconds(86400);
        return s;
    }

    private static ParseReport report() {
        return new ParseReport(1, 5, 2, List.of(new HeaderInfo(310, 2, 1, 2)), 1,
                List.of(new IgnoredLine(1, 4, "B2-P1 3 Testprodukt 3")), 0, List.of(), 0, List.of());
    }

    @Test
    void reportAndScopeOptionsSurviveStorage() {
        ImportSession s = session();
        sessions.create(s, List.of());
        reports.save(new BelegplanReportStore.Stored(s.id, "a".repeat(64), null, report()));

        BelegplanReportStore.Stored loaded = reports.find(s.id).orElseThrow();
        assertEquals(report(), loaded.report());
        assertEquals("a".repeat(64), loaded.sourceSha256());
        ImportSession reloaded = sessions.find(STORE, s.id).orElseThrow();
        assertEquals(List.of("310/2"), reloaded.options.missingScope());
        assertEquals("BELEGPLAN_UNPARSED_LINES", reloaded.options.removeMissingBlockedReason());
    }

    @Test
    void unknownSessionHasNoReportAndForeignKeyIsEnforced() {
        assertTrue(reports.find(UUID.randomUUID()).isEmpty());
        assertThrows(RuntimeException.class,
                () -> reports.save(new BelegplanReportStore.Stored(UUID.randomUUID(), "a".repeat(64), null, report())));
    }

    @Test
    @Transactional
    void reportIsRemovedWithItsSession() {
        ImportSession s = session();
        sessions.create(s, List.of());
        reports.save(new BelegplanReportStore.Stored(s.id, "a".repeat(64), "p".repeat(64), report()));

        em.createNativeQuery("delete from catalog_import_sessions where id = ?1").setParameter(1, s.id).executeUpdate();

        Number left = (Number) em.createNativeQuery("select count(*) from belegplan_import_reports where session_id = ?1")
                .setParameter(1, s.id).getSingleResult();
        assertEquals(0, left.intValue());
    }
}
