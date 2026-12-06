package at.htl.admin.service;

import at.htl.model.Product;
import at.htl.service.OpenSearchService;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;

import java.io.IOException;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

/**
 * Store-scoped lookup through {@link OpenSearchService#getStoreProductsByIds}: the document id is
 * {@code <storeCode>:<id>}, so a product with the same id in another store can never be returned.
 */
@ApplicationScoped
public class OpenSearchOfferCatalog implements OfferCatalog {

    static final int CHUNK = 500;

    @Inject
    OpenSearchService openSearchService;

    @Override
    public Map<Integer, Product> products(String storeCode, Collection<Integer> ids) throws IOException {
        if (ids == null || ids.isEmpty()) {
            return Map.of();
        }
        List<Integer> distinct = ids.stream().filter(Objects::nonNull).distinct().toList();
        Map<Integer, Product> found = new LinkedHashMap<>();
        for (int from = 0; from < distinct.size(); from += CHUNK) {
            found.putAll(openSearchService.getStoreProductsByIds(storeCode,
                    distinct.subList(from, Math.min(distinct.size(), from + CHUNK))));
        }
        return found;
    }
}
