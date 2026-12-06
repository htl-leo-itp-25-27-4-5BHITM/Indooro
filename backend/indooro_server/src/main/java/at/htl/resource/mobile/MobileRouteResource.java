package at.htl.resource.mobile;

import at.htl.service.route.RouteOrderDtos;
import at.htl.service.route.ShoppingRouteOrderService;
import jakarta.annotation.security.PermitAll;
import jakarta.inject.Inject;
import jakarta.validation.Valid;
import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.MediaType;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;

import java.util.UUID;

/**
 * Order of shopping-list stops as a tour on the walkable graph of the current layout. Stateless: the request body
 * (layout codes, start point) is neither stored nor logged.
 */
@PermitAll
@Path("/api/mobile/stores")
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
@Tag(name = "mobile-stores")
public class MobileRouteResource {

    @Inject
    ShoppingRouteOrderService shoppingRouteOrderService;

    @Operation(operationId = "postMobileRouteOrder")
    @POST
    @Path("/{storeId}/route-order")
    public RouteOrderDtos.RouteOrderResponse routeOrder(@PathParam("storeId") UUID storeId,
                                                        @Valid RouteOrderDtos.RouteOrderRequest request) {
        return shoppingRouteOrderService.order(storeId, request);
    }
}
