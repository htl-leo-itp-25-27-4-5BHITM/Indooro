package at.htl.resource.admin;

import at.htl.admin.catalogimport.ActiveLayoutPort;
import at.htl.admin.catalogimport.LayoutCodeChecker;
import at.htl.admin.service.AdminAccessService;
import at.htl.admin.service.AuditLogService;
import at.htl.admin.util.AuditEntityIds;
import at.htl.model.Product;
import at.htl.service.CatalogBulkResult;
import at.htl.service.CatalogStoreResolver;
import at.htl.service.CatalogStoreResolver.CatalogStoreException;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.LegacyDocumentGuard;
import at.htl.service.OpenSearchService;
import at.htl.service.ProductAvailability;
import at.htl.service.ProductBulkService;
import at.htl.service.ProductKeyIndex;
import at.htl.service.ProductKeys;
import at.htl.service.StoreWriteLock;
import jakarta.annotation.security.RolesAllowed;
import jakarta.inject.Inject;
import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.QueryParam;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;
import org.eclipse.microprofile.openapi.annotations.Operation;
import org.eclipse.microprofile.openapi.annotations.tags.Tag;
import org.jboss.logging.Logger;

import java.io.IOException;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * {@code POST /api/admin/products/availability}: records availability and temporary relocation of products of one
 * store (design of add-product-availability-and-relocation). Partial updates only; name, price and shelf are never
 * touched. Rows fail individually with "REASON_CODE: German text" (same convention as the bulk import).
 */
@Path("/api/admin/products")
@RolesAllowed({"admin", "region-manager", "store-manager"})
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
@Tag(name = "admin-products")
public class AdminProductAvailabilityResource {

    private static final Logger LOG = Logger.getLogger(AdminProductAvailabilityResource.class);

    public static final String NOT_CHECKED_NO_LAYOUT = "Regal nicht geprüft: kein aktives Layout";

    /** One request item; exactly one of {@code id} and {@code productKey}. */
    public record AvailabilityItem(Integer id, String productKey, String availability, String reason,
                                   String relocatedLayoutCode) {
    }

    @Inject
    AdminAccessService adminAccessService;

    @Inject
    CatalogStoreResolver storeResolver;

    @Inject
    OpenSearchService openSearchService;

    @Inject
    ProductKeyIndex productKeyIndex;

    @Inject
    ActiveLayoutPort activeLayouts;

    @Inject
    LegacyDocumentGuard legacyDocumentGuard;

    @Inject
    StoreWriteLock writeLock;

    @Inject
    AuditLogService auditLogService;

    @Operation(operationId = "setAdminProductAvailability")
    @POST
    @Path("/availability")
    public Response setAvailability(@QueryParam("storeId") String storeId,
                                    @QueryParam("storeCode") String storeCode,
                                    List<AvailabilityItem> items) {
        if (isBlank(storeId) && isBlank(storeCode)) {
            return error(Response.Status.BAD_REQUEST, CatalogStoreResolver.MISSING_STORE);
        }
        ResolvedStore store;
        try {
            store = storeResolver.require(storeId, storeCode);
        } catch (CatalogStoreException exception) {
            return error(Response.Status.BAD_REQUEST, exception.getMessage());
        }
        adminAccessService.requireStoreAccess(store.id());
        if (items == null || items.isEmpty()) {
            return error(Response.Status.BAD_REQUEST, "Produktliste ist erforderlich.");
        }
        if (items.size() > ProductBulkService.MAX_PRODUCTS_PER_REQUEST) {
            return error(Response.Status.BAD_REQUEST, ProductBulkService.TOO_MANY_PRODUCTS);
        }
        legacyDocumentGuard.requireNoLegacyDocuments(store.storeCode());

        int n = items.size();
        String[] sentAs = new String[n];
        String[] failure = new String[n];
        Integer[] resolved = new Integer[n];
        Map<Integer, String> keysByIndex = new LinkedHashMap<>();
        for (int i = 0; i < n; i++) {
            AvailabilityItem item = items.get(i);
            if (item == null) {
                sentAs[i] = "";
                failure[i] = fail("ADDRESS_INVALID", "Eintrag fehlt.");
                continue;
            }
            boolean hasId = item.id() != null;
            boolean hasKey = item.productKey() != null && !item.productKey().isBlank();
            sentAs[i] = hasId ? String.valueOf(item.id()) : (hasKey ? item.productKey().trim() : "");
            if (hasId == hasKey || (hasId && item.id() < 1)) {
                failure[i] = fail("ADDRESS_INVALID", "Genau eines von id (positiv) und productKey ist erforderlich.");
            } else if (hasId) {
                resolved[i] = item.id();
            } else {
                ProductKeys.Result key = ProductKeys.normalize(item.productKey());
                if (!key.ok()) {
                    failure[i] = fail(key.reasonCode().name(), key.germanText());
                } else if (!key.hasKey()) {
                    failure[i] = fail("ADDRESS_INVALID", "Genau eines von id (positiv) und productKey ist erforderlich.");
                } else {
                    keysByIndex.put(i, key.canonical());
                }
            }
        }

        try (StoreWriteLock.Ticket ticket = writeLock.acquireWriter(store.id())) {
            if (!keysByIndex.isEmpty()) {
                Map<String, List<Integer>> owners = productKeyIndex.findOwners(store.storeCode(), keysByIndex.values());
                keysByIndex.forEach((index, key) -> {
                    List<Integer> owning = owners.getOrDefault(key, List.of());
                    if (owning.isEmpty()) {
                        failure[index] = fail("PRODUCT_NOT_FOUND", "Kein Produkt mit Schlüssel \"" + key + "\" im Markt.");
                    } else if (owning.size() > 1) {
                        failure[index] = fail("ADDRESS_INVALID", "Schlüssel \"" + key + "\" gehört mehreren Produkten: " + owning + ".");
                    } else {
                        resolved[index] = owning.get(0);
                    }
                });
            }

            Map<Integer, List<Integer>> rowsById = new LinkedHashMap<>();
            for (int i = 0; i < n; i++) {
                if (failure[i] == null && resolved[i] != null) {
                    rowsById.computeIfAbsent(resolved[i], k -> new ArrayList<>()).add(i);
                }
            }
            rowsById.values().stream().filter(rows -> rows.size() > 1).forEach(rows -> rows.forEach(i ->
                    failure[i] = fail("DUPLICATE_ROW", "Dasselbe Produkt kommt in dieser Anfrage mehrfach vor.")));
            rowsById.values().removeIf(rows -> rows.size() > 1);

            Map<Integer, Product> current = openSearchService.getStoreProductsByIds(store.storeCode(), rowsById.keySet());

            Optional<ActiveLayoutPort.ActiveLayout> layout = activeLayouts.find(store.id());
            LayoutCodeChecker checker = layout.map(l -> LayoutCodeChecker.fromLayout(l.layoutJson())).orElse(null);
            java.util.function.Predicate<String> targetValid = checker != null
                    ? code -> checker.checkLayoutCode(code).isEmpty()
                    : code -> LayoutCodeChecker.LAYOUT_CODE.matcher(code).matches();

            Instant now = Instant.now();
            List<Integer> writeIndexes = new ArrayList<>();
            List<Integer> writeIds = new ArrayList<>();
            List<Map<String, Object>> writeDocs = new ArrayList<>();
            boolean relocationUnchecked = false;
            for (Map.Entry<Integer, List<Integer>> entry : rowsById.entrySet()) {
                int index = entry.getValue().get(0);
                Product product = current.get(entry.getKey());
                if (product == null) {
                    failure[index] = fail("PRODUCT_NOT_FOUND", "Produkt " + entry.getKey() + " nicht im Markt gefunden.");
                    continue;
                }
                AvailabilityItem item = items.get(index);
                ProductAvailability.Change change = ProductAvailability.validate(
                        new ProductAvailability.ChangeRequest(item.availability(), item.reason(), item.relocatedLayoutCode()),
                        product.getLayoutCode(), targetValid, now);
                if (!change.ok()) {
                    failure[index] = fail(change.reasonCode(), change.germanText());
                    continue;
                }
                if (checker == null && ProductAvailability.Status.RELOCATED.name()
                        .equals(change.partialDocument().get(ProductAvailability.FIELD_AVAILABILITY))) {
                    relocationUnchecked = true;
                }
                writeIndexes.add(index);
                writeIds.add(entry.getKey());
                writeDocs.add(change.partialDocument());
            }

            CatalogBulkResult written = null;
            if (!writeIds.isEmpty()) {
                written = openSearchService.updateAvailability(store.storeCode(), writeIds, writeDocs);
            }

            List<CatalogBulkResult.Row> rows = new ArrayList<>(n);
            Map<Integer, Integer> writePosition = new HashMap<>();
            for (int w = 0; w < writeIndexes.size(); w++) {
                writePosition.put(writeIndexes.get(w), w);
            }
            for (int i = 0; i < n; i++) {
                if (failure[i] != null) {
                    rows.add(new CatalogBulkResult.Row(i + 1, sentAs[i], "failed", failure[i]));
                    continue;
                }
                Integer position = writePosition.get(i);
                if (position == null) {
                    // addressed product of an earlier duplicate-free group but not written: cannot happen, report honestly
                    rows.add(new CatalogBulkResult.Row(i + 1, sentAs[i], "unknown", "Nicht verarbeitet."));
                    continue;
                }
                CatalogBulkResult.Row source = written.rows().get(position);
                rows.add(new CatalogBulkResult.Row(i + 1, sentAs[i], source.status(), source.reason()));
                if ("saved".equals(source.status())) {
                    auditChange(store, writeIds.get(position), current.get(writeIds.get(position)), writeDocs.get(position));
                }
            }
            CatalogBulkResult result = CatalogBulkResult.fromRows(rows);
            if (relocationUnchecked) {
                result = new CatalogBulkResult(result.message() + ". " + NOT_CHECKED_NO_LAYOUT, result.count(),
                        result.saved(), result.failed(), result.unknown(), result.rows());
            }
            return Response.ok(result).build();
        } catch (IOException exception) {
            LOG.error("Error writing product availability", exception);
            List<CatalogBulkResult.Row> rows = new ArrayList<>(n);
            for (int i = 0; i < n; i++) {
                rows.add(failure[i] != null
                        ? new CatalogBulkResult.Row(i + 1, sentAs[i], "failed", failure[i])
                        : new CatalogBulkResult.Row(i + 1, sentAs[i], "unknown",
                                "OpenSearch nicht erreichbar; nichts gespeichert oder Zustand unklar. Anfrage kann wiederholt werden."));
            }
            return Response.status(Response.Status.SERVICE_UNAVAILABLE).entity(CatalogBulkResult.fromRows(rows)).build();
        }
    }

    /** One audit entry per saved row with before and after of the four fields; a failure is logged only. */
    private void auditChange(ResolvedStore store, int productId, Product before, Map<String, Object> after) {
        try {
            Map<String, Object> beforeFields = new LinkedHashMap<>();
            if (before != null) {
                beforeFields.put(ProductAvailability.FIELD_AVAILABILITY, before.getAvailability());
                beforeFields.put(ProductAvailability.FIELD_REASON, before.getAvailabilityReason());
                beforeFields.put(ProductAvailability.FIELD_TARGET, before.getRelocatedLayoutCode());
                beforeFields.put(ProductAvailability.FIELD_UPDATED_AT, before.getAvailabilityUpdatedAt());
            }
            auditLogService.logByAdmin(adminAccessService.currentUser(), "PRODUCT", AuditEntityIds.product(productId),
                    "AVAILABILITY", "Verfügbarkeit von Produkt " + productId + " geändert (Markt " + store.storeCode() + ")",
                    beforeFields, after);
        } catch (RuntimeException exception) {
            LOG.error("Audit-Eintrag fuer Produktverfuegbarkeit konnte nicht geschrieben werden", exception);
        }
    }

    private static String fail(String code, String text) {
        return code + ": " + text;
    }

    private Response error(Response.Status status, String message) {
        return Response.status(status).type(MediaType.APPLICATION_JSON).entity(Map.of("error", message)).build();
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }
}
