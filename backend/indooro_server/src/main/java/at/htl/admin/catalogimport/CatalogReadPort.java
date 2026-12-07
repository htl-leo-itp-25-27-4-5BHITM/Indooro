package at.htl.admin.catalogimport;

import at.htl.model.Product;
import at.htl.service.CatalogStoreResolver.ResolvedStore;

import java.util.Collection;
import java.util.List;
import java.util.Map;

/** Reads the store's own products. */
public interface CatalogReadPort {

    /** More than 10 000 own products, or the read was truncated. */
    class CatalogTooLargeException extends RuntimeException {
        public CatalogTooLargeException(String message) {
            super(message);
        }
    }

    /** The catalogue could not be read; the result of a verification is inconclusive. */
    class CatalogUnavailableException extends RuntimeException {
        public CatalogUnavailableException(String message, Throwable cause) {
            super(message, cause);
        }
    }

    int MAX_PRODUCTS = 10_000;

    List<Product> readOwnProducts(ResolvedStore store);

    /** Present documents by id (absent ids are not in the map). Throws {@link CatalogUnavailableException} when inconclusive. */
    Map<Integer, Product> readByIds(ResolvedStore store, Collection<Integer> ids);
}
