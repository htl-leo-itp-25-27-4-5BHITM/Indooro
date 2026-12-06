package at.htl.service;

import at.htl.model.Product;

import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.function.Predicate;

/**
 * Availability and temporary relocation of a product (design of add-product-availability-and-relocation). Pure, no CDI,
 * so shopper paths, the admin endpoint and later offers share one rule set.
 *
 * <p>Stored fields: {@code availability} ({@code UNAVAILABLE} or {@code RELOCATED}; absent = available),
 * {@code availabilityReason}, {@code relocatedLayoutCode}, {@code availabilityUpdatedAt}.
 */
public final class ProductAvailability {

    public static final String FIELD_AVAILABILITY = "availability";
    public static final String FIELD_REASON = "availabilityReason";
    public static final String FIELD_TARGET = "relocatedLayoutCode";
    public static final String FIELD_UPDATED_AT = "availabilityUpdatedAt";
    public static final java.util.List<String> FIELDS =
            java.util.List.of(FIELD_AVAILABILITY, FIELD_REASON, FIELD_TARGET, FIELD_UPDATED_AT);

    public enum Status { AVAILABLE, UNAVAILABLE, RELOCATED }

    public enum Reason { OUT_OF_STOCK, DISCONTINUED }

    /** One item of the availability request, already addressed to a product (id resolution is not part of this class). */
    public record ChangeRequest(String availability, String reason, String relocatedLayoutCode) {
    }

    /**
     * Outcome of {@link #validate}. {@code partialDocument} is set when ok (all four fields, null = remove);
     * otherwise {@code reasonCode} and {@code germanText} are set.
     */
    public record Change(Map<String, Object> partialDocument, String reasonCode, String germanText) {
        public boolean ok() {
            return reasonCode == null;
        }
    }

    private ProductAvailability() {
    }

    /** Status of a stored product; null, blank and unknown values count as AVAILABLE. */
    public static Status statusOf(Product product) {
        String raw = product == null ? null : product.getAvailability();
        if (raw == null) {
            return Status.AVAILABLE;
        }
        return switch (raw.trim()) {
            case "UNAVAILABLE" -> Status.UNAVAILABLE;
            case "RELOCATED" -> Status.RELOCATED;
            default -> Status.AVAILABLE;
        };
    }

    public static boolean isUnavailable(Product product) {
        return statusOf(product) == Status.UNAVAILABLE;
    }

    /**
     * View for shoppers: a RELOCATED product with a target carries the target as {@code layoutCode} (and no
     * {@code relocatedLayoutCode}); a RELOCATED product without target is damaged data and shown as available at home;
     * UNAVAILABLE keeps its home code. Returns a copy for every product that changes, the input is never mutated.
     */
    public static Product shopperView(Product product) {
        if (product == null) {
            return null;
        }
        Status status = statusOf(product);
        if (status == Status.AVAILABLE) {
            if (product.getAvailability() == null && product.getAvailabilityReason() == null
                    && product.getRelocatedLayoutCode() == null && product.getAvailabilityUpdatedAt() == null) {
                return product;
            }
            Product copy = copyOf(product);
            clearAvailability(copy);
            return copy;
        }
        if (status == Status.UNAVAILABLE) {
            return product;
        }
        String target = product.getRelocatedLayoutCode();
        Product copy = copyOf(product);
        if (target == null || target.isBlank()) {
            clearAvailability(copy);
            return copy;
        }
        copy.setLayoutCode(target.trim());
        copy.setRelocatedLayoutCode(null);
        return copy;
    }

    /**
     * Checks one item. {@code currentLayoutCode} is the home shelf (target must differ), {@code targetValid} tells
     * whether a relocation target is acceptable (layout check of the caller, so this class stays pure).
     */
    public static Change validate(ChangeRequest request, String currentLayoutCode, Predicate<String> targetValid,
                                  Instant now) {
        String statusText = trimToNull(request == null ? null : request.availability());
        Status status = parseStatus(statusText);
        if (status == null) {
            return refused("AVAILABILITY_INVALID", "Verfügbarkeit muss AVAILABLE, UNAVAILABLE oder RELOCATED sein.");
        }
        String reasonText = trimToNull(request.reason());
        String target = trimToNull(request.relocatedLayoutCode());
        Map<String, Object> doc = new LinkedHashMap<>();
        switch (status) {
            case AVAILABLE -> {
                if (reasonText != null) {
                    return refused("REASON_NOT_ALLOWED", "Ein Grund ist nur bei UNAVAILABLE erlaubt.");
                }
                if (target != null) {
                    return refused("TARGET_NOT_ALLOWED", "Ein Zielregal ist nur bei RELOCATED erlaubt.");
                }
                doc.put(FIELD_AVAILABILITY, null);
                doc.put(FIELD_REASON, null);
                doc.put(FIELD_TARGET, null);
                doc.put(FIELD_UPDATED_AT, null);
                return new Change(doc, null, null);
            }
            case UNAVAILABLE -> {
                if (target != null) {
                    return refused("TARGET_NOT_ALLOWED", "Ein Zielregal ist nur bei RELOCATED erlaubt.");
                }
                Reason reason = parseReason(reasonText);
                if (reason == null) {
                    return refused("REASON_REQUIRED", "Grund OUT_OF_STOCK oder DISCONTINUED ist erforderlich.");
                }
                doc.put(FIELD_AVAILABILITY, Status.UNAVAILABLE.name());
                doc.put(FIELD_REASON, reason.name());
                doc.put(FIELD_TARGET, null);
            }
            case RELOCATED -> {
                if (reasonText != null) {
                    return refused("REASON_NOT_ALLOWED", "Ein Grund ist nur bei UNAVAILABLE erlaubt.");
                }
                if (target == null) {
                    return refused("TARGET_REQUIRED", "Zielregal (relocatedLayoutCode) ist erforderlich.");
                }
                if (targetValid != null && !targetValid.test(target)) {
                    return refused("TARGET_INVALID", "Zielregal \"" + target + "\" ist kein gültiger Layout-Code des Marktes.");
                }
                if (currentLayoutCode != null && currentLayoutCode.trim().equals(target)) {
                    return refused("TARGET_SAME_AS_HOME", "Zielregal entspricht dem Stammregal des Produkts.");
                }
                doc.put(FIELD_AVAILABILITY, Status.RELOCATED.name());
                doc.put(FIELD_REASON, null);
                doc.put(FIELD_TARGET, target);
            }
        }
        doc.put(FIELD_UPDATED_AT, (now == null ? Instant.now() : now).toString());
        return new Change(doc, null, null);
    }

    private static Status parseStatus(String text) {
        if (text == null) {
            return null;
        }
        try {
            return Status.valueOf(text.toUpperCase(Locale.ROOT));
        } catch (IllegalArgumentException unknown) {
            return null;
        }
    }

    private static Reason parseReason(String text) {
        if (text == null) {
            return null;
        }
        try {
            return Reason.valueOf(text.toUpperCase(Locale.ROOT));
        } catch (IllegalArgumentException unknown) {
            return null;
        }
    }

    private static Change refused(String code, String text) {
        return new Change(null, code, text);
    }

    private static String trimToNull(String value) {
        if (value == null || value.isBlank()) {
            return null;
        }
        return value.trim();
    }

    private static void clearAvailability(Product product) {
        product.setAvailability(null);
        product.setAvailabilityReason(null);
        product.setRelocatedLayoutCode(null);
        product.setAvailabilityUpdatedAt(null);
    }

    private static Product copyOf(Product source) {
        Product copy = new Product(source.getId(), source.getName(), source.getPrice(), source.getLayoutCode(),
                source.getStoreId(), source.getStoreCode());
        copy.setProductKey(source.getProductKey());
        copy.setAvailability(source.getAvailability());
        copy.setAvailabilityReason(source.getAvailabilityReason());
        copy.setRelocatedLayoutCode(source.getRelocatedLayoutCode());
        copy.setAvailabilityUpdatedAt(source.getAvailabilityUpdatedAt());
        return copy;
    }
}
