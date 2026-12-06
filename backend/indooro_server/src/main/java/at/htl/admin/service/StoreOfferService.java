package at.htl.admin.service;

import at.htl.admin.dto.OfferDtos.MobileOffer;
import at.htl.admin.dto.OfferDtos.MobileOffersResponse;
import at.htl.admin.dto.OfferDtos.MobilePlacement;
import at.htl.admin.dto.OfferDtos.OfferPage;
import at.htl.admin.dto.OfferDtos.OfferRequest;
import at.htl.admin.dto.OfferDtos.OfferResponse;
import at.htl.admin.entity.OfferStatus;
import at.htl.admin.entity.StoreOfferEntity;
import at.htl.model.Product;
import at.htl.resource.admin.ApiErrorCode;
import at.htl.resource.admin.ApiException;
import at.htl.service.ProductAvailability;
import com.fasterxml.jackson.databind.JsonNode;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.transaction.Transactional;
import jakarta.ws.rs.NotFoundException;
import jakarta.ws.rs.core.Response;

import java.io.IOException;
import java.math.BigDecimal;
import java.time.Clock;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

/**
 * Admin and mobile logic of store offers (design decisions 2 to 9). Validation lives in {@link OfferRules} and
 * {@link OfferPlacementResolver}; storage, catalogue, store facts and audit are injected so tests need no CDI.
 */
@ApplicationScoped
public class StoreOfferService {

    public static final String WARN_NOT_CHEAPER = "OFFER_NOT_CHEAPER";
    public static final String WARN_PRODUCT_MISSING = "PRODUCT_MISSING";
    public static final String WARN_PLACEMENT = OfferPlacementResolver.NO_SHELF;

    static final int MAX_PLACEMENT_LENGTH = 40;
    static final int MOBILE_LIMIT = 200;
    static final int DEFAULT_PAGE_SIZE = 50;

    @Inject
    OfferPersistence persistence;

    @Inject
    OfferCatalog catalog;

    @Inject
    OfferStoreContext stores;

    @Inject
    AuditLogService auditLogService;

    Clock clock = Clock.systemUTC();

    public StoreOfferService() {
    }

    StoreOfferService(OfferPersistence persistence, OfferCatalog catalog, OfferStoreContext stores,
                      AuditLogService auditLogService, Clock clock) {
        this.persistence = persistence;
        this.catalog = catalog;
        this.stores = stores;
        this.auditLogService = auditLogService;
        this.clock = clock;
    }

    // ------------------------------------------------------------------ admin

    public OfferPage list(UUID storeId, String stateFilter, int page, int size) {
        OfferStoreContext.StoreInfo store = requireStore(storeId);
        OfferRules.State state = parseState(stateFilter);
        int safePage = Math.max(page, 0);
        int safeSize = Math.min(Math.max(size, 1), 100);
        LocalDate today = OfferRules.today(clock);
        List<StoreOfferEntity> offers = persistence.list(storeId, state, today, safePage, safeSize);
        long total = persistence.count(storeId, state, today);
        Map<Integer, Product> products = lookup(store, offers);
        JsonNode layout = offers.isEmpty() ? null : stores.activeLayout(storeId);
        List<OfferResponse> content = offers.stream()
                .map(offer -> toResponse(offer, products.get(offer.productId), layout, today))
                .toList();
        return new OfferPage(content, safePage, safeSize, total);
    }

    @Transactional
    public OfferResponse create(UUID storeId, OfferRequest request) {
        OfferStoreContext.StoreInfo store = requireStore(storeId);
        StoreOfferEntity offer = new StoreOfferEntity();
        offer.storeId = storeId;
        offer.status = OfferStatus.ACTIVE;
        Written written = write(store, offer, request);
        auditLogService.log("OFFER", offer.id, "CREATE",
                "Angebot \"" + offer.label + "\" für Produkt " + offer.productId + " angelegt ("
                        + offer.validFrom + " bis " + offer.validTo + ").",
                null, view(offer));
        return toResponse(offer, written.product(), written.layout(), OfferRules.today(clock));
    }

    @Transactional
    public OfferResponse update(UUID storeId, UUID offerId, OfferRequest request) {
        OfferStoreContext.StoreInfo store = requireStore(storeId);
        StoreOfferEntity offer = persistence.findInStore(storeId, offerId)
                .orElseThrow(() -> new NotFoundException("Angebot nicht gefunden."));
        if (offer.status == OfferStatus.WITHDRAWN) {
            throw new ApiException(ApiErrorCode.CONFLICT,
                    "Ein zurückgezogenes Angebot kann nicht geändert werden.", Response.Status.CONFLICT);
        }
        Map<String, Object> before = view(offer);
        Written written = write(store, offer, request);
        auditLogService.log("OFFER", offer.id, "UPDATE",
                "Angebot \"" + offer.label + "\" für Produkt " + offer.productId + " geändert.",
                before, view(offer));
        return toResponse(offer, written.product(), written.layout(), OfferRules.today(clock));
    }

    @Transactional
    public OfferResponse withdraw(UUID storeId, UUID offerId) {
        OfferStoreContext.StoreInfo store = requireStore(storeId);
        StoreOfferEntity offer = persistence.findInStore(storeId, offerId)
                .orElseThrow(() -> new NotFoundException("Angebot nicht gefunden."));
        if (offer.status != OfferStatus.WITHDRAWN) {
            Map<String, Object> before = view(offer);
            offer.status = OfferStatus.WITHDRAWN;
            persistence.save(offer);
            auditLogService.log("OFFER", offer.id, "WITHDRAW",
                    "Angebot \"" + offer.label + "\" für Produkt " + offer.productId + " zurückgezogen.",
                    before, view(offer));
        }
        Map<Integer, Product> products = lookup(store, List.of(offer));
        return toResponse(offer, products.get(offer.productId), stores.activeLayout(storeId), OfferRules.today(clock));
    }

    // ------------------------------------------------------------------ mobile

    public MobileOffersResponse listForMobile(UUID storeId) {
        OfferStoreContext.StoreInfo store = stores.store(storeId)
                .orElseThrow(() -> new NotFoundException("Filiale nicht gefunden."));
        if (!store.active()) {
            throw new NotFoundException("Filiale ist nicht aktiv.");
        }
        if (!store.released()) {
            throw new NotFoundException("Filiale nicht gefunden.");
        }
        LocalDate today = OfferRules.today(clock);
        List<StoreOfferEntity> valid = persistence.listValid(storeId, today);
        if (valid.isEmpty()) {
            return new MobileOffersResponse(storeId, today, List.of());
        }
        Map<Integer, Product> products = lookup(store, valid);
        JsonNode layout = stores.activeLayout(storeId);
        List<MobileOffer> offers = new ArrayList<>();
        for (StoreOfferEntity offer : valid) {
            Product product = products.get(offer.productId);
            if (!found(offer, product) || !isOfferable(product)) {
                continue;
            }
            // A relocated product stands at its temporary shelf (EP-44); an explicit placement of the offer wins.
            String code = offer.placementLayoutCode != null
                    ? offer.placementLayoutCode : ProductAvailability.shopperView(product).getLayoutCode();
            OfferPlacementResolver.Resolution place = OfferPlacementResolver.resolve(layout, code);
            offers.add(new MobileOffer(offer.id, offer.productId, offer.productKey, product.getName(),
                    product.getPrice(), offer.offerPrice, offer.label, offer.validTo,
                    place.resolved() ? new MobilePlacement(place.layoutCode(), place.shelfElementId()) : null,
                    offer.routeStop && place.resolved()));
        }
        offers.sort(Comparator.comparing(MobileOffer::validTo)
                .thenComparing(o -> o.productName() == null ? "" : o.productName(), String.CASE_INSENSITIVE_ORDER)
                .thenComparing(MobileOffer::id));
        List<MobileOffer> limited = offers.size() > MOBILE_LIMIT ? offers.subList(0, MOBILE_LIMIT) : offers;
        return new MobileOffersResponse(storeId, today, List.copyOf(limited));
    }

    /** Hook of EP-44 (product availability): an unavailable product is not shown to shoppers. */
    public boolean isOfferable(Product product) {
        return !ProductAvailability.isUnavailable(product);
    }

    // ------------------------------------------------------------------ internals

    private record Written(Product product, JsonNode layout) {
    }

    /** Validates the request and writes it into {@code offer} (new or existing), under the store lock. */
    private Written write(OfferStoreContext.StoreInfo store, StoreOfferEntity offer, OfferRequest request) {
        LocalDate today = OfferRules.today(clock);
        OfferRules.Input input = new OfferRules.Input(request.label(), request.offerPrice(),
                request.validFrom(), request.validTo());
        String reason = OfferRules.firstError(input, today).orElse(null);
        if (reason != null) {
            throw badRequest(reason);
        }
        OfferRules.Checked checked = OfferRules.check(input);

        Product product = loadProduct(store, request.productId());
        if (product == null) {
            throw badRequest("OFFER_PRODUCT_UNKNOWN");
        }

        String placement = request.placementLayoutCode() == null || request.placementLayoutCode().isBlank()
                ? null : request.placementLayoutCode().strip();
        boolean routeStop = Boolean.TRUE.equals(request.routeStop());
        JsonNode layout = (placement != null || routeStop) ? stores.activeLayout(store.id()) : null;
        if (placement != null) {
            if (layout == null) {
                throw badRequest(OfferPlacementResolver.NO_ACTIVE_LAYOUT);
            }
            if (placement.length() > MAX_PLACEMENT_LENGTH
                    || !OfferPlacementResolver.resolve(layout, placement).resolved()) {
                throw badRequest(OfferPlacementResolver.NO_SHELF);
            }
        }
        if (routeStop) {
            String code = placement != null ? placement : product.getLayoutCode();
            if (!OfferPlacementResolver.resolve(layout, code).resolved()) {
                throw badRequest(OfferPlacementResolver.NO_SHELF);
            }
        }

        persistence.lockStore(store.id());
        List<StoreOfferEntity> overlapping = persistence.findOverlapping(store.id(), product.getId(),
                checked.validFrom(), checked.validTo(), offer.id);
        if (!overlapping.isEmpty()) {
            StoreOfferEntity other = overlapping.get(0);
            throw new ApiException(ApiErrorCode.OFFER_OVERLAP,
                    "Für dieses Produkt gibt es bereits ein Angebot im Zeitraum " + other.validFrom + " bis "
                            + other.validTo + " (Angebot " + other.id + ").",
                    Response.Status.CONFLICT);
        }

        offer.productId = product.getId();
        offer.productKey = product.getProductKey();
        offer.label = checked.label();
        offer.offerPrice = checked.offerPrice();
        offer.validFrom = checked.validFrom();
        offer.validTo = checked.validTo();
        offer.placementLayoutCode = placement;
        offer.routeStop = routeStop;
        persistence.save(offer);
        return new Written(product, layout != null ? layout : stores.activeLayout(store.id()));
    }

    private Product loadProduct(OfferStoreContext.StoreInfo store, Integer productId) {
        if (productId == null) {
            return null;
        }
        try {
            return catalog.products(store.storeCode(), List.of(productId)).get(productId);
        } catch (IOException unreachable) {
            throw catalogDown(unreachable);
        }
    }

    private Map<Integer, Product> lookup(OfferStoreContext.StoreInfo store, List<StoreOfferEntity> offers) {
        if (offers.isEmpty()) {
            return Map.of();
        }
        Set<Integer> ids = offers.stream().map(o -> o.productId).collect(Collectors.toSet());
        try {
            return catalog.products(store.storeCode(), ids);
        } catch (IOException unreachable) {
            throw catalogDown(unreachable);
        }
    }

    private static boolean found(StoreOfferEntity offer, Product product) {
        return product != null
                && (offer.productKey == null || offer.productKey.equals(product.getProductKey()));
    }

    private OfferResponse toResponse(StoreOfferEntity offer, Product product, JsonNode layout, LocalDate today) {
        boolean found = found(offer, product);
        List<String> warnings = new ArrayList<>();
        if (found && product.getPrice() != null && offer.offerPrice.compareTo(BigDecimal.valueOf(product.getPrice())) >= 0) {
            warnings.add(WARN_NOT_CHEAPER);
        }
        if (!found) {
            warnings.add(WARN_PRODUCT_MISSING);
        }
        if ((offer.placementLayoutCode != null || offer.routeStop) && (offer.placementLayoutCode != null || found)) {
            String code = offer.placementLayoutCode != null ? offer.placementLayoutCode : product.getLayoutCode();
            if (!OfferPlacementResolver.resolve(layout, code).resolved()) {
                warnings.add(WARN_PLACEMENT);
            }
        }
        return new OfferResponse(offer.id, offer.storeId, offer.productId, offer.productKey,
                found ? product.getName() : null, found ? product.getPrice() : null, offer.label, offer.offerPrice,
                offer.validFrom, offer.validTo, offer.placementLayoutCode, offer.routeStop, offer.status.name(),
                OfferRules.stateOn(offer.status, offer.validFrom, offer.validTo, today).name(),
                List.copyOf(warnings), offer.updatedAt);
    }

    /** Snapshot for the audit entry; plain values only. */
    private static Map<String, Object> view(StoreOfferEntity offer) {
        Map<String, Object> view = new LinkedHashMap<>();
        view.put("productId", offer.productId);
        view.put("productKey", offer.productKey);
        view.put("label", offer.label);
        view.put("offerPrice", offer.offerPrice == null ? null : offer.offerPrice.toPlainString());
        view.put("validFrom", offer.validFrom == null ? null : offer.validFrom.toString());
        view.put("validTo", offer.validTo == null ? null : offer.validTo.toString());
        view.put("placementLayoutCode", offer.placementLayoutCode);
        view.put("routeStop", offer.routeStop);
        view.put("status", offer.status == null ? null : offer.status.name());
        return view;
    }

    private OfferStoreContext.StoreInfo requireStore(UUID storeId) {
        return stores.store(storeId).orElseThrow(() -> new NotFoundException("Filiale nicht gefunden."));
    }

    private static OfferRules.State parseState(String raw) {
        if (raw == null || raw.isBlank() || "all".equalsIgnoreCase(raw.strip())) {
            return null;
        }
        return switch (raw.strip().toLowerCase()) {
            case "valid" -> OfferRules.State.VALID;
            case "upcoming" -> OfferRules.State.UPCOMING;
            case "expired" -> OfferRules.State.EXPIRED;
            case "withdrawn" -> OfferRules.State.WITHDRAWN;
            default -> throw new ApiException(ApiErrorCode.BAD_REQUEST,
                    "Ungültiger Filter. Erlaubt sind valid, upcoming, expired, withdrawn oder all.",
                    Response.Status.BAD_REQUEST);
        };
    }

    private static ApiException catalogDown(IOException cause) {
        return new ApiException(ApiErrorCode.CATALOG_UNAVAILABLE, "Produktkatalog ist nicht erreichbar.", cause,
                Response.Status.SERVICE_UNAVAILABLE);
    }

    private static ApiException badRequest(String reason) {
        return new ApiException(ApiErrorCode.valueOf(reason), message(reason), Response.Status.BAD_REQUEST);
    }

    /** German message per reason code (also the texts the admin UI shows when it has no own mapping). */
    static String message(String reason) {
        return switch (reason) {
            case OfferRules.LABEL_INVALID -> "Der Titel muss 1 bis 80 Zeichen lang sein und darf keine Steuerzeichen enthalten.";
            case OfferRules.PRICE_INVALID -> "Der Angebotspreis muss größer als 0 sein, höchstens 99999,99 betragen und höchstens 2 Nachkommastellen haben.";
            case OfferRules.PERIOD_INVALID -> "Der Zeitraum ist ungültig: Ende nicht vor dem Beginn und nicht vor heute, höchstens 366 Tage.";
            case "OFFER_PRODUCT_UNKNOWN" -> "Das Produkt gibt es in dieser Filiale nicht.";
            case OfferPlacementResolver.NO_ACTIVE_LAYOUT -> "Die Filiale hat kein aktives Layout, ein Platz kann nicht geprüft werden.";
            case OfferPlacementResolver.NO_SHELF -> "Im aktiven Layout gibt es kein Regal für diesen Platz.";
            default -> "Ungültige Anfrage.";
        };
    }
}
