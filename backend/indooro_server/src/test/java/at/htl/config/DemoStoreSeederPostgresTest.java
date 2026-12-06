package at.htl.config;

import at.htl.admin.dto.LayoutDtos;
import at.htl.admin.readiness.ReadinessDtos.ReadinessReport;
import at.htl.admin.readiness.StoreProductSource;
import at.htl.admin.readiness.StoreReadinessService;
import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.MobileStoreService;
import at.htl.config.DemoStoreSeeder.Result;
import at.htl.model.Product;
import at.htl.service.OpenSearchService;
import at.htl.service.ProductIndexDefinition;
import at.htl.testsupport.RequiresPostgres;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import io.quarkus.test.junit.mockito.InjectSpy;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;
import org.mockito.Mockito;
import org.opensearch.client.opensearch.OpenSearchClient;

import java.io.IOException;
import java.util.logging.Handler;
import java.util.logging.LogRecord;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

/**
 * Seeds the synthetic demo store into a real PostgreSQL and OpenSearch (own index {@code demoseed_products}) through
 * {@link DemoStoreSeeder#run}. Skipped locally when PostgreSQL or OpenSearch is unreachable, fails when {@code CI=true}.
 * Port of OpenSearch from {@code STORE_ISOLATION_OPENSEARCH_PORT} (default 9200). Removes its own rows afterwards.
 */
@RequiresPostgres
@QuarkusTest
@TestProfile(DemoStoreSeederPostgresTest.SeedProfile.class)
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class DemoStoreSeederPostgresTest {

    private static final String ENV_PORT = "STORE_ISOLATION_OPENSEARCH_PORT";
    private static final String INDEX = "demoseed_products";
    private static final String CODE = "SYNTH-DEMO-001";

    public static class SeedProfile implements QuarkusTestProfile {
        @Override
        public Map<String, String> getConfigOverrides() {
            return Map.of(
                    "quarkus.flyway.migrate-at-start", "true",
                    "opensearch.host", "localhost",
                    "opensearch.port", String.valueOf(configuredPort()),
                    "opensearch.index", INDEX,
                    "opensearch.index-prefix", "demoseed_v",
                    "opensearch.alias", "demoseed_live");
        }
    }

    @Inject DemoStoreSeeder seeder;
    @Inject EntityManager em;
    @Inject OpenSearchClient client;
    @Inject StoreProductSource productSource;
    @Inject StoreReadinessService readiness;
    @Inject MobileStoreService mobileStores;
    @Inject OpenSearchService search;
    @Inject at.htl.admin.service.StoreLayoutAdminService layoutService;
    @InjectSpy AdminAccessService access;

    private boolean openSearchUp;

    @BeforeAll
    void setUp() throws IOException {
        openSearchUp = reachable(configuredPort());
        if (openSearchUp) {
            deleteIndex();
            client.indices().create(ProductIndexDefinition.createIndexRequest(INDEX));
        }
    }

    @AfterAll
    void tearDown() throws IOException {
        if (openSearchUp) {
            deleteIndex();
        }
        cleanup();
    }

    @BeforeEach
    void reset() throws IOException {
        if (!openSearchUp && "true".equalsIgnoreCase(System.getenv("CI"))) {
            fail("OpenSearch nicht erreichbar auf localhost:" + configuredPort());
        }
        Assumptions.assumeTrue(openSearchUp, "OpenSearch nicht erreichbar - DemoStoreSeederPostgresTest uebersprungen");
        cleanup();
        client.deleteByQuery(d -> d.index(INDEX).query(q -> q.matchAll(m -> m)).refresh(true));
    }

    @Test
    void flagOffWritesNothing() {
        assertEquals(Result.DISABLED, seeder.run(false, false, false));
        assertEquals(0L, count("select count(*) from stores where store_code like 'SYNTH-%'"));
        assertEquals(0L, count("select count(*) from regions where code like 'SYNTH-%'"));
        assertEquals(0L, count("select count(*) from beacons where beacon_code like 'SYNTH-%'"));
    }

    @Test
    void bootWithDefaultFlagSeededNothing() {
        // The default of indooro.demo-seed.enabled is false in every profile.
        org.eclipse.microprofile.config.Config config = org.eclipse.microprofile.config.ConfigProvider.getConfig();
        assertFalse(config.getValue("indooro.demo-seed.enabled", Boolean.class));
        assertFalse(config.getValue("indooro.demo-seed.allow-prod", Boolean.class));
        assertEquals(0L, count("select count(*) from stores where store_code like 'SYNTH-%'"));
    }

    @Test
    void prodProfileWithoutSecondFlagIsRefused() {
        assertEquals(Result.REFUSED_IN_PROD, seeder.run(true, true, false));
        assertEquals(0L, count("select count(*) from stores where store_code like 'SYNTH-%'"));
    }

    @Test
    void seedsLabelledCompleteGreenStoreAndIsIdempotent() throws Exception {
        assertEquals(Result.SEEDED, seeder.run(true, false, false));
        refresh();

        UUID storeId = storeId();
        assertEquals("SYNTHETISCH Demo-Markt (keine echte Filiale)",
                em.createNativeQuery("select name from stores where id = ?1").setParameter(1, storeId).getSingleResult());
        String notes = (String) em.createNativeQuery("select notes from stores where id = ?1")
                .setParameter(1, storeId).getSingleResult();
        assertTrue(notes.contains("Keine Messung"), notes);
        assertEquals(0L, count("select count(*) from stores where store_code = 'SYNTH-DEMO-001' and (latitude is not null or longitude is not null)"));
        assertTrue(count("select count(*) from regions where code = 'SYNTH-DEMO-REGION' and name like 'SYNTHETISCH%'") == 1L);
        assertEquals(4L, count("select count(*) from beacon_assignments a join beacons b on b.id = a.beacon_id "
                + "where a.is_active = true and b.beacon_code like 'SYNTH-B%'"));
        assertEquals(1L, count("select count(*) from layout_versions where store_id = '" + storeId + "' and status = 'ACTIVE'"));
        assertEquals(15, productSource.loadOwnProducts(storeId, CODE, 100).products().size());
        assertTrue(count("select count(*) from audit_logs where actor_subject = 'system:demo-seed'") > 0);

        // layout beacon places carry the registry identity
        long identified = layoutBeaconsWithIdentity(storeId);
        assertEquals(4L, identified);

        // readiness GREEN without findings
        Mockito.doNothing().when(access).requireStoreAccess(Mockito.any());
        ReadinessReport report = readiness.evaluate(storeId, null);
        assertEquals("GREEN", report.status().name(), report.toString());
        assertTrue(report.findings().isEmpty(), report.toString());

        // customer visibility and search
        assertTrue(mobileStores.listStores().stream().anyMatch(s -> CODE.equals(s.storeCode())));
        List<Product> hits = search.searchProducts("Vollmilch", 10, storeId.toString(), CODE);
        assertTrue(hits.stream().anyMatch(p -> "Frische Vollmilch 1L".equals(p.getName())
                && "210/1/1/1".equals(p.getLayoutCode())), hits.toString());

        // second run: nothing changes
        long audits = count("select count(*) from audit_logs");
        long layouts = count("select count(*) from layout_versions where store_id = '" + storeId + "'");
        long beacons = count("select count(*) from beacons where beacon_code like 'SYNTH-B%'");
        assertEquals(Result.ALREADY_COMPLETE, seeder.run(true, false, false));
        assertEquals(audits, count("select count(*) from audit_logs"));
        assertEquals(layouts, count("select count(*) from layout_versions where store_id = '" + storeId + "'"));
        assertEquals(beacons, count("select count(*) from beacons where beacon_code like 'SYNTH-B%'"));
        assertEquals(15, productSource.loadOwnProducts(storeId, CODE, 100).products().size());
    }

    @Test
    void partialStoreIsCompletedOnNextRun() throws Exception {
        assertEquals(Result.SEEDED, seeder.run(true, false, false));
        UUID storeId = storeId();
        // simulate an interrupted run: catalogue lost and store not yet released
        client.deleteByQuery(d -> d.index(INDEX).query(q -> q.matchAll(m -> m)).refresh(true));
        updateReleased(storeId, false);
        assertEquals(0, productSource.loadOwnProducts(storeId, CODE, 100).products().size());

        assertEquals(Result.SEEDED, seeder.run(true, false, false));
        refresh();
        assertEquals(15, productSource.loadOwnProducts(storeId, CODE, 100).products().size());
        assertTrue(mobileStores.listStores().stream().anyMatch(s -> CODE.equals(s.storeCode())));
        assertEquals(1L, count("select count(*) from layout_versions where store_id = '" + storeId + "'"));
    }

    @Test
    void foreignStoreWithSameCodeIsLeftUntouched() {
        insertForeignStore();
        assertEquals(Result.FOREIGN_DATA, seeder.run(true, false, false));
        assertEquals("Echter Markt", em.createNativeQuery("select name from stores where store_code = 'SYNTH-DEMO-001'")
                .getSingleResult());
        assertEquals(0L, count("select count(*) from layout_versions where store_id in (select id from stores where store_code = 'SYNTH-DEMO-001')"));
        assertEquals(0L, count("select count(*) from beacons where beacon_code like 'SYNTH-B%'"));
    }

    @Test
    void prodProfileWithoutSecondFlagLogsTheRefusalAndWritesNothing() {
        List<LogRecord> logs = captureLogs(() -> assertEquals(Result.REFUSED_IN_PROD, seeder.run(true, true, false)));
        assertEquals(1, logs.size(), logs.toString());
        assertEquals(java.util.logging.Level.INFO, logs.get(0).getLevel());
        assertTrue(message(logs.get(0)).contains("refused") && message(logs.get(0)).contains("allow-prod"), message(logs.get(0)));
        assertEquals(0L, count("select count(*) from stores where store_code like 'SYNTH-%'"));
        assertEquals(0L, count("select count(*) from regions where code like 'SYNTH-%'"));
        assertEquals(0L, count("select count(*) from beacons where beacon_code like 'SYNTH-%'"));
        assertEquals(0L, count("select count(*) from layout_versions"));
    }

    @Test
    void seedFileWithWrongOriginIsRejectedWritesNothingAndLogsOneError() throws Exception {
        String seedJson;
        try (var in = getClass().getClassLoader().getResourceAsStream(DemoSeedData.SEED_RESOURCE)) {
            seedJson = new String(in.readAllBytes(), java.nio.charset.StandardCharsets.UTF_8);
        }
        assertTrue(seedJson.contains("\"origin\": \"synthetic\"") || seedJson.contains("\"origin\":\"synthetic\""));
        String measured = seedJson.replaceFirst("\"origin\"\\s*:\\s*\"synthetic\"", "\"origin\": \"measured\"");
        ClassLoader original = Thread.currentThread().getContextClassLoader();
        ClassLoader serving = new ClassLoader(original) {
            @Override
            public java.io.InputStream getResourceAsStream(String name) {
                return DemoSeedData.SEED_RESOURCE.equals(name)
                        ? new java.io.ByteArrayInputStream(measured.getBytes(java.nio.charset.StandardCharsets.UTF_8))
                        : super.getResourceAsStream(name);
            }
        };
        Thread.currentThread().setContextClassLoader(serving);
        List<LogRecord> logs;
        try {
            logs = captureLogs(() -> assertEquals(Result.INVALID_SEED, seeder.run(true, false, false)));
        } finally {
            Thread.currentThread().setContextClassLoader(original);
        }
        List<LogRecord> errors = logs.stream().filter(r -> r.getLevel().intValue() >= java.util.logging.Level.SEVERE.intValue()).toList();
        assertEquals(1, errors.size(), logs.toString());
        assertTrue(message(errors.get(0)).contains("nothing written") && message(errors.get(0)).contains("synthetic"),
                message(errors.get(0)));
        assertEquals(0L, count("select count(*) from stores where store_code like 'SYNTH-%'"));
        assertEquals(0L, count("select count(*) from regions where code like 'SYNTH-%'"));
        assertEquals(0L, count("select count(*) from beacons where beacon_code like 'SYNTH-%'"));
        assertEquals(0L, count("select count(*) from layout_versions"));
        assertEquals(0L, count("select count(*) from audit_logs where actor_subject = 'system:demo-seed'"));
    }

    @Test
    void foreignStoreWithSameCodeLogsAWarningNamingTheStore() {
        insertForeignStore();
        List<LogRecord> logs = captureLogs(() -> assertEquals(Result.FOREIGN_DATA, seeder.run(true, false, false)));
        List<LogRecord> warnings = logs.stream().filter(r -> r.getLevel().intValue() == java.util.logging.Level.WARNING.intValue()).toList();
        assertEquals(1, warnings.size(), logs.toString());
        String text = message(warnings.get(0));
        assertTrue(text.contains("SYNTH-DEMO-001") && text.contains("left untouched"), text);
        assertEquals("Echter Markt", em.createNativeQuery("select name from stores where store_code = 'SYNTH-DEMO-001'")
                .getSingleResult());
    }

    // helpers

    private static List<LogRecord> captureLogs(Runnable action) {
        List<LogRecord> records = new java.util.concurrent.CopyOnWriteArrayList<>();
        Handler handler = new Handler() {
            @Override public void publish(LogRecord record) { records.add(record); }
            @Override public void flush() { }
            @Override public void close() { }
        };
        java.util.logging.Logger logger = java.util.logging.Logger.getLogger(DemoStoreSeeder.class.getName());
        logger.addHandler(handler);
        try {
            action.run();
        } finally {
            logger.removeHandler(handler);
        }
        return records;
    }

    private static String message(LogRecord record) {
        return record instanceof org.jboss.logmanager.ExtLogRecord ext ? ext.getFormattedMessage() : record.getMessage();
    }

    private UUID storeId() {
        return (UUID) em.createNativeQuery("select id from stores where store_code = 'SYNTH-DEMO-001'").getSingleResult();
    }

    private long layoutBeaconsWithIdentity(UUID storeId) {
        LayoutDtos.StoreLayoutResponse current = null;
        try {
            Mockito.doNothing().when(access).requireStoreAccess(Mockito.any());
            current = layoutService.getCurrentLayout(storeId);
        } finally {
            Mockito.reset(access);
        }
        assertNotNull(current);
        long n = 0;
        for (var e : current.layout().get("elements")) {
            if ("beacon".equals(e.path("type").asText()) && e.hasNonNull("identityKey") && e.hasNonNull("uuid")
                    && e.hasNonNull("beaconDbId") && e.hasNonNull("major") && e.hasNonNull("minor")) {
                n++;
            }
        }
        return n;
    }

    private long count(String sql) {
        return ((Number) em.createNativeQuery(sql).getSingleResult()).longValue();
    }

    private void refresh() throws IOException {
        client.indices().refresh(r -> r.index(INDEX));
    }

    @Transactional
    void updateReleased(UUID storeId, boolean released) {
        em.createNativeQuery("update stores set released = ?1 where id = ?2")
                .setParameter(1, released).setParameter(2, storeId).executeUpdate();
    }

    @Transactional
    void insertForeignStore() {
        em.createNativeQuery("insert into regions(id, code, name, status, created_at, updated_at) "
                + "values (gen_random_uuid(), 'SYNTH-DEMO-REGION', 'Echte Region', 'ACTIVE', now(), now())").executeUpdate();
        em.createNativeQuery("insert into stores(id, region_id, store_code, name, street, zip_code, city, country, status, created_at, updated_at) "
                + "select gen_random_uuid(), r.id, 'SYNTH-DEMO-001', 'Echter Markt', 'Weg 1', '4060', 'Ort', 'AT', 'ACTIVE', now(), now() "
                + "from regions r where r.code = 'SYNTH-DEMO-REGION'").executeUpdate();
    }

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

    private void deleteIndex() throws IOException {
        if (client.indices().exists(e -> e.index(INDEX)).value()) {
            client.indices().delete(d -> d.index(INDEX));
        }
    }

    private static int configuredPort() {
        String raw = System.getenv(ENV_PORT);
        if (raw == null || raw.isBlank()) raw = System.getProperty(ENV_PORT);
        return (raw == null || raw.isBlank()) ? 9200 : Integer.parseInt(raw.trim());
    }

    private static boolean reachable(int port) {
        try (Socket socket = new Socket()) {
            socket.connect(new InetSocketAddress("localhost", port), 500);
            return true;
        } catch (IOException e) {
            return false;
        }
    }
}
