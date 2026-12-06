package at.htl.admin.repository;

import at.htl.admin.entity.OfferStatus;
import at.htl.admin.entity.StoreOfferEntity;
import at.htl.admin.service.OfferRules;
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

import java.math.BigDecimal;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Runs the Flyway migrations (V26 included) on a real PostgreSQL and executes the HQL of {@link StoreOfferRepository}
 * and the table constraints. Skipped locally when the database is unreachable, fails when {@code CI=true}.
 * Needs {@code DB_HOST}/{@code DB_PORT} (default localhost:5432), user indooro, password test-only-not-a-secret.
 */
@QuarkusTest
@TestProfile(StoreOfferRepositoryPostgresTest.MigrateProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class StoreOfferRepositoryPostgresTest {

    public static class MigrateProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of("quarkus.flyway.migrate-at-start", "true");
        }
    }

    private static final UUID REGION = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000e1");
    private static final UUID STORE = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000e2");
    private static final UUID OTHER_STORE = UUID.fromString("6f1c2a5e-0000-4000-8000-0000000000e3");
    private static final LocalDate TODAY = LocalDate.parse("2026-12-10");

    @Inject
    StoreOfferRepository repository;

    @Inject
    EntityManager em;

    @BeforeAll
    static void requireDatabase() {
        boolean reachable = reachable();
        if (!reachable && "true".equalsIgnoreCase(System.getenv("CI"))) {
            fail("PostgreSQL nicht erreichbar - in der CI darf StoreOfferRepositoryPostgresTest nicht uebersprungen werden.");
        }
        Assumptions.assumeTrue(reachable, "PostgreSQL nicht erreichbar - StoreOfferRepositoryPostgresTest uebersprungen");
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
        em.createNativeQuery("insert into regions(id, code, name, status, created_at, updated_at) values (?1, 'OFFER-TEST', 'Offer Test', 'ACTIVE', now(), now())")
                .setParameter(1, REGION).executeUpdate();
        for (UUID id : List.of(STORE, OTHER_STORE)) {
            em.createNativeQuery("insert into stores(id, region_id, store_code, name, street, zip_code, city, country, status, created_at, updated_at) "
                            + "values (?1, ?2, ?3, 'Offer Test', 'Weg 1', '4060', 'Leonding', 'AT', 'ACTIVE', now(), now())")
                    .setParameter(1, id).setParameter(2, REGION).setParameter(3, "OFFER-" + id.toString().substring(31)).executeUpdate();
        }
    }

    @AfterEach
    @Transactional
    void cleanup() {
        em.createNativeQuery("delete from store_offers where store_id in (?1, ?2)").setParameter(1, STORE).setParameter(2, OTHER_STORE).executeUpdate();
        em.createNativeQuery("delete from stores where id in (?1, ?2)").setParameter(1, STORE).setParameter(2, OTHER_STORE).executeUpdate();
        em.createNativeQuery("delete from regions where id = ?1").setParameter(1, REGION).executeUpdate();
    }

    private StoreOfferEntity offer(UUID store, int product, String from, String to, OfferStatus status) {
        StoreOfferEntity o = new StoreOfferEntity();
        o.storeId = store;
        o.productId = product;
        o.label = "Angebot " + product;
        o.offerPrice = new BigDecimal("1.49");
        o.validFrom = LocalDate.parse(from);
        o.validTo = LocalDate.parse(to);
        o.status = status;
        return o;
    }

    @Transactional
    StoreOfferEntity save(StoreOfferEntity o) {
        return repository.save(o);
    }

    @Test
    @Transactional
    void overlapIsInclusiveIgnoresWithdrawnAndExcludesItself() {
        StoreOfferEntity first = repository.save(offer(STORE, 17, "2026-12-07", "2026-12-13", OfferStatus.ACTIVE));
        repository.save(offer(STORE, 17, "2026-12-01", "2026-12-20", OfferStatus.WITHDRAWN));
        repository.save(offer(OTHER_STORE, 17, "2026-12-07", "2026-12-13", OfferStatus.ACTIVE));

        assertEquals(List.of(first.id), repository.findOverlapping(STORE, 17, LocalDate.parse("2026-12-13"), LocalDate.parse("2026-12-20"), null)
                .stream().map(o -> o.id).toList(), "shared last day overlaps; withdrawn and other store do not count");
        assertTrue(repository.findOverlapping(STORE, 17, LocalDate.parse("2026-12-14"), LocalDate.parse("2026-12-20"), null).isEmpty(), "adjacent day");
        assertTrue(repository.findOverlapping(STORE, 17, LocalDate.parse("2026-12-08"), LocalDate.parse("2026-12-09"), first.id).isEmpty(), "update ignores itself");
        assertTrue(repository.findOverlapping(STORE, 18, LocalDate.parse("2026-12-07"), LocalDate.parse("2026-12-13"), null).isEmpty(), "other product");
        repository.lockStore(STORE);
    }

    @Test
    @Transactional
    void listCountAndValidFollowStateStoreScopeAndOrder() {
        StoreOfferEntity valid2 = repository.save(offer(STORE, 2, "2026-12-08", "2026-12-12", OfferStatus.ACTIVE));
        StoreOfferEntity valid1 = repository.save(offer(STORE, 1, "2026-12-01", "2026-12-10", OfferStatus.ACTIVE));
        repository.save(offer(STORE, 3, "2026-12-11", "2026-12-15", OfferStatus.ACTIVE));
        repository.save(offer(STORE, 4, "2026-11-01", "2026-12-09", OfferStatus.ACTIVE));
        repository.save(offer(STORE, 5, "2026-12-01", "2026-12-30", OfferStatus.WITHDRAWN));
        repository.save(offer(OTHER_STORE, 6, "2026-12-01", "2026-12-30", OfferStatus.ACTIVE));

        assertEquals(5, repository.count(STORE, null, TODAY));
        assertEquals(2, repository.count(STORE, OfferRules.State.VALID, TODAY));
        assertEquals(1, repository.count(STORE, OfferRules.State.UPCOMING, TODAY));
        assertEquals(1, repository.count(STORE, OfferRules.State.EXPIRED, TODAY));
        assertEquals(1, repository.count(STORE, OfferRules.State.WITHDRAWN, TODAY));
        assertEquals(List.of(valid1.id, valid2.id), repository.listValid(STORE, TODAY).stream().map(o -> o.id).toList(), "ordered by validTo");
        List<StoreOfferEntity> paged = repository.list(STORE, null, TODAY, 1, 2);
        assertEquals(2, paged.size());
        assertTrue(repository.findInStore(OTHER_STORE, valid1.id).isEmpty(), "offer of another store is invisible");
        assertTrue(repository.findInStore(STORE, valid1.id).isPresent());
    }

    @Test
    void tableConstraintsRejectBadRows() {
        StoreOfferEntity zeroPrice = offer(STORE, 1, "2026-12-07", "2026-12-13", OfferStatus.ACTIVE);
        zeroPrice.offerPrice = BigDecimal.ZERO;
        assertThrows(RuntimeException.class, () -> save(zeroPrice));
        assertThrows(RuntimeException.class, () -> save(offer(STORE, 1, "2026-12-13", "2026-12-07", OfferStatus.ACTIVE)));
        assertThrows(RuntimeException.class, () -> save(offer(UUID.randomUUID(), 1, "2026-12-07", "2026-12-13", OfferStatus.ACTIVE)));
    }
}
