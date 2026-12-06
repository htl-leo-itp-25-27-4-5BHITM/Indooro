package at.htl.service.route;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.util.List;
import java.util.UUID;

/** Request and response of {@code POST /api/mobile/stores/{storeId}/route-order}. */
public final class RouteOrderDtos {

    public static final String MODE_OPTIMIZED = "OPTIMIZED";
    public static final String MODE_LIST_ORDER = "LIST_ORDER";

    private RouteOrderDtos() {
    }

    public record RouteOrderStop(
            @NotBlank @Size(max = 64) String id,
            @NotBlank @Size(max = 64) String layoutCode
    ) {
    }

    /** Position in metres of the layout frame. Finiteness is checked by the service. */
    public record RouteOrderPoint(@NotNull Double x, @NotNull Double y) {
    }

    public record RouteOrderRequest(
            @NotEmpty @Size(max = 60) List<@NotNull @Valid RouteOrderStop> stops,
            @Valid RouteOrderPoint start,
            @Pattern(regexp = "OPTIMIZED|LIST_ORDER") String mode,
            Boolean includeCheckout,
            @Size(max = 64) String checkoutElementId
    ) {
    }

    /** {@code cell} is [x, y] in cell indexes; {@code fromEntrance} is true when the start cell is an entrance cell. */
    public record RouteOrderStartCell(int[] cell, boolean fromEntrance) {
    }

    /** One visit. {@code cell} and {@code legMeters} are null when no distances were computed. */
    public record RouteOrderEntry(List<String> stopIds, String elementId, int[] cell, Integer legMeters) {
    }

    public record RouteOrderCheckout(String elementId, int[] cell, Integer legMeters) {
    }

    public record RouteOrderUnreachableStop(String id, String reason) {
    }

    public record RouteOrderResponse(
            UUID storeId,
            UUID layoutId,
            String source,
            String mode,
            String fallbackReason,
            RouteOrderStartCell start,
            List<RouteOrderEntry> order,
            RouteOrderCheckout checkout,
            Integer totalMeters,
            List<RouteOrderUnreachableStop> unreachable,
            List<String> warnings,
            boolean budgetExhausted
    ) {
    }
}
