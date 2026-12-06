package at.htl.service;

import at.htl.model.Product;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.jboss.logging.Logger;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.FieldValue;
import org.opensearch.client.opensearch.core.SearchRequest;
import org.opensearch.client.opensearch.core.SearchResponse;
import org.opensearch.client.opensearch.core.search.Hit;

import java.io.IOException;
import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeSet;

/** Looks up which products of one store own which canonical product keys (uniqueness check, design decision 4). */
@ApplicationScoped
public class ProductKeyIndex {

    private static final Logger LOG = Logger.getLogger(ProductKeyIndex.class);

    public static final int MAX_KEYS_PER_CALL = 500;

    @Inject
    OpenSearchClient client;

    @ConfigProperty(name = "opensearch.index")
    String indexName;

    /**
     * Owners per canonical key in the given store, ids ascending. Keys without owner are absent from the map. More than
     * one id for a key means damage from a race and is logged; callers treat it as a conflict. Throws IOException when
     * OpenSearch is unreachable.
     */
    public Map<String, List<Integer>> findOwners(String storeCode, Collection<String> keys) throws IOException {
        List<String> distinct = keys == null ? List.of() : keys.stream().filter(k -> k != null && !k.isBlank()).distinct().toList();
        Map<String, TreeSet<Integer>> found = new LinkedHashMap<>();
        for (int from = 0; from < distinct.size(); from += MAX_KEYS_PER_CALL) {
            List<String> chunk = distinct.subList(from, Math.min(distinct.size(), from + MAX_KEYS_PER_CALL));
            List<FieldValue> values = chunk.stream().map(FieldValue::of).toList();
            SearchRequest request = SearchRequest.of(s -> s
                    .index(indexName)
                    .size(chunk.size() * 2)
                    .query(q -> q.bool(b -> b
                            .filter(f -> f.term(t -> t.field("storeCode").value(FieldValue.of(storeCode))))
                            .filter(f -> f.terms(t -> t.field("productKey").terms(v -> v.value(values)))))));
            SearchResponse<Product> response = client.search(request, Product.class);
            for (Hit<Product> hit : response.hits().hits()) {
                Product product = hit.source();
                if (product != null && product.getProductKey() != null && product.getId() != null) {
                    found.computeIfAbsent(product.getProductKey(), key -> new TreeSet<>()).add(product.getId());
                }
            }
        }
        Map<String, List<Integer>> owners = new LinkedHashMap<>();
        found.forEach((key, ids) -> {
            if (ids.size() > 1) {
                LOG.warnf("Product key %s of store %s is owned by several products: %s", key, storeCode, ids);
            }
            owners.put(key, new ArrayList<>(ids));
        });
        return owners;
    }
}
