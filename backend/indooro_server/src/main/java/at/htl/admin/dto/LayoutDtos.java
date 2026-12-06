package at.htl.admin.dto;

import at.htl.admin.readiness.ReadinessDtos;
import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.databind.JsonNode;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

public final class LayoutDtos {

    private LayoutDtos() {
    }

    public record LayoutSaveRequest(
            @Size(max = 150) String layoutName,
            @Size(max = 2_000) String changeNote,
            Boolean activate,
            @NotNull JsonNode layout,
            @Valid ImportSource importSource
    ) {

        /** Request without an import source (legacy clients and every manual save). */
        public LayoutSaveRequest(String layoutName, String changeNote, Boolean activate, JsonNode layout) {
            this(layoutName, changeNote, activate, layout, null);
        }
    }

    /**
     * Provenance of a layout that was built from a floor-plan file (EP-13). The file itself is never uploaded.
     * Presence of this field forces DRAFT status; {@code PDF} stays out until the optional PDF stage exists.
     */
    public record ImportSource(
            @NotNull @Pattern(regexp = "SVG|RASTER_TRACE") String kind,
            @NotNull @Size(min = 1, max = 150) String fileName,
            @NotNull @Pattern(regexp = "^[0-9a-f]{64}$") String sha256,
            @NotNull @Min(0) Integer proposalCount,
            @NotNull @Min(0) Integer acceptedCount
    ) {
    }

    /** Audit payload of a draft saved from an import: the stored version plus where it came from. */
    public record ImportedLayoutAudit(StoreLayoutResponse layout, ImportSource importSource) {
    }

    public record StoreLayoutResponse(
            UUID layoutId,
            UUID storeId,
            Integer versionNo,
            String status,
            Instant createdAt,
            Instant activatedAt,
            JsonNode layout,
            @JsonInclude(JsonInclude.Include.NON_NULL) ReadinessDtos.ReachabilityResult reachability
    ) {

        /** Response without reachability findings (every endpoint except save and activation). */
        public StoreLayoutResponse(UUID layoutId, UUID storeId, Integer versionNo, String status, Instant createdAt,
                                   Instant activatedAt, JsonNode layout) {
            this(layoutId, storeId, versionNo, status, createdAt, activatedAt, layout, null);
        }

        public StoreLayoutResponse withReachability(ReadinessDtos.ReachabilityResult result) {
            return new StoreLayoutResponse(layoutId, storeId, versionNo, status, createdAt, activatedAt, layout, result);
        }
    }

    public record LayoutVersionSummary(
            UUID layoutId,
            Integer versionNo,
            String layoutName,
            String status,
            Instant createdAt,
            Instant activatedAt,
            String changeNote,
            String createdByLabel,
            String createdByRole,
            Integer elementCount
    ) {

        /** Summary without author, note and size (callers that predate EP-20). */
        public LayoutVersionSummary(UUID layoutId, Integer versionNo, String layoutName, String status,
                                    Instant createdAt, Instant activatedAt) {
            this(layoutId, versionNo, layoutName, status, createdAt, activatedAt, null, null, null, null);
        }
    }

    /** Optional body of the restore call; the note is appended to the generated restore note. */
    public record LayoutRestoreRequest(@Size(max = 1500) String changeNote) {
    }

    /** Optional body of the activate call (publish or rollback). Both fields are optional. */
    public record LayoutPublishRequest(@Size(max = 500) String note, UUID expectedActiveLayoutId) {
    }

    public record LayoutPublicationResponse(
            UUID publicationId,
            UUID layoutId,
            Integer versionNo,
            UUID previousLayoutId,
            Integer previousVersionNo,
            String kind,
            String note,
            String publishedByRole,
            String publishedByLabel,
            Instant publishedAt
    ) {
    }

    public record StoreEditorReference(
            UUID id,
            String storeCode,
            String name
    ) {
    }

    public record EditorBeaconResponse(
            UUID beaconId,
            String beaconCode,
            String identityKey,
            String uuid,
            Integer major,
            Integer minor
    ) {
    }

    public record EditorContextResponse(
            StoreEditorReference store,
            StoreLayoutResponse currentLayout,
            List<EditorBeaconResponse> assignedBeacons
    ) {
    }
}
