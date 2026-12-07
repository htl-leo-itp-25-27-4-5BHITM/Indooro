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
 * 60 stops on the bundled default layout (40 x 60 grid, 6 checkouts): deterministic answer, checkout chosen, 2-opt
 * budget not exhausted. The former 2 second wall-clock assertion is replaced by the work-count budgets of
 * {@link ShoppingRouteOrderWorkBenchmarkTest} (EP-70 task 6.1); this class asserts no elapsed time.
 */
class ShoppingRouteOrderPerformanceTest {

    @Test
    void sixtyStopsOnTheDefaultLayoutGiveAStableAnswer() throws IOException {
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

        RouteOrderResponse first = ShoppingRouteOrderService.compute(store, null, "DEFAULT", layout, request, RouteOrderRule.DEFAULT);
        System.out.println("route-order 60 stops, default layout: visits " + first.order().size()
                + ", total " + first.totalMeters() + " m, budgetExhausted " + first.budgetExhausted());

        RouteOrderResponse second = ShoppingRouteOrderService.compute(store, null, "DEFAULT", layout, request, RouteOrderRule.DEFAULT);
        assertEquals(new ObjectMapper().valueToTree(first), new ObjectMapper().valueToTree(second));
        assertTrue(!first.budgetExhausted());
        assertTrue(first.checkout() != null);
    }
}
