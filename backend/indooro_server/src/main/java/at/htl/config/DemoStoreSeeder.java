package at.htl.config;

import at.htl.admin.dto.BeaconDtos;
import at.htl.admin.dto.LayoutDtos;
import at.htl.admin.dto.RegionDtos;
import at.htl.admin.dto.StoreDtos;
import at.htl.admin.entity.RegionEntity;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.readiness.StoreProductSource;
import at.htl.admin.repository.BeaconRepository;
import at.htl.admin.repository.LayoutVersionRepository;
import at.htl.admin.repository.RegionRepository;
import at.htl.admin.repository.StoreRepository;
import at.htl.admin.service.AdminRole;
import at.htl.admin.service.BeaconAdminService;
import at.htl.admin.service.CurrentAdminUser;
import at.htl.admin.service.RegionAdminService;
import at.htl.admin.service.RequestCurrentAdminUser;
import at.htl.admin.service.StoreAdminService;
import at.htl.admin.service.StoreLayoutAdminService;
import at.htl.model.Product;
import at.htl.service.CatalogBulkResult;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.ProductBulkService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import io.quarkus.narayana.jta.QuarkusTransaction;
import io.quarkus.runtime.StartupEvent;
import io.quarkus.runtime.configuration.ConfigUtils;
import io.quarkus.scheduler.Scheduled;
import io.quarkus.security.identity.CurrentIdentityAssociation;
import io.quarkus.security.identity.SecurityIdentity;
import io.quarkus.security.runtime.QuarkusPrincipal;
import io.quarkus.security.runtime.QuarkusSecurityIdentity;
import jakarta.annotation.Priority;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.context.control.RequestContextController;
import jakarta.enterprise.event.Observes;
import jakarta.inject.Inject;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.jboss.logging.Logger;

import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

/**
 * Opt-in start-up seeder for one clearly synthetic demo store (see {@link DemoSeedData}). Runs the same admin
 * services as the REST resources, under a synthetic system admin identity, so layout, beacon and catalogue rules
 * apply unchanged. Keyed by store code, idempotent, never overwrites a store that is not labelled synthetic, and
 * never blocks the server: every failure is logged and the next start (or the 30 s retry) completes a partial store.
 */
@ApplicationScoped
public class DemoStoreSeeder {

    private static final Logger LOG = Logger.getLogger(DemoStoreSeeder.class);
    static final String SYSTEM_SUBJECT = "system:demo-seed";

    /** Outcome of one run, for logs and tests. */
    public enum Result {
        DISABLED, REFUSED_IN_PROD, INVALID_SEED, FOREIGN_DATA, OPENSEARCH_NOT_READY, ALREADY_COMPLETE, SEEDED, FAILED
    }

    @ConfigProperty(name = "indooro.demo-seed.enabled", defaultValue = "false")
    boolean enabled;

    @ConfigProperty(name = "indooro.demo-seed.allow-prod", defaultValue = "false")
    boolean allowProd;

    @ConfigProperty(name = "indooro.opensearch.startup-prepare.enabled", defaultValue = "true")
    boolean openSearchStartupEnabled;

    @Inject
    OpenSearchStartup openSearchStartup;

    @Inject
    RequestContextController requestContext;

    @Inject
    CurrentIdentityAssociation identityAssociation;

    @Inject
    RequestCurrentAdminUser requestCurrentUser;

    @Inject
    RegionRepository regionRepository;

    @Inject
    StoreRepository storeRepository;

    @Inject
    BeaconRepository beaconRepository;

    @Inject
    LayoutVersionRepository layoutVersionRepository;

    @Inject
    RegionAdminService regionService;

    @Inject
    StoreAdminService storeService;

    @Inject
    BeaconAdminService beaconService;

    @Inject
    StoreLayoutAdminService layoutService;

    @Inject
    ProductBulkService productBulkService;

    @Inject
    StoreProductSource storeProductSource;

    private static final int MAX_RETRIES = 20;

    private volatile boolean retryNeeded;
    private volatile int retries;

    /** After {@link OpenSearchStartup} (default observer priority), so its ready flag is already set. */
    void onStart(@Observes @Priority(3000) StartupEvent event) {
        retries = 0;
        run(enabled, ConfigUtils.getProfiles().contains("prod"), allowProd);
    }

    @Scheduled(every = "30s", concurrentExecution = Scheduled.ConcurrentExecution.SKIP)
    void retry() {
        if (retryNeeded) {
            if (++retries > MAX_RETRIES) {
                retryNeeded = false;
                LOG.warn("Demo store seed: giving up after " + MAX_RETRIES + " retries, the next start tries again");
                return;
            }
            run(enabled, ConfigUtils.getProfiles().contains("prod"), allowProd);
        }
    }

    /** Runs the seed. Never throws. */
    public Result run(boolean enabled, boolean prodProfile, boolean allowProd) {
        retryNeeded = false;
        if (!enabled) {
            LOG.debug("Demo store seed is disabled");
            return Result.DISABLED;
        }
        if (prodProfile && !allowProd) {
            LOG.info("Demo store seed refused: profile prod needs indooro.demo-seed.allow-prod=true");
            return Result.REFUSED_IN_PROD;
        }
        DemoSeedData seed;
        try {
            seed = DemoSeedData.loadFromClasspath();
        } catch (RuntimeException e) {
            LOG.error("Demo store seed not loaded, nothing written: " + e.getMessage());
            return Result.INVALID_SEED;
        }
        if (openSearchStartupEnabled && !openSearchStartup.isReady()) {
            LOG.warn("Demo store seed skipped: OpenSearch is not prepared yet, retrying in 30 s");
            retryNeeded = true;
            return Result.OPENSEARCH_NOT_READY;
        }

        boolean activated = requestContext.activate();
        SecurityIdentity previousIdentity = identityAssociation.getIdentity();
        CurrentAdminUser previousUser = requestCurrentUser.current();
        try {
            identityAssociation.setIdentity(QuarkusSecurityIdentity.builder()
                    .setPrincipal(new QuarkusPrincipal(SYSTEM_SUBJECT))
                    .addRole("admin")
                    .build());
            requestCurrentUser.remember(new CurrentAdminUser(SYSTEM_SUBJECT, "demo-seed", null, AdminRole.ADMIN, null));
            return seed(seed);
        } catch (RuntimeException e) {
            LOG.error("Demo store seed failed, the next start completes it: " + e, e);
            retryNeeded = true;
            return Result.FAILED;
        } finally {
            requestCurrentUser.remember(previousUser);
            identityAssociation.setIdentity(previousIdentity);
            if (activated) {
                requestContext.deactivate();
            }
        }
    }

    private Result seed(DemoSeedData seed) {
        StoreEntity existingStore = storeRepository.findByStoreCode(seed.storeCode()).orElse(null);
        if (existingStore != null && !existingStore.name.startsWith(DemoSeedData.LABEL)) {
            LOG.warn("Demo store seed stopped: store " + seed.storeCode() + " exists and is not labelled "
                    + DemoSeedData.LABEL + "; it is left untouched");
            return Result.FOREIGN_DATA;
        }
        RegionEntity existingRegion = regionRepository.findByCode(seed.regionCode()).orElse(null);
        if (existingRegion != null && !existingRegion.name.startsWith(DemoSeedData.LABEL)) {
            LOG.warn("Demo store seed stopped: region " + seed.regionCode() + " exists and is not labelled "
                    + DemoSeedData.LABEL + "; it is left untouched");
            return Result.FOREIGN_DATA;
        }

        List<String> steps = new java.util.ArrayList<>();
        UUID regionId;
        if (existingRegion == null) {
            regionId = regionService.createRegion(new RegionDtos.RegionUpsertRequest(
                    seed.regionCode(), seed.regionName(), seed.regionDescription())).id();
            steps.add("region");
        } else {
            regionId = existingRegion.id;
        }

        UUID storeId;
        if (existingStore == null) {
            storeId = storeService.createStore(new StoreDtos.StoreUpsertRequest(regionId, seed.storeCode(),
                    seed.storeName(), seed.street(), seed.zipCode(), seed.city(), seed.country(), null, null,
                    seed.notes(), null)).id();
            steps.add("store");
        } else {
            storeId = existingStore.id;
        }

        if (ensureBeacons(seed, storeId)) {
            steps.add("beacons");
        }
        if (ensureLayout(seed, storeId)) {
            steps.add("layout");
        }
        boolean productsOk = ensureProducts(seed, storeId);
        if (productsOk && lastProductsWritten) {
            steps.add("products");
        }
        if (!productsOk) {
            retryNeeded = true;
            return Result.FAILED;
        }
        // Read in its own transaction: a request-scoped session may still hold the entity from before the release.
        boolean released = QuarkusTransaction.requiringNew()
                .call(() -> storeRepository.findByIdOptional(storeId).orElseThrow().released);
        if (!released) {
            storeService.releaseStore(storeId);
            steps.add("release");
        }
        boolean changed = !steps.isEmpty();
        if (changed) {
            LOG.info("Demo store " + seed.storeCode() + " seeded (synthetic data, not a measurement), steps: " + steps);
        }
        return changed ? Result.SEEDED : Result.ALREADY_COMPLETE;
    }

    private boolean ensureBeacons(DemoSeedData seed, UUID storeId) {
        Set<String> assigned = storeService.getStoreBeacons(storeId).stream()
                .map(BeaconDtos.BeaconAssignmentResponse::beaconCode).collect(Collectors.toSet());
        boolean changed = false;
        for (DemoSeedData.Beacon b : seed.beacons()) {
            if (assigned.contains(b.code())) {
                continue;
            }
            UUID beaconId = beaconRepository.findByBeaconCode(b.code()).map(e -> e.id).orElse(null);
            if (beaconId == null) {
                beaconId = beaconService.createBeacon(new BeaconDtos.BeaconCreateRequest(
                        b.code(), b.uuid(), b.major(), b.minor(), "Synthetisch, kein echter Beacon.")).id();
            }
            beaconService.assignBeacon(beaconId, storeId);
            changed = true;
        }
        return changed;
    }

    private boolean ensureLayout(DemoSeedData seed, UUID storeId) {
        if (layoutVersionRepository.findActiveByStoreId(storeId).isPresent()) {
            return false;
        }
        // Like the layout editor: beacon places carry only the code, the registry identity is copied from the
        // editor context. Without it readiness reports NO_BEACONS / BEACON_WITHOUT_IDENTITY.
        ObjectNode layout = seed.layout().deepCopy();
        List<LayoutDtos.EditorBeaconResponse> assigned = layoutService.getEditorContext(storeId).assignedBeacons();
        for (JsonNode element : layout.get("elements")) {
            if (!"beacon".equals(element.path("type").asText()) || element.hasNonNull("identityKey")) {
                continue;
            }
            for (LayoutDtos.EditorBeaconResponse b : assigned) {
                if (b.beaconCode().equals(element.path("beaconId").asText())) {
                    ObjectNode e = (ObjectNode) element;
                    e.put("beaconDbId", b.beaconId().toString());
                    e.put("identityKey", b.identityKey());
                    e.put("uuid", b.uuid());
                    e.put("major", b.major());
                    e.put("minor", b.minor());
                }
            }
        }
        layoutService.saveLayoutVersion(storeId, new LayoutDtos.LayoutSaveRequest(
                "SYNTHETISCH Demo-Layout", "Synthetisches Demo-Layout (Seed)", Boolean.TRUE, layout));
        return true;
    }

    private boolean lastProductsWritten;

    /** Returns false when the catalogue could not be completed (OpenSearch down, rejected rows). */
    private boolean ensureProducts(DemoSeedData seed, UUID storeId) {
        lastProductsWritten = false;
        try {
            int existing = storeProductSource.loadOwnProducts(storeId, seed.storeCode(), seed.products().size() + 1)
                    .products().size();
            if (existing >= seed.products().size()) {
                return true;
            }
        } catch (java.io.IOException | RuntimeException e) {
            LOG.warn("Demo store seed: catalogue could not be read, will retry: " + e.getMessage());
            return false;
        }
        ResolvedStore store = new ResolvedStore(storeId, seed.storeCode());
        List<Product> products = seed.products().stream().map(DemoStoreSeeder::copy).toList();
        products.forEach(p -> ProductBulkService.applyStore(p, store));
        ProductBulkService.Outcome outcome = productBulkService.writeChecked(products, store);
        CatalogBulkResult result = outcome.result();
        if (outcome.transportFailed() || result.failed() > 0 || result.unknown() > 0) {
            LOG.error("Demo store seed: catalogue write incomplete (saved " + result.saved() + " of "
                    + result.count() + "): " + result.rows().stream()
                    .filter(r -> !"saved".equals(r.status())).map(r -> r.id() + " " + r.reason())
                    .collect(Collectors.joining("; ")));
            return false;
        }
        lastProductsWritten = true;
        return true;
    }

    private static Product copy(Product p) {
        Product copy = new Product(p.getId(), p.getName(), p.getPrice(), p.getLayoutCode());
        copy.setStoreCode(p.getStoreCode());
        return copy;
    }
}
