package at.htl.admin.service;

import at.htl.admin.readiness.ReadinessDtos.ProductRef;
import at.htl.admin.readiness.ReadinessDtos.ReadinessInput;
import at.htl.admin.readiness.ReadinessDtos.ReadinessReport;
import at.htl.admin.readiness.StoreReadinessEvaluator;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.TreeSet;
import java.util.UUID;

import static at.htl.admin.service.OfferPlacementResolverTest.el;
import static at.htl.admin.service.OfferPlacementResolverTest.layout;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;

/**
 * Guards the copy of the shelf predicate in {@link OfferPlacementResolver}: the readiness evaluator (layout lane,
 * private {@code isShelf}) and the resolver must agree on which elements are shelves.
 */
class OfferShelfPredicatePinTest {

    @Test
    void resolverShelvesAreExactlyTheShelvesTheEvaluatorCounts() {
        JsonNode layout = layout(
                el("shelf", "s-1", "520/2"),
                el("shelf", "s-2", "310"),
                el("shelf", "s-3", "//7/1"),
                el("beacon", "b-1", "520/2"),
                el("entrance", "e-1", "520/2"),
                el("entrance", "e-2", null),
                el("wall", "w-1", null),
                el("shelf", "s-4", "/"),
                el("shelf", "s-5", ""),
                el("cooler", "c-1", "400/1"));

        // One product that matches no shelf: every shelf the evaluator knows is then reported as without products.
        ReadinessReport report = new StoreReadinessEvaluator().evaluate(new ReadinessInput(
                UUID.randomUUID(), UUID.randomUUID(), 1, layout,
                List.of(new ProductRef(1, "Produkt", "999/1/1/1")), false, List.of(), 8.0));
        TreeSet<String> evaluator = new TreeSet<>();
        report.findings().stream()
                .filter(f -> "SHELF_WITHOUT_PRODUCTS".equals(f.code()))
                .forEach(f -> evaluator.add(f.elementId()));

        assertFalse(evaluator.isEmpty());
        assertEquals(evaluator, new TreeSet<>(OfferPlacementResolver.shelfIds(layout)));
    }
}
