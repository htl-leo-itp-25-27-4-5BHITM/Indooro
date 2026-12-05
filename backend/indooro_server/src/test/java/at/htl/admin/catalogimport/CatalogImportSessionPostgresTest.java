package at.htl.admin.catalogimport;

import at.htl.admin.catalogimport.persistence.PanacheImportSessionStore;
import at.htl.model.Product;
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
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Runs the Flyway migrations on a real PostgreSQL and checks the import-session tables, the unique idempotency key and
 * the partial unique index of APPLYING. Skipped locally when the database is unreachable, fails when {@code CI=true}.
 * <pre>
 * docker run -d --name indooro-pg -p 5432:5432 -e POSTGRES_USER=indooro -e POSTGRES_DB=indooro \
 *   -e POSTGRES_PASSWORD=test-only-not-a-secret postgres:16
 * </pre>
 * The test only adds its own region, store and sessions and removes them afterwards; it never cleans the database.
 */
@QuarkusTest
@TestProfile(CatalogImportSessionPostgresTest.MigrateProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class CatalogImportSessionPostgresTest {

    public static class MigrateProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of("quarkus.flyway.migrate-at-start", "true");
        }
    }

    private static final UUID REGION = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000f1");
    private static final UUID STORE = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000f2");
    private static final Instant NOW = Instant.parse("2026-12-05T10:00:00Z");

    @Inject
    PanacheImportSessionStore store;

    @Inject
    EntityManager em;

    @Inject
    at.htl.admin.service.DataRetentionService retention;

    @BeforeAll
    static void requireDatabase() {
        boolean reachable = reachable();
        if (!reachable && "true".equalsIgnoreCase(System.getenv("CI"))) {
            fail("PostgreSQL nicht erreichbar - in der CI darf CatalogImportSessionPostgresTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "PostgreSQL nicht erreichbar - CatalogImportSessionPostgresTest uebersprungen");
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
        em.createNativeQuery("insert into regions(id, code, name, status, created_at, updated_at) values (?1, 'IMPORT-TEST', 'Import Test', 'ACTIVE', now(), now())")
                .setParameter(1, REGION).executeUpdate();
        em.createNativeQuery("insert into stores(id, region_id, store_code, name, street, zip_code, city, country, status, created_at, updated_at) "
                        + "values (?1, ?2, 'IMPORT-TEST-1', 'Import Test', 'Weg 1', '4060', 'Leonding', 'AT', 'ACTIVE', now(), now())")
                .setParameter(1, STORE).setParameter(2, REGION).executeUpdate();
    }

    @AfterEach
    @Transactional
    void cleanup() {
        em.createNativeQuery("delete from catalog_import_sessions where store_id = ?1").setParameter(1, STORE).executeUpdate();
        em.createNativeQuery("delete from stores where id = ?1").setParameter(1, STORE).executeUpdate();
        em.createNativeQuery("delete from regions where id = ?1").setParameter(1, REGION).executeUpdate();
    }

    private ImportSession session(String key, SessionStatus status) {
        ImportSession s = new ImportSession();
        s.id = UUID.randomUUID();
        s.storeId = STORE;
        s.storeCode = "IMPORT-TEST-1";
        s.status = status;
        s.sourceFileName = "datei.csv";
        s.rowsSha256 = "r".repeat(64);
        s.idempotencyKey = key;
        s.baseHash = "b".repeat(64);
        s.baseProductCount = 2;
        s.options = new ImportOptions(true, false);
        s.summary = new ImportSummary(3, 1, 1, 1, 0, 0, Map.of(), ImportSummary.FACH_REIHE_FORMAT_ONLY);
        s.createdAt = NOW;
        s.updatedAt = NOW;
        s.expiresAt = NOW.plusSeconds(86400);
        return s;
    }

    private ImportRow row(UUID sessionId, int no, ImportAction action) {
        ImportRow r = new ImportRow();
        r.sessionId = sessionId;
        r.rowNo = no;
        r.sourceLine = no + 1;
        r.productId = 100 + no;
        r.action = action;
        r.payload = new ProductData(100 + no, "Milch " + no, 1.19, "520/1/1/1");
        r.before = action == ImportAction.CHANGED ? new Product(100 + no, "Alt", 1.0, "520/1/1/1", STORE.toString(), "IMPORT-TEST-1") : null;
        return r;
    }

    @Test
    void sessionRowsAndSnapshotRoundTrip() {
        ImportSession s = session("key-1", SessionStatus.OPEN);
        store.create(s, List.of(row(s.id, 1, ImportAction.NEW), row(s.id, 2, ImportAction.CHANGED), row(s.id, 3, ImportAction.UNCHANGED)));

        ImportSession loaded = store.find(STORE, s.id).orElseThrow();
        assertEquals(SessionStatus.OPEN, loaded.status);
        assertEquals(3, loaded.summary.rows());
        assertTrue(loaded.options.removeMissingOrDefault());
        assertEquals(s.rowsSha256, loaded.rowsSha256);
        assertTrue(store.find(UUID.randomUUID(), s.id).isEmpty(), "other store must not see the session");

        ImportSessionStore.RowPage changed = store.rows(s.id, ImportAction.CHANGED, null, 0, 10);
        assertEquals(1, changed.total());
        assertEquals("Alt", changed.rows().get(0).before.getName());
        assertEquals(2, store.rows(s.id, null, null, 0, 2).rows().size());
        assertEquals(3, store.rows(s.id, null, null, 0, 2).total());

        store.saveSnapshot(s.id, List.of(new Product(1, "A", 1.0, "520/1/1/1", STORE.toString(), "IMPORT-TEST-1")));
        assertEquals(1, store.snapshot(s.id).orElseThrow().size());

        ImportRow done = store.rowsAfter(s.id, Set.of(ImportAction.NEW), Set.of(ApplyStatus.PENDING), 0, 10).get(0);
        done.applyStatus = ApplyStatus.SAVED;
        done.postApplyHash = "h".repeat(64);
        store.updateRows(List.of(done));
        assertEquals(1, store.countByStatus(s.id, Set.of(ImportAction.NEW)).get(ApplyStatus.SAVED));
    }

    @Test
    void idempotencyKeyIsUniquePerStore() {
        store.create(session("same", SessionStatus.OPEN), List.of());
        assertTrue(store.findByIdempotencyKey(STORE, "same").isPresent());
        assertThrows(RuntimeException.class, () -> store.create(session("same", SessionStatus.OPEN), List.of()));
        // sessions without a key do not collide
        store.create(session(null, SessionStatus.OPEN), List.of());
        store.create(session(null, SessionStatus.OPEN), List.of());
    }

    @Test
    void onlyOneApplyingSessionPerStore() {
        ImportSession first = session("a", SessionStatus.OPEN);
        ImportSession second = session("b", SessionStatus.OPEN);
        store.create(first, List.of());
        store.create(second, List.of());
        ApplyRequest request = new ApplyRequest(false, false, 0, 0, false);
        Instant stale = NOW.minusSeconds(600);
        assertTrue(store.beginApply(STORE, first.id, request, NOW, stale));
        assertFalse(store.beginApply(STORE, second.id, request, NOW, stale), "second apply must be refused");
        // direct insert of a second APPLYING row is blocked by the partial unique index itself
        ImportSession third = session("c", SessionStatus.APPLYING);
        assertThrows(RuntimeException.class, () -> store.create(third, List.of()));
        // a stale APPLYING session is resumable
        assertTrue(store.beginApply(STORE, first.id, request, NOW.plusSeconds(1200), NOW.plusSeconds(600)));
        Optional<ImportSession> reloaded = store.find(STORE, first.id);
        assertEquals(SessionStatus.APPLYING, reloaded.orElseThrow().status);
    }

    @Test
    void retentionKeepsNewestAppliedSessionAndPurgesOldTerminalOnes() {
        Instant old = NOW.minusSeconds(40L * 86400);
        ImportSession discarded = session("d", SessionStatus.DISCARDED);
        ImportSession appliedOld = session("a1", SessionStatus.APPLIED);
        ImportSession appliedNew = session("a2", SessionStatus.APPLIED);
        ImportSession open = session("o", SessionStatus.OPEN);
        for (ImportSession s : List.of(discarded, appliedOld, appliedNew, open)) {
            s.updatedAt = old;
            s.createdAt = old;
        }
        appliedOld.appliedAt = old.minusSeconds(100);
        appliedNew.appliedAt = old;
        ImportSession recent = session("r", SessionStatus.DISCARDED);
        for (ImportSession s : List.of(discarded, appliedOld, appliedNew, open, recent)) {
            store.create(s, List.of(row(s.id, 1, ImportAction.NEW)));
        }
        assertEquals(3, retention.purgeCatalogImports(NOW, 30));
        assertTrue(store.find(STORE, appliedNew.id).isPresent(), "newest applied session survives");
        assertTrue(store.find(STORE, recent.id).isPresent());
        assertTrue(store.find(STORE, discarded.id).isEmpty());
        assertTrue(store.find(STORE, appliedOld.id).isEmpty());
        assertTrue(store.find(STORE, open.id).isEmpty());
        assertEquals(0, store.rows(discarded.id, null, null, 0, 10).total(), "rows cascade");
    }
}
