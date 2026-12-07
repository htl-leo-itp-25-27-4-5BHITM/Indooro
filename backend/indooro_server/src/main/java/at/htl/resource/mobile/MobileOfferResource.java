package at.htl.resource.mobile;

import at.htl.admin.dto.OfferDtos.MobileOffersResponse;
import at.htl.admin.service.StoreOfferService;
import jakarta.annotation.security.PermitAll;
import jakarta.inject.Inject;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.CacheControl;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;

import java.util.UUID;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;

@PermitAll
@Path("/api/mobile/stores/{storeId}/offers")
@Produces(MediaType.APPLICATION_JSON)
@Tag(name = "mobile-offers")
public class MobileOfferResource {

    @Inject
    StoreOfferService offerService;

    @Operation(operationId = "listMobileStoreOffers",
            summary = "Offers valid today in an active, released store.")
    @GET
    public Response list(@PathParam("storeId") UUID storeId) {
        MobileOffersResponse body = offerService.listForMobile(storeId);
        CacheControl noCache = new CacheControl();
        noCache.setNoCache(true);
        return Response.ok(body).cacheControl(noCache).build();
    }
}
