package at.htl.resource.admin;

import jakarta.ws.rs.core.Response;
import jakarta.ws.rs.core.UriInfo;
import jakarta.ws.rs.core.Context;
import at.htl.admin.dto.CommonDtos;
import at.htl.admin.dto.StoreDtos;
import at.htl.admin.service.StoreAdminService;
import jakarta.annotation.security.RolesAllowed;
import jakarta.inject.Inject;
import jakarta.validation.Valid;
import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.DefaultValue;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.PATCH;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.PUT;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.QueryParam;
import jakarta.ws.rs.core.MediaType;

import java.util.UUID;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;

@Path("/api/stores")
@RolesAllowed({"admin", "region-manager", "store-manager", "store-editor", "store-viewer"})
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
@Tag(name = "stores")
public class StoreAdminResource extends AdminApiSupport {

    @Inject
    StoreAdminService storeAdminService;

    @Operation(operationId = "listStores")
    @GET
    public CommonDtos.PageResponse<StoreDtos.StoreSummaryResponse> listStores(@QueryParam("query") String query,
                                                                              @QueryParam("regionId") UUID regionId,
                                                                              @QueryParam("status") String status,
                                                                              @QueryParam("hasActiveLayout") Boolean hasActiveLayout,
                                                                              @QueryParam("sort") String sort,
                                                                              @QueryParam("page") @DefaultValue("0") int page,
                                                                              @QueryParam("size") @DefaultValue("20") int size) {
        return storeAdminService.listStores(
                query,
                regionId,
                parseStatus(status),
                hasActiveLayout,
                sort,
                normalizePage(page),
                normalizeSize(size)
        );
    }

    @Operation(operationId = "createStore")
    @POST
    @RolesAllowed({"admin", "region-manager"})
    public Response createStore(@Valid StoreDtos.StoreUpsertRequest request, @Context UriInfo uriInfo) {
        return created(uriInfo, storeAdminService.createStore(request).id());
    }

    @Operation(operationId = "getStore")
    @GET
    @Path("/{storeId}")
    public StoreDtos.StoreDetailResponse getStore(@PathParam("storeId") UUID storeId) {
        return storeAdminService.getStore(storeId);
    }

    @Operation(operationId = "updateStore")
    @PUT
    @Path("/{storeId}")
    @RolesAllowed({"admin", "region-manager", "store-manager"})
    public StoreDtos.StoreDetailResponse updateStore(@PathParam("storeId") UUID storeId,
                                                     @Valid StoreDtos.StoreUpsertRequest request) {
        return storeAdminService.updateStore(storeId, request);
    }

    @Operation(operationId = "archiveStore")
    @PATCH
    @Path("/{storeId}/archive")
    @RolesAllowed({"admin", "region-manager", "store-manager"})
    public StoreDtos.StoreDetailResponse archiveStore(@PathParam("storeId") UUID storeId) {
        return storeAdminService.archiveStore(storeId);
    }

    @Operation(operationId = "releaseStore")
    @PATCH
    @Path("/{storeId}/release")
    @RolesAllowed("admin")
    public StoreDtos.StoreDetailResponse releaseStore(@PathParam("storeId") UUID storeId) {
        return storeAdminService.releaseStore(storeId);
    }

    @Operation(operationId = "withdrawStore")
    @PATCH
    @Path("/{storeId}/withdraw")
    @RolesAllowed("admin")
    public StoreDtos.StoreDetailResponse withdrawStore(@PathParam("storeId") UUID storeId) {
        return storeAdminService.withdrawStore(storeId);
    }

    @Operation(operationId = "getStoreAudit")
    @GET
    @Path("/{storeId}/audit")
    public StoreDtos.StoreAuditResponse getStoreAudit(@PathParam("storeId") UUID storeId) {
        return new StoreDtos.StoreAuditResponse(storeId, storeAdminService.getStoreAudit(storeId));
    }

    @Operation(operationId = "getStoreBeacons")
    @GET
    @Path("/{storeId}/beacons")
    public Object getStoreBeacons(@PathParam("storeId") UUID storeId) {
        return storeAdminService.getStoreBeacons(storeId);
    }
}
