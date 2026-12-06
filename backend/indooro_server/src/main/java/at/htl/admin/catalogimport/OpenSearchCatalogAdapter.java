package at.htl.admin.catalogimport;

import at.htl.admin.readiness.StoreProductSource;
import at.htl.model.Product;
import at.htl.service.CatalogBulkResult;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.OpenSearchService;
import at.htl.service.ProductBulkService;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.jboss.logging.Logger;

import java.io.IOException;
import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** OpenSearch implementation of the catalogue ports; writes go through {@link ProductBulkService} (store stamping, refresh). */
@ApplicationScoped
public class OpenSearchCatalogAdapter implements CatalogReadPort, CatalogWritePort {

    private static final Logger LOG = Logger.getLogger(OpenSearchCatalogAdapter.class);

    @Inject
    StoreProductSource source;

    @Inject
    OpenSearchService openSearchService;

    @Inject
    ProductBulkService bulkService;

    @Override
    public List<Product> readOwnProducts(ResolvedStore store) {
        try {
            StoreProductSource.OwnProducts own = source.loadOwnProducts(store.id(), store.storeCode(), MAX_PRODUCTS);
            if (own.truncated()) {
                throw new CatalogTooLargeException("more than " + MAX_PRODUCTS + " products");
            }
            return own.products();
        } catch (IOException e) {
            throw new CatalogUnavailableException("catalogue read failed", e);
        }
    }

    @Override
    public Map<Integer, Product> readByIds(ResolvedStore store, Collection<Integer> ids) {
        try {
            return openSearchService.getStoreProductsByIds(store.storeCode(), ids);
        } catch (IOException | RuntimeException e) {
            throw new CatalogUnavailableException("catalogue verification read failed", e);
        }
    }

    @Override
    public Map<Integer, WriteOutcome> upsert(ResolvedStore store, List<Product> products) {
        List<Product> copy = new ArrayList<>(products.size());
        for (Product p : products) {
            Product c = new Product(p.getId(), p.getName(), p.getPrice(), p.getLayoutCode(), p.getStoreId(), p.getStoreCode());
            c.setProductKey(p.getProductKey());
            copy.add(c);
        }
        try {
            ProductBulkService.Outcome outcome = bulkService.writeAsImportSession(copy, store);
            return toOutcomes(outcome.result());
        } catch (RuntimeException e) {
            LOG.error("Import batch write failed", e);
            return allUnknown(products.stream().map(Product::getId).toList(), "Schreiben fehlgeschlagen: " + e.getMessage());
        }
    }

    @Override
    public Map<Integer, WriteOutcome> delete(ResolvedStore store, List<Integer> ids) {
        try {
            return toOutcomes(CatalogBulkResult.fromRows(openSearchService.deleteProducts(store.storeCode(), ids)));
        } catch (IOException | RuntimeException e) {
            LOG.error("Import batch delete failed", e);
            return allUnknown(ids, "Löschen fehlgeschlagen: " + e.getMessage());
        }
    }

    private static Map<Integer, WriteOutcome> toOutcomes(CatalogBulkResult result) {
        Map<Integer, WriteOutcome> outcomes = new LinkedHashMap<>();
        for (CatalogBulkResult.Row row : result.rows()) {
            int id = Integer.parseInt(row.id());
            outcomes.put(id, switch (row.status()) {
                case "saved" -> WriteOutcome.saved();
                case "failed" -> WriteOutcome.failed(row.reason());
                default -> WriteOutcome.unknown(row.reason());
            });
        }
        return outcomes;
    }

    private static Map<Integer, WriteOutcome> allUnknown(List<Integer> ids, String reason) {
        Map<Integer, WriteOutcome> outcomes = new LinkedHashMap<>();
        ids.forEach(id -> outcomes.put(id, WriteOutcome.unknown(reason)));
        return outcomes;
    }
}
