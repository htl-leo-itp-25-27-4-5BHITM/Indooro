package at.htl.resource.admin;

import at.htl.admin.dto.AuditEventDtos;
import at.htl.admin.service.AuditEventService;
import jakarta.annotation.security.RolesAllowed;
import jakarta.inject.Inject;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.QueryParam;
import jakarta.ws.rs.core.MediaType;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;

import java.util.UUID;

/** Scoped read access to the audit trail: admin all, region manager the region, store manager the store. */
@Path("/api/admin/audit-events")
@RolesAllowed({"admin", "region-manager", "store-manager"})
@Produces(MediaType.APPLICATION_JSON)
@Tag(name = "admin-logs")
public class AuditEventResource {

    @Inject
    AuditEventService auditEventService;

    @Operation(operationId = "listAuditEvents")
    @GET
    public AuditEventDtos.AuditEventPage listAuditEvents(@QueryParam("storeId") UUID storeId,
                                                         @QueryParam("regionId") UUID regionId,
                                                         @QueryParam("entityType") String entityType,
                                                         @QueryParam("action") String action,
                                                         @QueryParam("actor") String actor,
                                                         @QueryParam("from") String from,
                                                         @QueryParam("to") String to,
                                                         @QueryParam("limit") Integer limit,
                                                         @QueryParam("cursor") String cursor) {
        return auditEventService.list(storeId, regionId, entityType, action, actor, from, to, limit, cursor);
    }

    @Operation(operationId = "getAuditEvent")
    @GET
    @Path("/{id}")
    public AuditEventDtos.AuditEventDetail getAuditEvent(@PathParam("id") UUID id) {
        return auditEventService.get(id);
    }
}
