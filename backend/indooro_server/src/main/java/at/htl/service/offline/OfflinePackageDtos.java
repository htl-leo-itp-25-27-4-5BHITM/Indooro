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
    public record Manifest(@Schema(required = true) String format, @Schema(required = true) UUID storeId, @Schema(required = true) String packageVersion, @Schema(required = true) List<ManifestPart> parts) {
    }

    /** {@code count} is null for the layout part. */
    @JsonInclude(JsonInclude.Include.ALWAYS)
    @Schema(name = "OfflinePackageManifestPart")
    public record ManifestPart(@Schema(required = true) String name, @Schema(required = true) String version, @Schema(required = true) int bytes, @Schema(required = true) Integer count, @Schema(required = true) boolean truncated) {
    }

    @Schema(name = "OfflineBeaconsPart")
    public record BeaconsPart(@Schema(required = true) UUID storeId, @Schema(required = true) List<BeaconEntry> beacons) {
    }

    @Schema(name = "OfflineBeaconEntry")
    public record BeaconEntry(@Schema(required = true) String beaconCode, @Schema(required = true) String uuid, @Schema(required = true) Integer major, @Schema(required = true) Integer minor) {
    }

    @Schema(name = "OfflineCataloguePart")
    public record CataloguePart(@Schema(required = true) UUID storeId, @Schema(required = true) String storeCode, @Schema(required = true) boolean truncated, @Schema(required = true) List<CatalogueProduct> products) {
    }

    @Schema(name = "OfflineCatalogueProduct")
    public record CatalogueProduct(@Schema(required = true) int id, @Schema(required = true) String name, @Schema(required = true) Double price, @Schema(required = true) String layoutCode) {
    }
}
