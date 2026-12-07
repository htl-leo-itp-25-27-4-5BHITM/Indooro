package at.htl.resource.admin;

import at.htl.admin.catalogimport.CatalogImportService;
import at.htl.admin.catalogimport.ImportException;
import at.htl.admin.catalogimport.ImportSession;
import at.htl.admin.catalogimport.belegplan.BelegplanImportService;
import at.htl.admin.service.AdminAccessService;
import at.htl.service.CatalogStoreResolver;
import at.htl.service.CatalogStoreResolver.CatalogStoreException;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.PdfImportService.ParseReport;
import at.htl.service.PdfInputException;
import jakarta.annotation.security.RolesAllowed;
import jakarta.inject.Inject;
import jakarta.ws.rs.BadRequestException;
import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.Context;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;
import jakarta.ws.rs.core.UriInfo;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.media.Schema;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;
import org.jboss.resteasy.reactive.RestForm;
import org.jboss.resteasy.reactive.multipart.FileUpload;

import java.io.IOException;
import java.net.URI;
import java.nio.file.Files;
import java.util.UUID;

/** Belegplan PDF to catalogue import session (add-belegplan-pdf-catalog-import). Same roles and scope as the sessions. */
@Path("/api/stores/{storeId}/catalog/import-sessions")
@RolesAllowed({"admin", "region-manager", "store-manager"})
@Produces(MediaType.APPLICATION_JSON)
@Tag(name = "catalog-import")
public class BelegplanImportResource {

    @Inject
    BelegplanImportService service;

    @Inject
    CatalogImportService sessions;

    @Inject
    CatalogStoreResolver storeResolver;

    @Inject
    AdminAccessService adminAccessService;

    public record BelegplanParseResponse(@Schema(required = true) CatalogImportSessionResource.CatalogImportSessionResponse session,
                                         @Schema(required = true) ParseReport report) {
    }

    @Operation(operationId = "createBelegplanImportSession")
    @POST
    @Path("/belegplan")
    @Consumes(MediaType.MULTIPART_FORM_DATA)
    public Response create(@PathParam("storeId") UUID storeId, @Context UriInfo uriInfo,
                           @RestForm("file") FileUpload file, @RestForm("prices") FileUpload prices) {
        ResolvedStore store = requireStore(storeId);
        if (file == null || file.uploadedFile() == null || !Files.exists(file.uploadedFile())) {
            throw new BadRequestException("Keine Datei hochgeladen");
        }
        BelegplanImportService.Result result;
        try {
            byte[] pdf = Files.readAllBytes(file.uploadedFile());
            byte[] priceList = prices == null || prices.uploadedFile() == null ? null : Files.readAllBytes(prices.uploadedFile());
            result = service.create(store, file.fileName(), pdf, priceList, adminAccessService.currentUser());
        } catch (PdfInputException tooBig) {
            throw new BadRequestException(tooBig.getMessage());
        } catch (IOException e) {
            throw new jakarta.ws.rs.InternalServerErrorException("Upload konnte nicht gelesen werden", e);
        }
        ImportSession session = result.session();
        BelegplanParseResponse body = new BelegplanParseResponse(toResponse(session), result.report());
        if (result.replay()) {
            return Response.ok(body).header(CatalogImportSessionResource.IDEMPOTENT_REPLAY_HEADER, "true").build();
        }
        URI location = uriInfo.getBaseUriBuilder().path("api/stores").path(storeId.toString())
                .path("catalog/import-sessions").path(session.id.toString()).build();
        return Response.created(location).entity(body).build();
    }

    @Operation(operationId = "getBelegplanImportReport")
    @GET
    @Path("/{sessionId}/belegplan-report")
    public ParseReport report(@PathParam("storeId") UUID storeId, @PathParam("sessionId") UUID sessionId) {
        ResolvedStore store = requireStore(storeId);
        sessions.get(store.id(), sessionId); // 404 SESSION_NOT_FOUND for sessions of other stores
        return service.report(sessionId);
    }

    private static CatalogImportSessionResource.CatalogImportSessionResponse toResponse(ImportSession s) {
        return new CatalogImportSessionResource.CatalogImportSessionResponse(s.id, s.storeId, s.storeCode, s.status,
                s.sourceFileName, s.rowsSha256, s.options, s.summary, null, s.applyResult, s.rollbackResult, s.createdByLabel,
                s.createdAt, s.updatedAt, s.appliedAt, s.rolledBackAt, s.expiresAt);
    }

    private ResolvedStore requireStore(UUID storeId) {
        adminAccessService.requireStoreAccess(storeId);
        try {
            return storeResolver.require(storeId.toString(), null);
        } catch (CatalogStoreException exception) {
            throw new BadRequestException(exception.getMessage());
        }
    }
}
