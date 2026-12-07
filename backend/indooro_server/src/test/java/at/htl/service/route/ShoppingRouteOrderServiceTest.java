package at.htl.service.route;

import at.htl.service.route.RouteOrderDtos.RouteOrderPoint;
import at.htl.service.route.RouteOrderDtos.RouteOrderRequest;
import at.htl.service.route.RouteOrderDtos.RouteOrderResponse;
import at.htl.service.route.RouteOrderDtos.RouteOrderStop;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.ws.rs.BadRequestException;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Layout-code resolution, start and checkout handling and the data-case answers of the service core. */
class ShoppingRouteOrderServiceTest {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final Path ROOT = Path.of("../..");
    private static final List<String> LAYOUTS = List.of(
            "backend/indooro_server/src/main/resources/default-layout.json",
            "backend/indooro_server/src/test/resources/catalog-import/layout-small.json",
            "docs/pilot-readiness/kit/spar-markt/spar-markt-layout.json",
            "docs/pilot-readiness/kit/demo/demo-layout.json",
            "swift/indooro-EinkaeuferFinal/Fixtures/store-layout-current.json",
            "swift/indooro-EinkaeuferFinal/Fixtures/store-layout-rotated-shelf-no-label.json",
            "swift/indooro-EinkaeuferFinal/Fixtures/Layouts/layout-demosupermarkt.json",
            "admin-ui/src/editor/fixtures/store-layout.json",
            "app/launch_supermarkt/SparSupermarkt_Posttrasse_layout.json",
            "scripts/field/fixtures/synthetic/layout-spar-leonding-002.json",
            "scripts/pilot-data/fixtures/layout-mini.json");

    private static final String ROOM = """
            {"gridSize":{"width":10,"height":4},"elements":[
              {"id":"e","type":"entrance","x":0,"y":3,"width":1,"height":1},
              {"id":"s1","type":"shelf","x":8,"y":1,"width":1,"height":1,"category":"101/1"},
              {"id":"s2","type":"shelf","x":2,"y":1,"width":1,"height":1,"category":"102/1"},
              {"id":"s2b","type":"shelf","x":5,"y":1,"width":1,"height":1,"category":"102/1"},
              {"id":"s31","type":"shelf","x":6,"y":3,"width":1,"height":1,"category":"310"}]}""";

    private static JsonNode layout(String json) {
        try {
            return JSON.readTree(json);
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    private static RouteOrderRequest request(String... idAndCode) {
        List<RouteOrderStop> stops = new ArrayList<>();
        for (int i = 0; i < idAndCode.length; i += 2) {
            stops.add(new RouteOrderStop(idAndCode[i], idAndCode[i + 1]));
        }
        return new RouteOrderRequest(stops, null, null, false, null);
    }

    private static RouteOrderResponse run(JsonNode layout, RouteOrderRequest request) {
        return ShoppingRouteOrderService.compute(UUID.fromString("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"), null, "DEFAULT", layout, request, RouteOrderRule.DEFAULT);
    }

    @Test
    void everyRepositoryLayoutAnswersTwentyStopsWithoutException() throws IOException {
        int checked = 0;
        for (String relative : LAYOUTS) {
            Path file = ROOT.resolve(relative);
            if (!Files.exists(file)) {
                continue;
            }
            JsonNode root = JSON.readTree(Files.readString(file));
            JsonNode layout = root.has("layout") && root.get("layout").isObject() ? root.get("layout") : root;
            List<String> categories = new ArrayList<>();
            for (JsonNode element : layout.path("elements")) {
                if ("shelf".equals(element.path("type").asText()) && element.hasNonNull("category")
                        && !element.get("category").asText().isBlank()) {
                    categories.add(element.get("category").asText());
                }
            }
            List<RouteOrderStop> stops = new ArrayList<>();
            for (int i = 0; i < 20; i++) {
                String category = categories.isEmpty() ? "999" : categories.get((i * 7) % categories.size());
                String[] parts = category.split("/");
                String code = parts[0] + "/" + (parts.length > 1 ? parts[1] : "1") + "/1/1";
                stops.add(new RouteOrderStop("stop-" + i, code));
            }
            RouteOrderRequest request = new RouteOrderRequest(stops, null, null, null, null);
            RouteOrderResponse first = run(layout, request);
            RouteOrderResponse second = run(layout, request);
            assertEquals(JSON.valueToTree(first), JSON.valueToTree(second), relative);
            Set<String> accounted = new HashSet<>();
            first.order().forEach(entry -> accounted.addAll(entry.stopIds()));
            first.unreachable().forEach(stop -> assertTrue(accounted.add(stop.id()), relative + " " + stop.id()));
            assertEquals(20, accounted.size(), relative);
            checked++;
        }
        assertTrue(checked >= 8, "layout files found: " + checked);
    }

    @Test
    void theFirstShelfInElementOrderWinsAndAShorterBaseNeverMatchesALongerOne() {
        RouteOrderResponse response = run(layout(ROOM), request("a", "102/1/1/1", "b", "31/1/1/1", "c", "310/1/1/1"));
        // two shelves carry 102/1: the first one (s2) is used; "31" does not match "310"
        assertEquals("s2", response.order().stream().filter(o -> o.stopIds().contains("a")).findFirst().orElseThrow().elementId());
        assertEquals("NO_SHELF", response.unreachable().get(0).reason());
        assertEquals("b", response.unreachable().get(0).id());
        assertTrue(response.order().stream().anyMatch(o -> "s31".equals(o.elementId())));
    }

    @Test
    void withoutStartAndEntranceTheListOrderIsAnsweredWithNoStart() {
        JsonNode noEntrance = layout("""
                {"gridSize":{"width":6,"height":3},"elements":[
                  {"id":"s1","type":"shelf","x":4,"y":1,"width":1,"height":1,"category":"101/1"},
                  {"id":"s2","type":"shelf","x":1,"y":1,"width":1,"height":1,"category":"102/1"}]}""");
        RouteOrderResponse response = run(noEntrance, request("a", "101/1/1/1", "b", "102/1/1/1"));
        assertEquals("LIST_ORDER", response.mode());
        assertEquals("NO_START", response.fallbackReason());
        assertNull(response.start());
        assertNull(response.totalMeters());
        assertEquals(List.of("a"), response.order().get(0).stopIds());
    }

    @Test
    void aStartPointInTheFreeAreaIsUsedAndAStartOutsideTheGridFallsBackToTheEntrance() {
        RouteOrderRequest inside = new RouteOrderRequest(request("a", "101/1/1/1").stops(), new RouteOrderPoint(4.2, 3.9), null, false, null);
        RouteOrderResponse used = run(layout(ROOM), inside);
        assertFalse(used.start().fromEntrance());
        assertEquals(List.of(4, 3), List.of(used.start().cell()[0], used.start().cell()[1]));
        assertTrue(used.warnings().isEmpty());

        RouteOrderRequest outside = new RouteOrderRequest(request("a", "101/1/1/1").stops(), new RouteOrderPoint(-3.0, 99.0), null, false, null);
        RouteOrderResponse ignored = run(layout(ROOM), outside);
        assertTrue(ignored.start().fromEntrance());
        assertEquals(List.of("START_IGNORED"), ignored.warnings());
    }

    @Test
    void checkoutSelectionAndIgnoredCheckoutIds() {
        JsonNode withCheckouts = layout("""
                {"gridSize":{"width":10,"height":6},"elements":[
                  {"id":"e","type":"entrance","x":0,"y":5,"width":1,"height":1},
                  {"id":"s1","type":"shelf","x":2,"y":1,"width":1,"height":1,"category":"101/1"},
                  {"id":"near","type":"checkout","x":0,"y":3,"width":1,"height":1},
                  {"id":"far","type":"checkout","x":9,"y":3,"width":1,"height":1}]}""");
        List<RouteOrderStop> stops = request("a", "101/1/1/1").stops();
        RouteOrderResponse auto = run(withCheckouts, new RouteOrderRequest(stops, null, null, null, null));
        assertEquals("near", auto.checkout().elementId());
        assertEquals(auto.order().get(0).legMeters() + auto.checkout().legMeters(), auto.totalMeters());

        RouteOrderResponse off = run(withCheckouts, new RouteOrderRequest(stops, null, null, false, null));
        assertNull(off.checkout());

        RouteOrderResponse wrong = run(withCheckouts, new RouteOrderRequest(stops, null, null, null, "s1")); // a shelf, not a checkout
        assertEquals(List.of("CHECKOUT_IGNORED"), wrong.warnings());
        assertEquals("near", wrong.checkout().elementId());

        RouteOrderResponse named = run(withCheckouts, new RouteOrderRequest(stops, null, null, null, "far"));
        assertEquals("far", named.checkout().elementId());
        assertTrue(named.warnings().isEmpty());
    }

    @Test
    void shelfWithoutAccessCellAndShelfBehindAWallAreReported() {
        JsonNode closed = layout("""
                {"gridSize":{"width":8,"height":4},"elements":[
                  {"id":"e","type":"entrance","x":4,"y":3,"width":1,"height":1},
                  {"id":"corner","type":"shelf","x":0,"y":0,"width":1,"height":1,"category":"101/1"},
                  {"id":"w1","type":"wall","x":1,"y":0,"width":1,"height":1},
                  {"id":"w2","type":"wall","x":0,"y":1,"width":1,"height":1},
                  {"id":"w3","type":"wall","x":6,"y":0,"width":1,"height":4},
                  {"id":"behind","type":"shelf","x":7,"y":1,"width":1,"height":1,"category":"102/1"},
                  {"id":"ok","type":"shelf","x":3,"y":1,"width":1,"height":1,"category":"103/1"}]}""");
        RouteOrderResponse response = run(closed, request("a", "101/1/1/1", "b", "102/1/1/1", "c", "103/1/1/1"));
        assertEquals("NO_ACCESS_CELL", response.unreachable().get(0).reason());
        assertEquals("NOT_CONNECTED", response.unreachable().get(1).reason());
        assertEquals(1, response.order().size());
        assertEquals(List.of("c"), response.order().get(0).stopIds());
    }

    @Test
    void invalidRequestsAreRejectedWithGermanMessagesThatDoNotEchoValues() {
        BadRequestException duplicate = assertThrows(BadRequestException.class,
                () -> run(layout(ROOM), request("a", "SECRET/1/1/1", "a", "102/1/1/1")));
        assertEquals("Stopp-IDs muessen eindeutig sein.", duplicate.getMessage());

        List<RouteOrderStop> tooMany = new ArrayList<>();
        for (int i = 0; i < 61; i++) {
            tooMany.add(new RouteOrderStop("s" + i, "101/1/1/1"));
        }
        assertThrows(BadRequestException.class, () -> run(layout(ROOM), new RouteOrderRequest(tooMany, null, null, null, null)));
        assertThrows(BadRequestException.class, () -> run(layout(ROOM), new RouteOrderRequest(List.of(), null, null, null, null)));
        BadRequestException infinite = assertThrows(BadRequestException.class, () -> run(layout(ROOM),
                new RouteOrderRequest(request("a", "SECRET/1/1/1").stops(), new RouteOrderPoint(Double.POSITIVE_INFINITY, 1.0), null, null, null)));
        assertFalse(infinite.getMessage().contains("SECRET"));
        assertThrows(BadRequestException.class, () -> run(layout(ROOM),
                new RouteOrderRequest(request("a", "101/1/1/1").stops(), null, "FAST", null, null)));
    }

    @Test
    void aGrid600By500AnswersTheListOrderWithGridTooLarge() {
        JsonNode huge = layout("""
                {"gridSize":{"width":600,"height":500},"elements":[
                  {"id":"e","type":"entrance","x":0,"y":499,"width":1,"height":1},
                  {"id":"s1","type":"shelf","x":300,"y":100,"width":1,"height":1,"category":"101/1"},
                  {"id":"s2","type":"shelf","x":20,"y":100,"width":1,"height":1,"category":"102/1"}]}""");
        RouteOrderResponse response = run(huge, request("a", "101/1/1/1", "b", "102/1/1/1", "x", "999/9/9/9"));
        assertEquals("LIST_ORDER", response.mode());
        assertEquals("GRID_TOO_LARGE", response.fallbackReason());
        assertEquals(List.of(List.of("a"), List.of("b")), response.order().stream().map(o -> o.stopIds()).toList());
        assertNull(response.totalMeters());
        assertEquals("NO_SHELF", response.unreachable().get(0).reason());
    }

    @Test
    void aLayoutWithoutAGridAnswersWithoutException() {
        RouteOrderResponse response = run(layout("{\"elements\":[]}"), request("a", "101/1/1/1"));
        assertEquals("NO_START", response.fallbackReason());
        assertEquals("NO_SHELF", response.unreachable().get(0).reason());
        assertNotNull(response.warnings());
    }
}
