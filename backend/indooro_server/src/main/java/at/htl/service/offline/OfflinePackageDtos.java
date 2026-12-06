package at.htl.service.offline;

import com.fasterxml.jackson.annotation.JsonInclude;
import org.eclipse.microprofile.openapi.annotations.media.Schema;

import java.util.List;
import java.util.UUID;

/** Wire records of the offline store package (format {@value #FORMAT}). */
public final class OfflinePackageDtos {

    public static final String FORMAT = "indooro-offline-store-package/1";
    public static final String PART_LAYOUT = "layout";
    public static final String PART_BEACONS = "beacons";
    public static final String PART_CATALOGUE = "catalogue";
    /** Fixed part order of the manifest. */
    public static final List<String> PART_NAMES = List.of(PART_LAYOUT, PART_BEACONS, PART_CATALOGUE);

    private OfflinePackageDtos() {
    }

    @Schema(name = "OfflinePackageManifest")
    public record Manifest(String format, UUID storeId, String packageVersion, List<ManifestPart> parts) {
    }

    /** {@code count} is null for the layout part. */
    @JsonInclude(JsonInclude.Include.ALWAYS)
    @Schema(name = "OfflinePackageManifestPart")
    public record ManifestPart(String name, String version, int bytes, Integer count, boolean truncated) {
    }

    @Schema(name = "OfflineBeaconsPart")
    public record BeaconsPart(UUID storeId, List<BeaconEntry> beacons) {
    }

    @Schema(name = "OfflineBeaconEntry")
    public record BeaconEntry(String beaconCode, String uuid, Integer major, Integer minor) {
    }

    @Schema(name = "OfflineCataloguePart")
    public record CataloguePart(UUID storeId, String storeCode, boolean truncated, List<CatalogueProduct> products) {
    }

    @Schema(name = "OfflineCatalogueProduct")
    public record CatalogueProduct(int id, String name, Double price, String layoutCode) {
    }
}
