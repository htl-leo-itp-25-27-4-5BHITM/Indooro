package at.htl.resource.admin;

import org.eclipse.microprofile.openapi.annotations.media.Schema;
import at.htl.admin.catalogimport.ApplyRequest;
import at.htl.admin.catalogimport.ApplyResult;
import at.htl.admin.catalogimport.CatalogImportService;
import at.htl.admin.catalogimport.ImportAction;
import at.htl.admin.catalogimport.ImportException;
import at.htl.admin.catalogimport.ImportOptions;
import at.htl.admin.catalogimport.ImportRow;
import at.htl.admin.catalogimport.ImportSession;
import at.htl.admin.catalogimport.ImportSessionStore;
import at.htl.admin.catalogimport.CatalogImportPlanner;
import at.htl.admin.catalogimport.ImportSummary;
import at.htl.admin.catalogimport.IncomingRow;
import at.htl.admin.catalogimport.ProductData;
import at.htl.admin.catalogimport.RollbackResult;
import at.htl.admin.catalogimport.SessionStatus;
import at.htl.admin.service.AdminAccessService;
import at.htl.model.Product;
import at.htl.service.CatalogStoreResolver;
import at.htl.service.CatalogStoreResolver.CatalogStoreException;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.LegacyDocumentGuard;
import jakarta.annotation.security.RolesAllowed;
import jakarta.inject.Inject;
import jakarta.ws.rs.BadRequestException;
import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.DELETE;
import jakarta.ws.rs.DefaultValue;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.HeaderParam;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.QueryParam;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;
import jakarta.ws.rs.core.UriInfo;
import jakarta.ws.rs.core.Context;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;

import java.net.URI;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.regex.Pattern;

/** Server-side catalogue import sessions: preview, confirmed apply, rollback (design decision 9). */
@Path("/api/stores/{storeId}/catalog/import-sessions")
@RolesAllowed({"admin", "region-manager", "store-manager"})
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
@Tag(name = "catalog-import")
public class CatalogImportSessionResource {

    static final String IDEMPOTENT_REPLAY_HEADER = "Idempotent-Replay";
    private static final Pattern IDEMPOTENCY_KEY = Pattern.compile("[A-Za-z0-9._-]{1,100}");

    @Inject
    CatalogImportService service;

    @Inject
    CatalogStoreResolver storeResolver;

    @Inject
    AdminAccessService adminAccessService;

    @Inject
    LegacyDocumentGuard legacyDocumentGuard;

    public record CatalogImportSessionCreateRequest(String fileName, String fileSha256, @Schema(required = true) List<IncomingRow> rows, ImportOptions options) {
    }

    public record CatalogImportSessionResponse(@Schema(required = true) UUID id, @Schema(required = true) UUID storeId, String storeCode, @Schema(required = true) SessionStatus status, String fileName,
                                  String rowsSha256, ImportOptions options, ImportSummary summary,
                                  Map<String, Integer> progress, ApplyResult applyResult, RollbackResult rollbackResult,
                                 String createdBy, @Schema(required = true) Instant createdAt, Instant updatedAt, Instant appliedAt,
                                  Instant rolledBackAt, Instant expiresAt) {
    }

    public record CatalogImportRowResponse(@Schema(required = true) int rowNo, @Schema(required = true) int sourceLine, Integer productId, @Schema(required = true) ImportAction action, String reasonCode,
                              String reasonText, ProductData payload, Product before, String applyStatus,
                              String productKey, List<String> changedFields) {
    }

    public record CatalogImportRowPage(@Schema(required = true) List<CatalogImportRowResponse> items, @Schema(required = true) int page, @Schema(required = true) int size, @Schema(required = true) long total) {
    }

    @Operation(operationId = "createCatalogImportSession")
    @POST
    public Response create(@PathParam("storeId") UUID storeId,
                           @HeaderParam("Idempotency-Key") String idempotencyKey,
                           @Context UriInfo uriInfo,
                           CatalogImportSessionCreateRequest body) {
        ResolvedStore store = requireStore(storeId);
        if (idempotencyKey != null && !IDEMPOTENCY_KEY.matcher(idempotencyKey).matches()) {
            throw new BadRequestException("Idempotency-Key muss 1 bis 100 Zeichen aus A-Z, a-z, 0-9, Punkt, Unterstrich oder Bindestrich haben.");
        }
        if (body == null) {
            throw ImportException.badRequest("ROWS_MISSING", "Keine Zeilen übergeben.");
        }
        CatalogImportService.Outcome outcome = service.create(store,
                new CatalogImportService.CreateRequest(body.fileName(), body.fileSha256(), body.rows(),
                        body.options() == null ? null : body.options().publicPart()),
                idempotencyKey, adminAccessService.currentUser());
        URI location = uriInfo.getAbsolutePathBuilder().path(outcome.session().id.toString()).build();
        Response.ResponseBuilder response = outcome.replay()
                ? Response.ok(toResponse(outcome.session())).header(IDEMPOTENT_REPLAY_HEADER, "true")
                : Response.created(location).entity(toResponse(outcome.session()));
        return response.build();
    }

    @Operation(operationId = "listCatalogImportSessions")
    @GET
    public List<CatalogImportSessionResponse> list(@PathParam("storeId") UUID storeId) {
        ResolvedStore store = requireStore(storeId);
        return service.list(store.id()).stream().map(s -> toResponse(s, false)).toList();
    }

    @Operation(operationId = "getCatalogImportSession")
    @GET
    @Path("/{sessionId}")
    public CatalogImportSessionResponse get(@PathParam("storeId") UUID storeId, @PathParam("sessionId") UUID sessionId) {
        ResolvedStore store = requireStore(storeId);
        return toResponse(service.get(store.id(), sessionId));
    }

    @Operation(operationId = "listCatalogImportSessionRows")
    @GET
    @Path("/{sessionId}/rows")
    public CatalogImportRowPage rows(@PathParam("storeId") UUID storeId, @PathParam("sessionId") UUID sessionId,
                                @QueryParam("action") String action, @QueryParam("reason") String reason,
                                @QueryParam("page") @DefaultValue("0") int page,
                                @QueryParam("size") @DefaultValue("50") int size) {
        ResolvedStore store = requireStore(storeId);
        ImportAction parsed = null;
        if (action != null && !action.isBlank()) {
            try {
                parsed = ImportAction.valueOf(action.trim().toUpperCase());
            } catch (IllegalArgumentException e) {
                throw new BadRequestException("action muss NEW, CHANGED, UNCHANGED, MISSING oder REJECTED sein.");
            }
        }
        int effectiveSize = Math.min(Math.max(1, size), CatalogImportService.MAX_PAGE_SIZE);
        int effectivePage = Math.max(0, page);
        ImportSessionStore.RowPage result = service.rows(store.id(), sessionId, parsed,
                reason == null || reason.isBlank() ? null : reason.trim(), effectivePage, effectiveSize);
        return new CatalogImportRowPage(result.rows().stream().map(CatalogImportSessionResource::toRow).toList(),
                effectivePage, effectiveSize, result.total());
    }

    @Operation(operationId = "applyCatalogImportSession")
    @POST
    @Path("/{sessionId}/apply")
    public Response apply(@PathParam("storeId") UUID storeId, @PathParam("sessionId") UUID sessionId,
                          @Context UriInfo uriInfo, ApplyRequest body) {
        ResolvedStore store = requireStore(storeId);
        // Same 409 as the single upsert: the apply writes store-scoped documents, which would double the
        // legacy documents without storeCode. Checked before the worker starts, so nothing is written.
        legacyDocumentGuard.requireNoLegacyDocuments(store.storeCode());
        CatalogImportService.Outcome outcome = service.apply(store, sessionId,
                body == null ? new ApplyRequest(null, null, null, null, null) : body, adminAccessService.currentUser());
        CatalogImportSessionResponse entity = toResponse(outcome.session());
        if (outcome.replay() && outcome.session().status == SessionStatus.APPLIED) {
            return Response.ok(entity).header(IDEMPOTENT_REPLAY_HEADER, "true").build();
        }
        URI location = uriInfo.getBaseUriBuilder().path("api/stores").path(storeId.toString())
                .path("catalog/import-sessions").path(sessionId.toString()).build();
        return Response.accepted(entity).location(location).build();
    }

    @Operation(operationId = "rollbackCatalogImportSession")
    @POST
    @Path("/{sessionId}/rollback")
    public CatalogImportSessionResponse rollback(@PathParam("storeId") UUID storeId, @PathParam("sessionId") UUID sessionId) {
        ResolvedStore store = requireStore(storeId);
        return toResponse(service.rollback(store, sessionId, adminAccessService.currentUser()));
    }

    @Operation(operationId = "discardCatalogImportSession")
    @DELETE
    @Path("/{sessionId}")
    public Response discard(@PathParam("storeId") UUID storeId, @PathParam("sessionId") UUID sessionId) {
        ResolvedStore store = requireStore(storeId);
        service.discard(store.id(), sessionId, adminAccessService.currentUser());
        return Response.noContent().build();
    }

    private ResolvedStore requireStore(UUID storeId) {
        // Access first: a caller without scope gets 403 whether or not the store exists (no existence leak).
        adminAccessService.requireStoreAccess(storeId);
        try {
            return storeResolver.require(storeId.toString(), null);
        } catch (CatalogStoreException exception) {
            throw new BadRequestException(exception.getMessage());
        }
    }

    private CatalogImportSessionResponse toResponse(ImportSession s) {
        return toResponse(s, true);
    }

    private CatalogImportSessionResponse toResponse(ImportSession s, boolean withProgress) {
        boolean progress = withProgress && s.appliedAt != null;
        return new CatalogImportSessionResponse(s.id, s.storeId, s.storeCode, s.status, s.sourceFileName, s.rowsSha256, s.options,
                s.summary, progress ? service.progress(s) : null, s.applyResult, s.rollbackResult, s.createdByLabel,
                s.createdAt, s.updatedAt, s.appliedAt, s.rolledBackAt, s.expiresAt);
    }

    private static CatalogImportRowResponse toRow(ImportRow r) {
        return new CatalogImportRowResponse(r.rowNo, r.sourceLine, r.productId, r.action, r.reasonCode == null ? null : r.reasonCode.name(),
                r.reasonText, r.payload, r.before, r.applyStatus == null ? null : r.applyStatus.name(),
                r.payload == null ? null : r.payload.productKey(),
                r.action == ImportAction.CHANGED ? CatalogImportPlanner.changedFields(r.before, r.payload) : null);
    }
}
