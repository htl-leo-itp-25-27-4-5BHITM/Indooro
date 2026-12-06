package at.htl.admin.catalogimport;

import at.htl.model.Product;
import at.htl.service.CatalogStoreResolver.ResolvedStore;

import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/** In-memory catalogue implementing both ports, with failure injection for apply and rollback tests. */
class FakeCatalog implements CatalogReadPort, CatalogWritePort {

    final Map<Integer, Product> products = new TreeMap<>();
    int upsertCalls;
    int deleteCalls;
    int documentsWritten;
    /** Number of upcoming upsert batches that commit and then report UNKNOWN (timeout after commit). */
    int commitThenUnknown;
    /** Number of upcoming upsert batches that do not commit and report UNKNOWN. */
    int dropThenUnknown;
    /** Fail every upsert after this many documents were written in total (-1 = never): reports UNKNOWN, not committed. */
    int failAfterDocuments = -1;
    boolean readsFail;
    Runnable beforeWrite;

    FakeCatalog(Collection<Product> initial) {
        initial.forEach(p -> products.put(p.getId(), copy(p)));
    }

    static Product copy(Product p) {
        Product copy = new Product(p.getId(), p.getName(), p.getPrice(), p.getLayoutCode(), p.getStoreId(), p.getStoreCode());
        copy.setProductKey(p.getProductKey());
        return copy;
    }

    @Override
    public List<Product> readOwnProducts(ResolvedStore store) {
        if (readsFail) {
            throw new CatalogUnavailableException("down", null);
        }
        if (products.size() > MAX_PRODUCTS) {
            throw new CatalogTooLargeException("too large");
        }
        return products.values().stream().map(FakeCatalog::copy).toList();
    }

    @Override
    public Map<Integer, Product> readByIds(ResolvedStore store, Collection<Integer> ids) {
        if (readsFail) {
            throw new CatalogUnavailableException("down", null);
        }
        Map<Integer, Product> found = new HashMap<>();
        for (Integer id : ids) {
            if (products.containsKey(id)) {
                found.put(id, copy(products.get(id)));
            }
        }
        return found;
    }

    @Override
    public Map<Integer, WriteOutcome> upsert(ResolvedStore store, List<Product> batch) {
        upsertCalls++;
        if (beforeWrite != null) {
            beforeWrite.run();
        }
        Map<Integer, WriteOutcome> result = new LinkedHashMap<>();
        if (dropThenUnknown > 0) {
            dropThenUnknown--;
            batch.forEach(p -> result.put(p.getId(), WriteOutcome.unknown("timeout")));
            return result;
        }
        boolean commit = true;
        boolean unknown = false;
        if (commitThenUnknown > 0) {
            commitThenUnknown--;
            unknown = true;
        }
        List<Product> written = new ArrayList<>();
        for (Product p : batch) {
            if (failAfterDocuments >= 0 && documentsWritten >= failAfterDocuments) {
                result.put(p.getId(), WriteOutcome.unknown("timeout"));
                continue;
            }
            if (commit) {
                products.put(p.getId(), copy(p));
                documentsWritten++;
                written.add(p);
            }
            result.put(p.getId(), unknown ? WriteOutcome.unknown("timeout") : WriteOutcome.saved());
        }
        return result;
    }

    @Override
    public Map<Integer, WriteOutcome> delete(ResolvedStore store, List<Integer> ids) {
        deleteCalls++;
        Map<Integer, WriteOutcome> result = new LinkedHashMap<>();
        for (Integer id : ids) {
            products.remove(id);
            result.put(id, WriteOutcome.saved());
        }
        return result;
    }

    String hash() {
        return CatalogHash.catalog(products.values());
    }
}
