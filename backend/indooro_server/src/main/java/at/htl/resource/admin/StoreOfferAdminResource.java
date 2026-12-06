package at.htl.resource.admin;

import at.htl.admin.dto.OfferDtos.OfferPage;
import at.htl.admin.dto.OfferDtos.OfferRequest;
import at.htl.admin.dto.OfferDtos.OfferResponse;
import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.StoreOfferService;
import jakarta.annotation.security.RolesAllowed;
import jakarta.inject.Inject;
import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.DefaultValue;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.PUT;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.QueryParam;
import jakarta.ws.rs.core.Context;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;
import jakarta.ws.rs.core.UriInfo;

import java.util.UUID;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;

@Path("/api/stores/{storeId}/offers")
@RolesAllowed({"admin", "region-manager", "store-manager"})
@Produces(MediaType.APPLICATION_JSON)
@Tag(name = "store-offers")
public class StoreOfferAdminResource {

    @Inject
    StoreOfferService offerService;

    @Inject
    AdminAccessService adminAccessService;

    @Operation(operationId = "listStoreOffers")
    @GET
    public OfferPage list(@PathParam("storeId") UUID storeId,
                          @QueryParam("state") @DefaultValue("all") String state,
                          @QueryParam("page") @DefaultValue("0") int page,
                          @QueryParam("size") @DefaultValue("50") int size) {
        adminAccessService.requireStoreAccess(storeId);
        return offerService.list(storeId, state, page, size);
    }

    @Operation(operationId = "createStoreOffer")
    @POST
    @Consumes(MediaType.APPLICATION_JSON)
    public Response create(@PathParam("storeId") UUID storeId, OfferRequest request, @Context UriInfo uriInfo) {
        adminAccessService.requireStoreAccess(storeId);
        OfferResponse created = offerService.create(storeId, requireBody(request));
        return Response.created(uriInfo.getAbsolutePathBuilder().path(created.id().toString()).build())
                .entity(created).build();
    }

    @Operation(operationId = "updateStoreOffer")
    @PUT
    @Consumes(MediaType.APPLICATION_JSON)
    @Path("/{offerId}")
    public OfferResponse update(@PathParam("storeId") UUID storeId, @PathParam("offerId") UUID offerId,
                                OfferRequest request) {
        adminAccessService.requireStoreAccess(storeId);
        return offerService.update(storeId, offerId, requireBody(request));
    }

    @Operation(operationId = "withdrawStoreOffer")
    @POST
    @Path("/{offerId}/withdraw")
    public OfferResponse withdraw(@PathParam("storeId") UUID storeId, @PathParam("offerId") UUID offerId) {
        adminAccessService.requireStoreAccess(storeId);
        return offerService.withdraw(storeId, offerId);
    }

    private static OfferRequest requireBody(OfferRequest request) {
        if (request == null) {
            throw new ApiException(ApiErrorCode.BAD_REQUEST, "Anfrage ohne Inhalt.", Response.Status.BAD_REQUEST);
        }
        return request;
    }
}
