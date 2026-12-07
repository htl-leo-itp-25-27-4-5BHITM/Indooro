package at.htl.resource.admin;

import jakarta.ws.rs.core.Response;
import jakarta.ws.rs.core.UriInfo;
import jakarta.ws.rs.core.Context;
import at.htl.admin.dto.LayoutDtos;
import at.htl.admin.service.StoreLayoutAdminService;
import jakarta.annotation.security.RolesAllowed;
import jakarta.inject.Inject;
import jakarta.validation.Valid;
import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.QueryParam;
import jakarta.ws.rs.core.MediaType;

import java.util.List;
import java.util.UUID;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;

@Path("/api/stores/{storeId}/layout")
@RolesAllowed({"admin", "region-manager", "store-manager", "store-editor", "store-viewer"})
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
@Tag(name = "store-layouts")
public class StoreLayoutAdminResource {

    @Inject
    StoreLayoutAdminService storeLayoutAdminService;

    @Operation(operationId = "getStoreCurrentLayout")
    @GET
    @Path("/current")
    public LayoutDtos.StoreLayoutResponse getCurrentLayout(@PathParam("storeId") UUID storeId) {
        return storeLayoutAdminService.getCurrentLayout(storeId);
    }

    @Operation(operationId = "listStoreLayoutVersions")
    @GET
    @Path("/versions")
    public List<LayoutDtos.LayoutVersionSummary> listLayoutVersions(@PathParam("storeId") UUID storeId) {
        return storeLayoutAdminService.listLayoutVersions(storeId);
    }

    @Operation(operationId = "getStoreLayoutVersion")
    @GET
    @Path("/versions/{layoutId}")
    public LayoutDtos.StoreLayoutResponse getLayoutVersion(@PathParam("storeId") UUID storeId,
                                                           @PathParam("layoutId") UUID layoutId) {
        return storeLayoutAdminService.getLayoutVersion(storeId, layoutId);
    }

    @Operation(operationId = "saveStoreLayoutVersion")
    @POST
    @Path("/versions")
    @RolesAllowed({"admin", "region-manager", "store-manager", "store-editor"})
    public Response saveLayoutVersion(@PathParam("storeId") UUID storeId,
                                      @Valid LayoutDtos.LayoutSaveRequest request,
                                      @Context UriInfo uriInfo) {
        return AdminApiSupport.created(uriInfo, storeLayoutAdminService.saveLayoutVersion(storeId, request).layoutId());
    }

    @Operation(operationId = "activateStoreLayoutVersion")
    @POST
    @Path("/versions/{layoutId}/activate")
    @RolesAllowed({"admin", "region-manager", "store-manager", "store-editor"})
    public LayoutDtos.StoreLayoutResponse activateLayoutVersion(@PathParam("storeId") UUID storeId,
                                                                @PathParam("layoutId") UUID layoutId,
                                                                @Valid LayoutDtos.LayoutPublishRequest request) {
        return storeLayoutAdminService.activateLayoutVersion(storeId, layoutId, request);
    }

    @Operation(operationId = "listStoreLayoutPublications")
    @GET
    @Path("/publications")
    public List<LayoutDtos.LayoutPublicationResponse> listPublications(@PathParam("storeId") UUID storeId,
                                                                       @QueryParam("limit") Integer limit) {
        return storeLayoutAdminService.listPublications(storeId, limit);
    }

    @Operation(operationId = "restoreStoreLayoutVersion")
    @POST
    @Path("/versions/{layoutId}/restore")
    @RolesAllowed({"admin", "region-manager", "store-manager", "store-editor"})
    public Response restoreLayoutVersion(@PathParam("storeId") UUID storeId,
                                         @PathParam("layoutId") UUID layoutId,
                                         @Valid LayoutDtos.LayoutRestoreRequest request,
                                         @Context UriInfo uriInfo) {
        LayoutDtos.StoreLayoutResponse response = storeLayoutAdminService.restoreLayoutVersion(storeId, layoutId, request);
        // Location is the new version, not the restore path (AdminApiSupport.created would append to it).
        return Response.created(uriInfo.getAbsolutePath().resolve("../" + response.layoutId()))
                .entity(response).build();
    }

    @Operation(operationId = "getStoreEditorContext")
    @GET
    @Path("/editor-context")
    public LayoutDtos.EditorContextResponse getEditorContext(@PathParam("storeId") UUID storeId) {
        return storeLayoutAdminService.getEditorContext(storeId);
    }
}
