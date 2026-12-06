package at.htl.service.route;

import at.htl.admin.dto.MobileDtos;
import at.htl.admin.readiness.ShelfMatching;
import at.htl.admin.readiness.WalkableGrid;
import at.htl.admin.service.MobileStoreService;
import at.htl.service.route.RouteOrderDtos.RouteOrderCheckout;
import at.htl.service.route.RouteOrderDtos.RouteOrderEntry;
import at.htl.service.route.RouteOrderDtos.RouteOrderRequest;
import at.htl.service.route.RouteOrderDtos.RouteOrderResponse;
import at.htl.service.route.RouteOrderDtos.RouteOrderStartCell;
import at.htl.service.route.RouteOrderDtos.RouteOrderStop;
import at.htl.service.route.RouteOrderDtos.RouteOrderUnreachableStop;
import com.fasterxml.jackson.databind.JsonNode;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.ws.rs.BadRequestException;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

/**
 * Resolves the layout codes of a shopping list to shelves of the current layout of a store and orders the visits
 * with {@link ShoppingRouteOrderPlanner}. Stateless: nothing of the request (stops, layout codes, start point) is
 * stored or logged, and no customer identity is read.
 */
@ApplicationScoped
public class ShoppingRouteOrderService {

    public static final String NO_SHELF = "NO_SHELF";
    public static final String NO_ACCESS_CELL = "NO_ACCESS_CELL";
    public static final String NOT_CONNECTED = "NOT_CONNECTED";
    public static final String START_IGNORED = "START_IGNORED";
    public static final String CHECKOUT_IGNORED = "CHECKOUT_IGNORED";

    @Inject
    MobileStoreService mobileStoreService;

    public RouteOrderResponse order(UUID storeId, RouteOrderRequest request) {
        MobileDtos.MobileLayoutResponse layout = mobileStoreService.getCurrentLayoutWithEtag(storeId).layout();
        return compute(layout.storeId(), layout.layoutId(), layout.source(), layout.layout(), request,
                RouteOrderRule.DEFAULT);
    }

    /** Pure core of the service: layout document and request in, response out. */
    public static RouteOrderResponse compute(UUID storeId, UUID layoutId, String source, JsonNode layout,
                                             RouteOrderRequest request, RouteOrderRule rule) {
        validate(request, rule);
        List<RouteOrderStop> stops = request.stops();
        boolean optimized = request.mode() == null || RouteOrderDtos.MODE_OPTIMIZED.equals(request.mode());
        boolean includeCheckout = request.includeCheckout() == null || request.includeCheckout();
        List<String> warnings = new ArrayList<>();

        boolean tooLarge = WalkableGrid.cellCount(layout) > rule.maxRoutingCells();
        WalkableGrid grid = tooLarge ? WalkableGrid.elementsOnly(layout) : WalkableGrid.derive(layout);

        // Start cell: the walkable cell that contains the point, else the first usable entrance cell.
        int startCell = -1;
        boolean fromEntrance = false;
        if (!tooLarge) {
            if (request.start() != null) {
                startCell = cellOf(grid, request.start().x(), request.start().y());
                if (startCell < 0) {
                    warnings.add(START_IGNORED);
                }
            }
            if (startCell < 0) {
                for (int entrance : grid.entranceCells()) {
                    if (entrance >= 0) {
                        startCell = entrance;
                        fromEntrance = true;
                        break;
                    }
                }
            }
        }
        int startComponent = startCell < 0 ? -1 : grid.componentOf(startCell);

        // Layout code to shelf (first shelf in element order wins), shelf to access cell.
        String[] reasons = new String[stops.size()];
        WalkableGrid.ShelfRef[] shelfOf = new WalkableGrid.ShelfRef[stops.size()];
        int[] stopCells = new int[stops.size()];
        Map<Integer, Integer> accessByShelf = new HashMap<>();
        for (int i = 0; i < stops.size(); i++) {
            stopCells[i] = -1;
            WalkableGrid.ShelfRef match = null;
            for (WalkableGrid.ShelfRef shelf : grid.shelves()) {
                if (ShelfMatching.matches(shelf.category(), shelf.meter(), stops.get(i).layoutCode())) {
                    match = shelf;
                    break;
                }
            }
            if (match == null) {
                reasons[i] = NO_SHELF;
                continue;
            }
            shelfOf[i] = match;
            if (tooLarge) {
                stopCells[i] = match.elementIndex(); // grouping key only
                continue;
            }
            int access = accessByShelf.computeIfAbsent(match.elementIndex(), key -> grid.accessCell(shelfOf0(grid, key), startComponent));
            if (access < 0) {
                reasons[i] = NO_ACCESS_CELL;
            } else {
                stopCells[i] = access;
            }
        }

        // Checkout candidates (element order); only with a start cell.
        int[] endCells = new int[0];
        List<WalkableGrid.CheckoutRef> checkouts = grid.checkouts();
        if (includeCheckout && !tooLarge && startComponent >= 0) {
            List<Integer> chosen = new ArrayList<>();
            boolean named = request.checkoutElementId() != null && !request.checkoutElementId().isBlank();
            if (named) {
                for (int k = 0; k < checkouts.size(); k++) {
                    if (request.checkoutElementId().equals(checkouts.get(k).id())
                            && grid.endCell(checkouts.get(k), startComponent) >= 0) {
                        chosen.add(k);
                        break;
                    }
                }
                if (chosen.isEmpty()) {
                    warnings.add(CHECKOUT_IGNORED);
                }
            }
            endCells = new int[checkouts.size()];
            for (int k = 0; k < checkouts.size(); k++) {
                boolean use = chosen.isEmpty() ? true : chosen.contains(k);
                endCells[k] = use ? grid.endCell(checkouts.get(k), startComponent) : -1;
            }
        }

        ShoppingRouteOrderPlanner.Result result = ShoppingRouteOrderPlanner.plan(
                new ShoppingRouteOrderPlanner.Input(grid.cols(), grid.rows(), tooLarge ? null : grid.walkable(),
                        startCell, stopCells, endCells, optimized), rule);

        for (int index : result.notConnected()) {
            reasons[index] = NOT_CONNECTED;
        }

        List<RouteOrderEntry> order = new ArrayList<>();
        for (ShoppingRouteOrderPlanner.Visit visit : result.order()) {
            List<String> ids = new ArrayList<>();
            for (int index : visit.stops()) {
                ids.add(stops.get(index).id());
            }
            WalkableGrid.ShelfRef shelf = shelfOf[visit.stops()[0]];
            order.add(new RouteOrderEntry(ids, shelf.id(), cellArray(visit.cell(), grid.cols()), visit.legMeters()));
        }
        RouteOrderCheckout checkout = null;
        if (result.endCandidate() >= 0) {
            WalkableGrid.CheckoutRef ref = checkouts.get(result.endCandidate());
            checkout = new RouteOrderCheckout(ref.id(), cellArray(endCells[result.endCandidate()], grid.cols()),
                    result.endLegMeters());
        }
        List<RouteOrderUnreachableStop> unreachable = new ArrayList<>();
        for (int i = 0; i < stops.size(); i++) {
            if (reasons[i] != null) {
                unreachable.add(new RouteOrderUnreachableStop(stops.get(i).id(), reasons[i]));
            }
        }
        RouteOrderStartCell start = startCell < 0 ? null : new RouteOrderStartCell(cellArray(startCell, grid.cols()), fromEntrance);
        return new RouteOrderResponse(storeId, layoutId, source,
                result.optimized() ? RouteOrderDtos.MODE_OPTIMIZED : RouteOrderDtos.MODE_LIST_ORDER,
                result.fallback() == null ? null : result.fallback().name(), start, order, checkout,
                result.totalMeters(), unreachable, warnings, result.budgetExhausted());
    }

    private static WalkableGrid.ShelfRef shelfOf0(WalkableGrid grid, int elementIndex) {
        for (WalkableGrid.ShelfRef shelf : grid.shelves()) {
            if (shelf.elementIndex() == elementIndex) {
                return shelf;
            }
        }
        throw new IllegalStateException("Regal nicht gefunden.");
    }

    private static int[] cellArray(int cell, int cols) {
        return cell < 0 ? null : new int[]{cell % cols, cell / cols};
    }

    /** Cell id of the walkable cell containing the point, or -1 (outside the grid, blocked or outside the outline). */
    private static int cellOf(WalkableGrid grid, double x, double y) {
        double fx = Math.floor(x);
        double fy = Math.floor(y);
        if (!(fx >= 0 && fy >= 0 && fx < grid.cols() && fy < grid.rows())) {
            return -1;
        }
        int cell = (int) fy * grid.cols() + (int) fx;
        return grid.walkable()[cell] ? cell : -1;
    }

    private static void validate(RouteOrderRequest request, RouteOrderRule rule) {
        if (request == null || request.stops() == null || request.stops().isEmpty()) {
            throw new BadRequestException("Mindestens ein Stopp ist erforderlich.");
        }
        if (request.stops().size() > rule.maxStops()) {
            throw new BadRequestException("Zu viele Stopps (maximal " + rule.maxStops() + ").");
        }
        Set<String> ids = new HashSet<>();
        for (RouteOrderStop stop : request.stops()) {
            if (stop == null || stop.id() == null || stop.id().isBlank() || stop.layoutCode() == null
                    || stop.layoutCode().isBlank()) {
                throw new BadRequestException("Jeder Stopp braucht eine ID und einen Layout-Code.");
            }
            if (!ids.add(stop.id())) {
                throw new BadRequestException("Stopp-IDs muessen eindeutig sein.");
            }
        }
        if (request.start() != null && (request.start().x() == null || request.start().y() == null
                || !Double.isFinite(request.start().x()) || !Double.isFinite(request.start().y()))) {
            throw new BadRequestException("Der Startpunkt muss endliche Zahlen enthalten.");
        }
        if (request.mode() != null && !RouteOrderDtos.MODE_OPTIMIZED.equals(request.mode())
                && !RouteOrderDtos.MODE_LIST_ORDER.equals(request.mode())) {
            throw new BadRequestException("Unbekannter Modus.");
        }
    }
}
