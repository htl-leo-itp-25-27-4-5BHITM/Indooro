package at.htl.admin.service;

import at.htl.admin.readiness.ShelfMatching;
import com.fasterxml.jackson.databind.JsonNode;

import java.util.ArrayList;
import java.util.List;

/**
 * Resolves a layout code (placement of an offer, or the layout code of its product) to a shelf element of the active
 * layout. Pure: no I/O, no layout schema change. Several matching shelves: the smallest element id in string order.
 */
public final class OfferPlacementResolver {

    public static final String NO_SHELF = "PLACEMENT_NO_SHELF";
    public static final String NO_ACTIVE_LAYOUT = "NO_ACTIVE_LAYOUT";

    private OfferPlacementResolver() {
    }

    /** Result of a resolution; {@code reason} is null when resolved. */
    public record Resolution(String layoutCode, String shelfElementId, String shelfLabel, String reason) {

        public boolean resolved() {
            return reason == null;
        }

        static Resolution failed(String reason) {
            return new Resolution(null, null, null, reason);
        }
    }

    /**
     * Same predicate as {@code StoreReadinessEvaluator.isShelf} (private there, layout lane): type is neither beacon
     * nor entrance and the category has a non-empty base. Pinned by {@code OfferShelfPredicatePinTest}.
     */
    public static boolean isShelf(JsonNode element) {
        if (element == null || !element.isObject()) {
            return false;
        }
        String type = text(element, "type");
        return !"beacon".equals(type)
                && !"entrance".equals(type)
                && ShelfMatching.categoryBase(text(element, "category")) != null;
    }

    /** Ids of all shelves of the layout (elements without id are skipped), string order. */
    public static List<String> shelfIds(JsonNode layout) {
        List<String> ids = new ArrayList<>();
        JsonNode elements = layout == null ? null : layout.get("elements");
        if (elements == null || !elements.isArray()) {
            return ids;
        }
        for (JsonNode element : elements) {
            if (isShelf(element) && text(element, "id") != null) {
                ids.add(text(element, "id"));
            }
        }
        ids.sort(String::compareTo);
        return ids;
    }

    public static Resolution resolve(JsonNode layout, String layoutCode) {
        if (layout == null || layout.isNull() || layout.isMissingNode()) {
            return Resolution.failed(NO_ACTIVE_LAYOUT);
        }
        JsonNode elements = layout.get("elements");
        if (layoutCode == null || layoutCode.isBlank() || elements == null || !elements.isArray()) {
            return Resolution.failed(NO_SHELF);
        }
        String best = null;
        String bestLabel = null;
        for (JsonNode element : elements) {
            if (!isShelf(element)) {
                continue;
            }
            String id = text(element, "id");
            if (id == null) {
                continue;
            }
            JsonNode meterNode = element.get("meter");
            Integer meter = meterNode != null && meterNode.isIntegralNumber() ? meterNode.asInt() : null;
            if (!ShelfMatching.matches(text(element, "category"), meter, layoutCode)) {
                continue;
            }
            if (best == null || id.compareTo(best) < 0) {
                best = id;
                bestLabel = text(element, "label");
            }
        }
        return best == null ? Resolution.failed(NO_SHELF) : new Resolution(layoutCode, best, bestLabel, null);
    }

    private static String text(JsonNode node, String field) {
        JsonNode value = node.get(field);
        return value == null || !value.isTextual() || value.asText().isEmpty() ? null : value.asText();
    }
}
