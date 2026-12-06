package at.htl.service.route;

import at.htl.service.route.RouteOrderDtos.RouteOrderRequest;
import at.htl.service.route.RouteOrderDtos.RouteOrderResponse;
import at.htl.service.route.RouteOrderDtos.RouteOrderStop;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Recorded budget of the CI machine, not a production figure: 60 stops on the bundled default layout
 * (40 x 60 grid, 6 checkouts) must finish within 2 seconds. The measured time is printed, not asserted lower.
 */
class ShoppingRouteOrderPerformanceTest {

    private static final long BUDGET_MILLIS = 2000;

    @Test
    void sixtyStopsOnTheDefaultLayoutStayWithinTheRecordedBudget() throws IOException {
        JsonNode layout;
        try (InputStream input = getClass().getResourceAsStream("/default-layout.json")) {
            layout = new ObjectMapper().readTree(input);
        }
        List<String> categories = new ArrayList<>();
        for (JsonNode element : layout.path("elements")) {
            if ("shelf".equals(element.path("type").asText()) && element.hasNonNull("category")
                    && !element.get("category").asText().isBlank()) {
                categories.add(element.get("category").asText());
            }
        }
        List<RouteOrderStop> stops = new ArrayList<>();
        for (int i = 0; i < 60; i++) {
            String[] parts = categories.get((i * 5 + 3) % categories.size()).split("/");
            stops.add(new RouteOrderStop("p" + i, parts[0] + "/" + (parts.length > 1 ? parts[1] : "1") + "/1/1"));
        }
        RouteOrderRequest request = new RouteOrderRequest(stops, null, null, null, null);
        UUID store = UUID.fromString("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb");

        ShoppingRouteOrderService.compute(store, null, "DEFAULT", layout, request, RouteOrderRule.DEFAULT); // warm-up
        long started = System.nanoTime();
        RouteOrderResponse first = ShoppingRouteOrderService.compute(store, null, "DEFAULT", layout, request, RouteOrderRule.DEFAULT);
        long millis = (System.nanoTime() - started) / 1_000_000;
        System.out.println("route-order 60 stops, default layout: " + millis + " ms, visits " + first.order().size()
                + ", total " + first.totalMeters() + " m, budgetExhausted " + first.budgetExhausted());

        RouteOrderResponse second = ShoppingRouteOrderService.compute(store, null, "DEFAULT", layout, request, RouteOrderRule.DEFAULT);
        assertEquals(new ObjectMapper().valueToTree(first), new ObjectMapper().valueToTree(second));
        assertTrue(millis <= BUDGET_MILLIS, "took " + millis + " ms, recorded budget " + BUDGET_MILLIS + " ms");
        assertTrue(first.checkout() != null);
    }
}
