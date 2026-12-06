package at.htl.admin.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class OfferPlacementResolverTest {

    private static final ObjectMapper JSON = new ObjectMapper();

    static ObjectNode el(String type, String id, String category) {
        ObjectNode node = JSON.createObjectNode();
        node.put("type", type);
        node.put("id", id);
        if (category != null) {
            node.put("category", category);
        }
        return node;
    }

    static JsonNode layout(ObjectNode... elements) {
        ObjectNode layout = JSON.createObjectNode();
        ArrayNode array = layout.putArray("elements");
        for (ObjectNode element : elements) {
            array.add(element);
        }
        return layout;
    }

    @Test
    void placementOnAnEndCapResolvesToThatShelfNotTheProductShelf() {
        JsonNode layout = layout(el("shelf", "s-1", "120/1"), el("shelf", "s-9", "520/2"));
        var placement = OfferPlacementResolver.resolve(layout, "520/2/1/1");
        assertTrue(placement.resolved());
        assertEquals("s-9", placement.shelfElementId());
        assertEquals("520/2/1/1", placement.layoutCode());
        assertEquals("s-1", OfferPlacementResolver.resolve(layout, "120/1/1/1").shelfElementId());
    }

    @Test
    void baseIsComparedExactly() {
        JsonNode layout = layout(el("shelf", "s-1", "310"));
        assertEquals("PLACEMENT_NO_SHELF", OfferPlacementResolver.resolve(layout, "31/1/1/1").reason());
        assertTrue(OfferPlacementResolver.resolve(layout, "310/1/1/1").resolved());
    }

    @Test
    void twoShelvesMatchSmallestIdInStringOrderWins() {
        JsonNode layout = layout(el("shelf", "s-b", "520/2"), el("shelf", "s-a", "520/2"));
        assertEquals("s-a", OfferPlacementResolver.resolve(layout, "520/2/1/1").shelfElementId());
    }

    @Test
    void noLayoutAndNoElements() {
        assertEquals("NO_ACTIVE_LAYOUT", OfferPlacementResolver.resolve(null, "520/2/1/1").reason());
        assertEquals("PLACEMENT_NO_SHELF", OfferPlacementResolver.resolve(JSON.createObjectNode(), "520/2/1/1").reason());
    }

    @Test
    void beaconEntranceAndCategoryLessElementsAreIgnored() {
        JsonNode layout = layout(el("beacon", "b-1", "520/2"), el("entrance", "e-1", "520/2"),
                el("wall", "w-1", null), el("shelf", "s-2", "/"));
        assertEquals("PLACEMENT_NO_SHELF", OfferPlacementResolver.resolve(layout, "520/2/1/1").reason());
        assertTrue(OfferPlacementResolver.shelfIds(layout).isEmpty());
    }

    @Test
    void badCodesAreRefused() {
        JsonNode layout = layout(el("shelf", "s-1", "520/2"));
        for (String code : new String[]{null, "", "  ", "520", "520/x/1/1", "/520/2"}) {
            assertFalse(OfferPlacementResolver.resolve(layout, code).resolved(), String.valueOf(code));
        }
    }

    @Test
    void explicitMeterOfTheElementWins() {
        ObjectNode shelf = el("shelf", "s-1", "520");
        shelf.put("meter", 3);
        JsonNode layout = layout(shelf);
        assertTrue(OfferPlacementResolver.resolve(layout, "520/3/1/1").resolved());
        assertFalse(OfferPlacementResolver.resolve(layout, "520/2/1/1").resolved());
    }
}
