package at.htl.service.offline;

import at.htl.admin.entity.BeaconEntity;
import at.htl.admin.entity.RecordStatus;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.repository.BeaconAssignmentRepository;
import at.htl.admin.repository.StoreRepository;
import at.htl.admin.service.MobileStoreService;
import at.htl.service.offline.OfflinePackageBuilder.BuiltManifest;
import at.htl.service.offline.OfflinePackageBuilder.BuiltPart;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.ws.rs.NotFoundException;
import org.jboss.logging.Logger;

import java.util.List;
import java.util.Objects;
import java.util.UUID;

/**
 * Builds the offline store package of one store: layout and beacons from the database on every call, the
 * catalogue through {@link CatalogueExcerptCache}. The store rule is the layout route's: unknown or non-ACTIVE
 * stores give 404 ({@code released} is not checked).
 */
@ApplicationScoped
public class OfflinePackageService {

    private static final Logger LOG = Logger.getLogger(OfflinePackageService.class);

    @Inject
    MobileStoreService mobileStoreService;

    @Inject
    BeaconAssignmentRepository beaconAssignmentRepository;

    @Inject
    StoreRepository storeRepository;

    @Inject
    StoreCatalogueExcerptReader catalogueReader;

    @Inject
    CatalogueExcerptCache catalogueCache;

    @Inject
    ObjectMapper objectMapper;

    public BuiltManifest manifest(UUID storeId) {
        MobileStoreService.LayoutWithEtag layout = mobileStoreService.getCurrentLayoutWithEtag(storeId);
        OfflinePackageBuilder builder = new OfflinePackageBuilder(objectMapper);
        BuiltPart layoutPart = builder.layout(layout.layout());
        BuiltPart beaconsPart = beaconsPart(builder, storeId);
        BuiltPart cataloguePart = cataloguePart(builder, storeId);
        return builder.manifest(storeId, layoutPart, beaconsPart, cataloguePart);
    }

    /** @throws NotFoundException unknown store, inactive store or unknown part name */
    public BuiltPart part(UUID storeId, String part) {
        if (!OfflinePackageDtos.PART_NAMES.contains(part)) {
            throw new NotFoundException("Teil nicht gefunden.");
        }
        MobileStoreService.LayoutWithEtag layout = mobileStoreService.getCurrentLayoutWithEtag(storeId);
        OfflinePackageBuilder builder = new OfflinePackageBuilder(objectMapper);
        return switch (part) {
            case OfflinePackageDtos.PART_LAYOUT -> builder.layout(layout.layout());
            case OfflinePackageDtos.PART_BEACONS -> beaconsPart(builder, storeId);
            default -> cataloguePart(builder, storeId);
        };
    }

    private BuiltPart beaconsPart(OfflinePackageBuilder builder, UUID storeId) {
        List<BeaconEntity> beacons = beaconAssignmentRepository.listActiveByStoreId(storeId).stream()
                .map(assignment -> assignment.beacon)
                .filter(Objects::nonNull)
                .filter(beacon -> beacon.status == RecordStatus.ACTIVE)
                .toList();
        BuiltPart built = builder.beacons(storeId, beacons);
        if (built.skipped() > 0) {
            LOG.warnf("Offline package: store %s skipped %d beacons with an invalid UUID.", storeId, built.skipped());
        }
        return built;
    }

    private BuiltPart cataloguePart(OfflinePackageBuilder builder, UUID storeId) {
        StoreEntity store = storeRepository.findByIdOptional(storeId)
                .orElseThrow(() -> new NotFoundException("Filiale nicht gefunden."));
        String storeCode = store.storeCode;
        return catalogueCache.get(storeId, () -> {
            StoreCatalogueExcerptReader.Excerpt excerpt = catalogueReader.read(storeCode);
            BuiltPart built = builder.catalogue(storeId, storeCode == null ? null : storeCode.trim(),
                    excerpt.products(), excerpt.truncated());
            if (built.skipped() > 0) {
                LOG.warnf("Offline package: store %s skipped %d catalogue documents without id or name.",
                        storeId, built.skipped());
            }
            return built;
        });
    }
}
