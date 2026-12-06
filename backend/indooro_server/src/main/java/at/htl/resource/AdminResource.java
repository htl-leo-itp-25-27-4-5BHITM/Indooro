package at.htl.resource;

import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.AuditLogService;
import at.htl.admin.util.AuditEntityIds;
import at.htl.resource.admin.ApiErrorCode;
import at.htl.resource.admin.ApiException;
import at.htl.service.OpenSearchService;
import jakarta.annotation.security.RolesAllowed;
import jakarta.inject.Inject;
import jakarta.ws.rs.*;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;
import org.jboss.logging.Logger;

import java.io.IOException;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;

@Path("/api/admin")
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
@Tag(name = "maintenance")
public class AdminResource {

    private static final Logger LOG = Logger.getLogger(AdminResource.class);

    @Inject
    OpenSearchService openSearchService;

    @Inject
    AdminAccessService adminAccessService;

    @Inject
    AuditLogService auditLogService;

    /**
     * Erstellt den Index
     * POST /api/admin/index/create
     */
    @Operation(operationId = "createProductIndex")
    @POST
    @Path("/index/create")
    @RolesAllowed("admin")
    public Response createIndex() {
        adminAccessService.requireAdmin();
        try {
            openSearchService.createIndex();
            auditIndex("CREATE", "Produktindex angelegt");
            return Response.ok("{\"message\": \"Index created successfully\"}").build();
        } catch (IOException e) {
            LOG.error("Error creating index", e);
            throw new ApiException(ApiErrorCode.CATALOG_UNAVAILABLE, "OpenSearch ist nicht erreichbar.", e, Response.Status.SERVICE_UNAVAILABLE);
        }
    }

    /**
     * Zustand der Suchindizes: Alias-Ziel, Versionsindizes mit Dokumentzahl. Nur lesend.
     * GET /api/admin/index
     */
    @Operation(operationId = "getProductIndexOverview")
    @GET
    @Path("/index")
    @RolesAllowed("admin")
    public Response indexOverview() {
        adminAccessService.requireAdmin();
        try {
            return Response.ok(openSearchService.describeIndices()).build();
        } catch (IOException e) {
            LOG.error("Error reading index overview", e);
            throw new ApiException(ApiErrorCode.CATALOG_UNAVAILABLE, "OpenSearch ist nicht erreichbar.", e, Response.Status.SERVICE_UNAVAILABLE);
        }
    }

    /**
     * Löscht den Index
     * DELETE /api/admin/index
     */
    @Operation(operationId = "deleteProductIndex")
    @DELETE
    @Path("/index")
    @RolesAllowed("admin")
    public Response deleteIndex() {
        adminAccessService.requireAdmin();
        try {
            openSearchService.deleteIndex();
            auditIndex("DELETE", "Produktindex gelöscht");
            return Response.ok("{\"message\": \"Index deleted successfully\"}").build();
        } catch (IOException e) {
            LOG.error("Error deleting index", e);
            throw new ApiException(ApiErrorCode.CATALOG_UNAVAILABLE, "OpenSearch ist nicht erreichbar.", e, Response.Status.SERVICE_UNAVAILABLE);
        }
    }

    /**
     * Kopiert die Produkte in den naechsten Versionsindex (products_vN). Loescht nichts.
     * POST /api/admin/index/reindex
     */
    @Operation(operationId = "reindexProducts")
    @POST
    @Path("/index/reindex")
    @RolesAllowed("admin")
    public Response reindexProducts() {
        adminAccessService.requireAdmin();
        try {
            Object result = openSearchService.reindexProducts();
            auditIndex("REINDEX", "Produkte in neuen Versionsindex kopiert");
            return Response.ok(result).build();
        } catch (IOException e) {
            LOG.error("Error reindexing products", e);
            throw new WebApplicationException("Reindex fehlgeschlagen: OpenSearch nicht erreichbar oder Fehler beim Kopieren.",
                    e, Response.Status.INTERNAL_SERVER_ERROR);
        }
    }

    /**
     * Schaltet den Produkt-Alias atomar auf einen Versionsindex um. Loescht keinen Index.
     * Weichen die Dokumentzahlen von Quelle und Ziel ab, antwortet der Endpunkt mit 409, ausser mit force=true.
     * POST /api/admin/index/activate?index=products_vN[&amp;force=true]
     */
    @Operation(operationId = "activateProductIndex")
    @POST
    @Path("/index/activate")
    @RolesAllowed("admin")
    public Response activateIndex(@QueryParam("index") String index,
                                  @QueryParam("force") @DefaultValue("false") boolean force) {
        adminAccessService.requireAdmin();
        try {
            Object result = openSearchService.activateIndex(index, force);
            auditIndex("ACTIVATE", "Produktindex " + index + " aktiviert" + (force ? " (force)" : ""));
            return Response.ok(result).build();
        } catch (IOException e) {
            LOG.error("Error activating index " + index, e);
            throw new WebApplicationException("Alias-Umschaltung fehlgeschlagen: OpenSearch nicht erreichbar oder Fehler beim Schreiben der Aliase.",
                    e, Response.Status.INTERNAL_SERVER_ERROR);
        }
    }

    /**
     * Health Check
     * GET /api/admin/health
     */
    @Operation(operationId = "adminHealth")
    @GET
    @Path("/health")
    @RolesAllowed("admin")
    public Response health() {
        return Response.ok("{\"status\": \"UP\"}").build();
    }

    /** Audit entry for an index operation. OpenSearch is not part of a database transaction: a failure is logged only. */
    private void auditIndex(String action, String summary) {
        try {
            auditLogService.logByAdmin(adminAccessService.currentUser(), "SEARCH_INDEX", AuditEntityIds.searchIndex(),
                    action, summary, null, null);
        } catch (RuntimeException exception) {
            LOG.error("Audit-Eintrag fuer Suchindex-Operation konnte nicht geschrieben werden", exception);
        }
    }
}
