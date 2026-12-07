package at.htl.admin.dto;

import org.eclipse.microprofile.openapi.annotations.media.Schema;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

/** DTOs of store offers (admin and mobile). Offer prices are EUR with 2 decimals. */
public final class OfferDtos {

    private OfferDtos() {
    }

    /**
     * Body of POST and PUT. {@code offerPrice} is a decimal text (a JSON number is accepted too), {@code validFrom}
     * and {@code validTo} are {@code yyyy-MM-dd}; malformed values answer a reason code, not a parse error.
     */
    public record OfferRequest(
            @Schema(required = true) Integer productId,
            @Schema(required = true) String label,
            @Schema(required = true) String offerPrice,
            @Schema(required = true) String validFrom,
            @Schema(required = true) String validTo,
            String placementLayoutCode,
            Boolean routeStop
    ) {
    }

    /** Admin view. {@code state} is derived on the store-local day; {@code warnings} never block anything. */
    public record OfferResponse(
            @Schema(required = true) UUID id,
            @Schema(required = true) UUID storeId,
            @Schema(required = true) Integer productId,
            String productKey,
            String productName,
            Double regularPrice,
            @Schema(required = true) String label,
            @Schema(required = true) BigDecimal offerPrice,
            @Schema(required = true) LocalDate validFrom,
            @Schema(required = true) LocalDate validTo,
            String placementLayoutCode,
            @Schema(required = true) boolean routeStop,
            @Schema(required = true) String status,
            @Schema(required = true) String state,
            @Schema(required = true) List<String> warnings,
            Instant updatedAt
    ) {
    }

    public record OfferPage(@Schema(required = true) List<OfferResponse> content, @Schema(required = true) int page,
                            @Schema(required = true) int size, @Schema(required = true) long totalElements) {
    }

    public record MobilePlacement(String layoutCode, String shelfElementId) {
    }

    public record MobileOffer(
            UUID id,
            Integer productId,
            String productKey,
            String productName,
            Double regularPrice,
            BigDecimal offerPrice,
            String label,
            LocalDate validTo,
            MobilePlacement placement,
            boolean routeStop
    ) {
    }

    public record MobileOffersResponse(UUID storeId, LocalDate date, List<MobileOffer> offers) {
    }
}
