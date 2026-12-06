package at.htl.service;

import at.htl.admin.catalogimport.ActiveLayoutPort;
import at.htl.admin.catalogimport.LayoutCodeChecker;
import at.htl.admin.catalogimport.Reason;
import at.htl.admin.catalogimport.ReasonCode;
import at.htl.model.Product;
import at.htl.service.CatalogStoreResolver.CatalogStoreException;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.ws.rs.WebApplicationException;
import jakarta.ws.rs.core.Response;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.jboss.logging.Logger;

import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

/**
 * Bulk write of products, shared by the legacy {@code POST /api/products/bulk} and the store-scoped
 * {@code POST /api/admin/products/bulk}. OpenSearch bulk writes are not atomic: items that conflict with the
 * target store are reported as {@code failed} rows, a transport failure marks the written rows as {@code unknown}.
 */
@ApplicationScoped
public class ProductBulkService {

    private static final Logger LOG = Logger.getLogger(ProductBulkService.class);

    public static final int MAX_PRODUCTS_PER_REQUEST = 500;
    public static final String TOO_MANY_PRODUCTS = "Maximal 500 Produkte pro Anfrage.";
    static final String TRANSPORT_FAILURE = "Transport failed; some writes may have persisted. Verify before retrying.";

    /** Request-level problem with a German message for the client (answered as HTTP 400 JSON error). */
    public static class CatalogBulkRequestException extends RuntimeException {
        public CatalogBulkRequestException(String message) {
            super(message);
        }
    }

    /** transportFailed = true means the caller must answer 503; such a result must not be cached for replay. */
    public record Outcome(CatalogBulkResult result, boolean transportFailed) {
    }

    @Inject
    OpenSearchService openSearchService;

    @Inject
    CatalogStoreResolver storeResolver;

    @Inject
    StoreWriteLock writeLock;

    @Inject
    ActiveLayoutPort activeLayouts;

    @Inject
    ProductKeyIndex productKeyIndex;

    /** {@code enforce} (default) or {@code off}: layout code validation of the admin bulk endpoint. */
    @ConfigProperty(name = "indooro.catalog.layout-code-validation", defaultValue = "enforce")
    String layoutCodeValidation;

    public static final String NOT_CHECKED_NO_LAYOUT = "Layout-Code nicht geprüft: kein aktives Layout";
    public static final String NOT_CHECKED_OFF = "Layout-Code nicht geprüft: Prüfung abgeschaltet";

    /**
     * Request-level checks that run before any store lookup: presence, batch size, per-item validation and
     * positive ids. Throws WebApplicationException (400) or CatalogBulkRequestException (400).
     */
    public void validateRequest(List<Product> products) {
        if (products == null || products.isEmpty()) {
            throw new WebApplicationException("Produktliste ist erforderlich.", Response.Status.BAD_REQUEST);
        }
        if (products.size() > MAX_PRODUCTS_PER_REQUEST) {
            throw new CatalogBulkRequestException(TOO_MANY_PRODUCTS);
        }
        products.forEach(ProductBulkService::validateProduct);
        for (Product product : products) {
            if (product.getId() < 1) {
                throw new WebApplicationException("Produkt-IDs müssen positiv sein.", Response.Status.BAD_REQUEST);
            }
        }
    }

    /**
     * Writes the products that belong to the target store and reports one row per submitted product, in request order.
     * parameterStore is the store named by the request (null for the legacy endpoint without storeId/storeCode).
     * Expects the request to have passed {@link #validateRequest(List)}.
     */
    public Outcome write(List<Product> products, ResolvedStore parameterStore) {
        return write(products, parameterStore, null, null);
    }

    /**
     * Like {@link #write(List, ResolvedStore)} for {@code POST /api/admin/products/bulk}: rows whose layout code fails the
     * rules of the store's ACTIVE layout become failed rows (same reason codes and texts as import sessions). Without an
     * active layout, or with {@code indooro.catalog.layout-code-validation=off}, nothing is checked and the message says so.
     */
    public Outcome writeChecked(List<Product> products, ResolvedStore store) {
        if (!"enforce".equalsIgnoreCase(layoutCodeValidation == null ? "enforce" : layoutCodeValidation.trim())) {
            return write(products, store, null, NOT_CHECKED_OFF);
        }
        Optional<ActiveLayoutPort.ActiveLayout> layout = activeLayouts.find(store.id());
        if (layout.isEmpty()) {
            return write(products, store, null, NOT_CHECKED_NO_LAYOUT);
        }
        return write(products, store, LayoutCodeChecker.fromLayout(layout.get().layoutJson()), null);
    }

    /** Write for import sessions: the caller already holds the exclusive store lock, so no writer ticket is taken. */
    public Outcome writeAsImportSession(List<Product> products, ResolvedStore store) {
        return doWrite(products, store, null, null, null);
    }

    private Outcome write(List<Product> products, ResolvedStore parameterStore, LayoutCodeChecker checker, String note) {
        Map<UUID, StoreWriteLock.Ticket> tickets = new HashMap<>();
        try {
            return doWrite(products, parameterStore, checker, note, tickets);
        } finally {
            tickets.values().forEach(StoreWriteLock.Ticket::close);
        }
    }

    private Outcome doWrite(List<Product> products, ResolvedStore parameterStore, LayoutCodeChecker checker, String note,
                            Map<UUID, StoreWriteLock.Ticket> tickets) {
        Map<Integer, String> rejectedRows = new HashMap<>();
        Map<Integer, Product> writableByIndex = new LinkedHashMap<>();
        Map<Integer, String> keyStoreCodes = new HashMap<>();
        for (int index = 0; index < products.size(); index++) {
            Product product = products.get(index);
            try {
                ResolvedStore itemStore = storeResolver.resolveOptional(product.getStoreId(), product.getStoreCode());
                if (itemStore != null && parameterStore != null && !itemStore.id().equals(parameterStore.id())) {
                    throw new CatalogStoreException("Markt des Produkts widerspricht dem Parameter storeId/storeCode.");
                }
                ResolvedStore target = itemStore != null ? itemStore : parameterStore;
                if (tickets != null && target != null && !tickets.containsKey(target.id())) {
                    tickets.put(target.id(), writeLock.acquireWriter(target.id()));
                }
                ProductKeys.Result key = ProductKeys.normalize(product.getProductKey());
                if (!key.ok()) {
                    rejectedRows.put(index, key.reasonCode().name() + ": " + key.germanText());
                    continue;
                }
                product.setProductKey(key.canonical());
                if (checker != null) {
                    Optional<Reason> problem = checker.checkLayoutCode(product.getLayoutCode());
                    if (problem.isPresent()) {
                        rejectedRows.put(index, problem.get().asMessage());
                        continue;
                    }
                }
                applyStore(product, target);
                writableByIndex.put(index, product);
                if (key.hasKey()) {
                    keyStoreCodes.put(index, target == null ? "" : target.storeCode());
                }
            } catch (CatalogStoreException exception) {
                rejectedRows.put(index, exception.getMessage());
            }
        }

        String keyLookupFailure = null;
        try {
            rejectedRows.putAll(checkKeys(writableByIndex, keyStoreCodes));
        } catch (IOException e) {
            LOG.error("Error looking up product keys", e);
            keyLookupFailure = TRANSPORT_FAILURE;
        }
        rejectedRows.keySet().forEach(writableByIndex::remove);
        List<Product> writable = new ArrayList<>(writableByIndex.values());

        Set<String> documentIds = new HashSet<>();
        for (Product product : writable) {
            if (!documentIds.add(OpenSearchService.documentId(product))) {
                throw new WebApplicationException("Produkt-IDs müssen innerhalb eines Marktes eindeutig sein.",
                        Response.Status.BAD_REQUEST);
            }
        }

        CatalogBulkResult written = null;
        String transportFailure = keyLookupFailure;
        if (!writable.isEmpty() && keyLookupFailure == null) {
            try {
                written = openSearchService.indexProducts(writable);
            } catch (IOException e) {
                LOG.error("Error bulk indexing products", e);
                transportFailure = TRANSPORT_FAILURE;
            }
        }

        List<CatalogBulkResult.Row> rows = new ArrayList<>(products.size());
        int writtenPosition = 0;
        for (int index = 0; index < products.size(); index++) {
            String productId = String.valueOf(products.get(index).getId());
            if (rejectedRows.containsKey(index)) {
                rows.add(new CatalogBulkResult.Row(index + 1, productId, "failed", rejectedRows.get(index)));
                continue;
            }
            if (written != null) {
                CatalogBulkResult.Row source = written.rows().get(writtenPosition);
                rows.add(new CatalogBulkResult.Row(index + 1, productId, source.status(), source.reason()));
            } else {
                rows.add(new CatalogBulkResult.Row(index + 1, productId, "unknown", transportFailure));
            }
            writtenPosition++;
        }
        CatalogBulkResult result = CatalogBulkResult.fromRows(rows);
        if (note != null) {
            result = new CatalogBulkResult(result.message() + ". " + note, result.count(), result.saved(), result.failed(),
                    result.unknown(), result.rows());
        }
        return new Outcome(result, transportFailure != null);
    }

    /**
     * Key rules of the write paths (design decision 4): the same key twice in one request (same store) fails both rows,
     * a key owned by another product of the store fails the row. Rows of products without a store skip the owner check.
     * Returns the failed rows by request index. Throws IOException when OpenSearch is unreachable.
     */
    private Map<Integer, String> checkKeys(Map<Integer, Product> candidates, Map<Integer, String> storeCodeByIndex)
            throws IOException {
        Map<Integer, String> failed = new HashMap<>();
        Map<String, List<Integer>> rowsByStoreKey = new LinkedHashMap<>();
        for (Integer index : storeCodeByIndex.keySet()) {
            Product product = candidates.get(index);
            rowsByStoreKey.computeIfAbsent(storeCodeByIndex.get(index) + "|" + product.getProductKey(),
                    k -> new ArrayList<>()).add(index);
        }
        Map<String, Set<String>> keysByStore = new LinkedHashMap<>();
        for (List<Integer> rows : rowsByStoreKey.values()) {
            if (rows.size() > 1) {
                for (Integer index : rows) {
                    failed.put(index, ReasonCode.KEY_DUPLICATE_IN_FILE.name() + ": Schlüssel \""
                            + candidates.get(index).getProductKey() + "\" kommt in dieser Anfrage mehrfach vor.");
                }
            } else {
                Integer index = rows.get(0);
                keysByStore.computeIfAbsent(storeCodeByIndex.get(index), k -> new LinkedHashSet<>())
                        .add(candidates.get(index).getProductKey());
            }
        }
        for (Map.Entry<String, Set<String>> entry : keysByStore.entrySet()) {
            if (entry.getKey().isEmpty()) {
                continue;
            }
            Map<String, List<Integer>> owners = productKeyIndex.findOwners(entry.getKey(), entry.getValue());
            for (Integer index : storeCodeByIndex.keySet()) {
                Product product = candidates.get(index);
                if (failed.containsKey(index) || !entry.getKey().equals(storeCodeByIndex.get(index))) {
                    continue;
                }
                List<Integer> owning = owners.get(product.getProductKey());
                if (owning == null || owning.isEmpty() || (owning.size() == 1 && owning.get(0).equals(product.getId()))) {
                    continue;
                }
                List<Integer> others = owning.stream().filter(id -> !id.equals(product.getId())).toList();
                failed.put(index, keyConflictMessage(others));
            }
        }
        return failed;
    }

    /**
     * Normalises the key of a single product in place. Returns the German "CODE: text" message when the key is refused
     * (the caller answers 400), otherwise null.
     */
    public static String normalizeKeyInPlace(Product product) {
        ProductKeys.Result key = ProductKeys.normalize(product.getProductKey());
        if (!key.ok()) {
            return key.reasonCode().name() + ": " + key.germanText();
        }
        product.setProductKey(key.canonical());
        return null;
    }

    /** "KEY_CONFLICT: ..." text naming the owning product ids. */
    public static String keyConflictMessage(List<Integer> owningIds) {
        String ids = owningIds.stream().map(String::valueOf).collect(java.util.stream.Collectors.joining(", "));
        return ReasonCode.KEY_CONFLICT.name() + ": Schlüssel ist bereits Produkt " + ids + " zugeordnet.";
    }

    /** Store of a product that names no store itself (storeId and storeCode both blank). */
    public static boolean hasNoStore(Product product) {
        return isBlank(product.getStoreId()) && isBlank(product.getStoreCode());
    }

    public static void applyStore(Product product, ResolvedStore store) {
        product.setStoreId(store.id().toString());
        product.setStoreCode(store.storeCode());
    }

    public static void validateProduct(Product product) {
        if (product == null) {
            throw new WebApplicationException("Produktdaten fehlen.", Response.Status.BAD_REQUEST);
        }
        if (product.getId() == null) {
            throw new WebApplicationException("Produkt-ID ist erforderlich.", Response.Status.BAD_REQUEST);
        }
        if (product.getName() == null || product.getName().isBlank()) {
            throw new WebApplicationException("Produktname ist erforderlich.", Response.Status.BAD_REQUEST);
        }
        if (product.getPrice() == null || product.getPrice() < 0) {
            throw new WebApplicationException("Preis ist erforderlich und darf nicht negativ sein.", Response.Status.BAD_REQUEST);
        }
        if (product.getLayoutCode() == null || product.getLayoutCode().isBlank()) {
            throw new WebApplicationException("Layout-Code ist erforderlich.", Response.Status.BAD_REQUEST);
        }
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }
}
