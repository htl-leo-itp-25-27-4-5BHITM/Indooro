package at.htl.service.offline;

import at.htl.admin.dto.MobileDtos;
import at.htl.admin.entity.BeaconEntity;
import at.htl.admin.util.BeaconIdentityUtil;
import at.htl.model.Product;
import at.htl.service.ProductAvailability;
import at.htl.service.offline.OfflinePackageDtos.BeaconEntry;
import at.htl.service.offline.OfflinePackageDtos.BeaconsPart;
import at.htl.service.offline.OfflinePackageDtos.CatalogueProduct;
import at.htl.service.offline.OfflinePackageDtos.CataloguePart;
import at.htl.service.offline.OfflinePackageDtos.Manifest;
import at.htl.service.offline.OfflinePackageDtos.ManifestPart;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.UUID;

/** Pure functions from loaded data to canonical part bytes and the manifest. No I/O, no CDI. */
public class OfflinePackageBuilder {

    /**
     * One serialised part. {@code version} is the hex SHA-256 of {@code bytes}; {@code count} is null for the
     * layout; {@code skipped} counts entries left out because they were invalid (for the server log only).
     */
    public record BuiltPart(String name, byte[] bytes, String version, Integer count, boolean truncated, int skipped) {
    }

    public record BuiltManifest(Manifest manifest, byte[] bytes) {
    }

    private static final Comparator<Integer> NULLS_FIRST = Comparator.nullsFirst(Comparator.naturalOrder());
    private static final Comparator<BeaconEntry> BEACON_ORDER = Comparator
            .comparing(BeaconEntry::uuid)
            .thenComparing(BeaconEntry::major, NULLS_FIRST)
            .thenComparing(BeaconEntry::minor, NULLS_FIRST)
            .thenComparing(BeaconEntry::beaconCode, Comparator.nullsFirst(Comparator.naturalOrder()));

    private final ObjectMapper mapper;

    public OfflinePackageBuilder(ObjectMapper mapper) {
        this.mapper = mapper;
    }

    public BuiltPart layout(MobileDtos.MobileLayoutResponse layout) {
        return part(OfflinePackageDtos.PART_LAYOUT, mapper.valueToTree(layout), null, false, 0);
    }

    /** Entries whose UUID does not normalise are skipped. The caller passes only ACTIVE beacons of the store. */
    public BuiltPart beacons(UUID storeId, List<BeaconEntity> beacons) {
        List<BeaconEntry> entries = new ArrayList<>();
        int skipped = 0;
        for (BeaconEntity beacon : beacons) {
            String uuid;
            try {
                uuid = BeaconIdentityUtil.normalizeUuid(beacon.uuid);
            } catch (IllegalArgumentException e) {
                skipped++;
                continue;
            }
            entries.add(new BeaconEntry(beacon.beaconCode, uuid, beacon.major, beacon.minor));
        }
        entries.sort(BEACON_ORDER);
        return part(OfflinePackageDtos.PART_BEACONS, mapper.valueToTree(new BeaconsPart(storeId, entries)),
                entries.size(), false, skipped);
    }

    /**
     * Builds the entries from the shopper view of each stored product ({@link ProductAvailability#shopperView}, the rule
     * of the public product reads): a relocated product carries its target as {@code layoutCode}. The view neither adds
     * nor removes entries. Skips products without id or with a blank name; sorts by id; {@code truncated} is passed
     * through.
     */
    public BuiltPart catalogue(UUID storeId, String storeCode, List<Product> products, boolean truncated) {
        List<CatalogueProduct> entries = new ArrayList<>();
        int skipped = 0;
        for (Product stored : products) {
            Product product = ProductAvailability.shopperView(stored);
            if (product == null || product.getId() == null || product.getName() == null || product.getName().isBlank()) {
                skipped++;
                continue;
            }
            entries.add(new CatalogueProduct(product.getId(), product.getName(), product.getPrice(), product.getLayoutCode()));
        }
        entries.sort(Comparator.comparingInt(CatalogueProduct::id));
        return part(OfflinePackageDtos.PART_CATALOGUE,
                mapper.valueToTree(new CataloguePart(storeId, storeCode, truncated, entries)),
                entries.size(), truncated, skipped);
    }

    public BuiltManifest manifest(UUID storeId, BuiltPart layout, BuiltPart beacons, BuiltPart catalogue) {
        String text = OfflinePackageDtos.FORMAT + "\n"
                + "layout:" + layout.version() + "\n"
                + "beacons:" + beacons.version() + "\n"
                + "catalogue:" + catalogue.version() + "\n";
        String packageVersion = CanonicalJson.sha256Hex(text.getBytes(StandardCharsets.UTF_8));
        List<ManifestPart> parts = List.of(toEntry(layout), toEntry(beacons), toEntry(catalogue));
        Manifest manifest = new Manifest(OfflinePackageDtos.FORMAT, storeId, packageVersion, parts);
        return new BuiltManifest(manifest, CanonicalJson.toBytes(mapper.valueToTree(manifest)));
    }

    private static ManifestPart toEntry(BuiltPart part) {
        return new ManifestPart(part.name(), part.version(), part.bytes().length, part.count(), part.truncated());
    }

    private static BuiltPart part(String name, com.fasterxml.jackson.databind.JsonNode tree, Integer count,
                                  boolean truncated, int skipped) {
        byte[] bytes = CanonicalJson.toBytes(tree);
        return new BuiltPart(name, bytes, CanonicalJson.sha256Hex(bytes), count, truncated, skipped);
    }
}
