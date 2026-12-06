package at.htl.service;

import at.htl.admin.catalogimport.ActiveLayoutPort;
import at.htl.admin.catalogimport.LayoutCodeChecker;
import at.htl.admin.catalogimport.Reason;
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
    static final String KEY_CHECK_FAILURE = "Schlüsselprüfung fehlgeschlagen; es wurde nichts geschrieben. Bitte später erneut versuchen.";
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
        return write(products, parameterStore, null, null, false);
    }

    /**
     * Like {@link #write(List, ResolvedStore)} for {@code POST /api/admin/products/bulk}: rows whose layout code fails the
     * rules of the store's ACTIVE layout become failed rows (same reason codes and texts as import sessions). Without an
     * active layout, or with {@code indooro.catalog.layout-code-validation=off}, nothing is checked and the message says so.
     */
    public Outcome writeChecked(List<Product> products, ResolvedStore store) {
        if (!"enforce".equalsIgnoreCase(layoutCodeValidation == null ? "enforce" : layoutCodeValidation.trim())) {
            return write(products, store, null, NOT_CHECKED_OFF, true);
        }
        Optional<ActiveLayoutPort.ActiveLayout> layout = activeLayouts.find(store.id());
        if (layout.isEmpty()) {
            return write(products, store, null, NOT_CHECKED_NO_LAYOUT, true);
        }
        return write(products, store, LayoutCodeChecker.fromLayout(layout.get().layoutJson()), null, true);
    }

    /** Write for import sessions: the caller already holds the exclusive store lock, so no writer ticket is taken. */
    public Outcome writeAsImportSession(List<Product> products, ResolvedStore store) {
        return doWrite(products, store, null, null, null, true);
    }

    private Outcome write(List<Product> products, ResolvedStore parameterStore, LayoutCodeChecker checker, String note,
                          boolean checkKeyOwners) {
        Map<UUID, StoreWriteLock.Ticket> tickets = new HashMap<>();
        try {
            return doWrite(products, parameterStore, checker, note, tickets, checkKeyOwners);
        } finally {
            tickets.values().forEach(StoreWriteLock.Ticket::close);
        }
    }

    private Outcome doWrite(List<Product> products, ResolvedStore parameterStore, LayoutCodeChecker checker, String note,
                            Map<UUID, StoreWriteLock.Ticket> tickets, boolean checkKeyOwners) {
        Map<Integer, String> rejectedRows = new HashMap<>();
        List<Product> writable = new ArrayList<>();
        Map<Product, ResolvedStore> targets = new java.util.IdentityHashMap<>();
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
                String keyProblem = normalizeKey(product);
                if (keyProblem != null) {
                    rejectedRows.put(index, keyProblem);
                    continue;
                }
                if (checker != null) {
                    Optional<Reason> problem = checker.checkLayoutCode(product.getLayoutCode());
                    if (problem.isPresent()) {
                        rejectedRows.put(index, problem.get().asMessage());
                        continue;
                    }
                }
                applyStore(product, target);
                writable.add(product);
                targets.put(product, target);
            } catch (CatalogStoreException exception) {
                rejectedRows.put(index, exception.getMessage());
            }
        }

        String keyCheckFailure = null;
        if (!writable.isEmpty()) {
            try {
                checkKeys(products, writable, targets, rejectedRows, checkKeyOwners);
            } catch (IOException e) {
                LOG.error("Error checking product keys", e);
                keyCheckFailure = KEY_CHECK_FAILURE;
            }
            if (keyCheckFailure == null) {
                writable.removeIf(product -> rejectedRows.containsKey(indexOfIdentity(products, product)));
            }
        }

        Set<String> documentIds = new HashSet<>();
        for (Product product : writable) {
            if (!documentIds.add(OpenSearchService.documentId(product))) {
                throw new WebApplicationException("Produkt-IDs müssen innerhalb eines Marktes eindeutig sein.",
                        Response.Status.BAD_REQUEST);
            }
        }

        CatalogBulkResult written = null;
        String transportFailure = null;
        if (keyCheckFailure != null) {
            transportFailure = keyCheckFailure;
        } else if (!writable.isEmpty()) {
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
     * Normalises the key in place (canonical form, null when blank). Returns the "CODE: text" message of a refused key.
     */
    public static String normalizeKey(Product product) {
        ProductKeys.Result result = ProductKeys.normalize(product.getProductKey());
        if (!result.ok()) {
            return result.reasonCode().name() + ": " + result.germanText();
        }
        product.setProductKey(result.canonical());
        return null;
    }

    /** German text of {@code KEY_CONFLICT} for a key owned by the given products (the first one is named). */
    public static String conflictMessage(List<Integer> owners) {
        return "KEY_CONFLICT: Schlüssel ist bereits Produkt " + owners.get(0) + " zugeordnet.";
    }

    private static int indexOfIdentity(List<Product> products, Product product) {
        for (int i = 0; i < products.size(); i++) {
            if (products.get(i) == product) {
                return i;
            }
        }
        return -1;
    }

    /**
     * Rejects rows whose key repeats inside the request (same store) or is owned by another product of the store.
     * Rows without key are never looked up. Owner lookup only when {@code checkKeyOwners}.
     */
    private void checkKeys(List<Product> all, List<Product> writable, Map<Product, ResolvedStore> targets,
                           Map<Integer, String> rejectedRows, boolean checkKeyOwners) throws IOException {
        Map<String, List<Product>> byStoreAndKey = new java.util.LinkedHashMap<>();
        for (Product product : writable) {
            if (product.getProductKey() == null) {
                continue;
            }
            ResolvedStore target = targets.get(product);
            String scope = target == null ? "" : target.storeCode();
            byStoreAndKey.computeIfAbsent(scope + "\u0000" + product.getProductKey(), k -> new ArrayList<>()).add(product);
        }
        Map<String, List<String>> keysByStore = new java.util.LinkedHashMap<>();
        for (List<Product> group : byStoreAndKey.values()) {
            if (group.size() > 1) {
                for (Product product : group) {
                    rejectedRows.put(indexOfIdentity(all, product), "KEY_DUPLICATE_IN_FILE: Schlüssel "
                            + ProductKeys.displayForm(product.getProductKey()) + " kommt mehrfach in der Anfrage vor.");
                }
            } else if (checkKeyOwners && targets.get(group.get(0)) != null) {
                keysByStore.computeIfAbsent(targets.get(group.get(0)).storeCode(), k -> new ArrayList<>())
                        .add(group.get(0).getProductKey());
            }
        }
        for (Map.Entry<String, List<String>> entry : keysByStore.entrySet()) {
            Map<String, List<Integer>> owners = productKeyIndex.findOwners(entry.getKey(), entry.getValue());
            for (Product product : writable) {
                ResolvedStore target = targets.get(product);
                List<Integer> found = product.getProductKey() == null || target == null
                        || !target.storeCode().equals(entry.getKey()) ? null : owners.get(product.getProductKey());
                if (found != null && (found.size() > 1 || !found.get(0).equals(product.getId()))
                        && !rejectedRows.containsKey(indexOfIdentity(all, product))) {
                    List<Integer> others = found.stream().filter(id -> !id.equals(product.getId())).toList();
                    rejectedRows.put(indexOfIdentity(all, product), conflictMessage(others.isEmpty() ? found : others));
                }
            }
        }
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
