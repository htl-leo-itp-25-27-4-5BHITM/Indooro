package at.htl.service.offline;

import at.htl.model.Product;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.OpenSearchException;
import org.opensearch.client.opensearch._types.SortOrder;
import org.opensearch.client.opensearch._types.query_dsl.Query;
import org.opensearch.client.opensearch.core.SearchRequest;
import org.opensearch.client.opensearch.core.SearchResponse;
import org.opensearch.client.opensearch.core.search.Hit;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;

/**
 * Reads the own products of one store (documents whose {@code storeCode} equals the store code, no global
 * catalogue) from the search index: {@code search_after} on id, 500 per page, at most 20 pages. After 20 full
 * pages one probe request of size 1 decides whether more documents exist (truncated). Returns the stored documents
 * including their availability fields; {@link OfflinePackageBuilder#catalogue} applies the shopper view.
 */
@ApplicationScoped
public class StoreCatalogueExcerptReader {

    static final int PAGE_SIZE = 500;
    static final int MAX_PAGES = 20;

    @Inject
    OpenSearchClient client;

    @ConfigProperty(name = "opensearch.index")
    String indexName;

    public record Excerpt(List<Product> products, boolean truncated) {
    }

    public Excerpt read(String storeCode) {
        String code = storeCode == null ? "" : storeCode.trim();
        if (code.isEmpty()) {
            return new Excerpt(List.of(), false);
        }
        Query query = Query.of(q -> q.term(term -> term.field("storeCode").value(value -> value.stringValue(code))));
        List<Product> loaded = new ArrayList<>();
        List<String> searchAfter = null;
        try {
            for (int page = 0; page < MAX_PAGES; page++) {
                List<Hit<Product>> hits = search(query, PAGE_SIZE, searchAfter);
                hits.stream().map(Hit::source).filter(Objects::nonNull).forEach(loaded::add);
                if (hits.size() < PAGE_SIZE) {
                    return new Excerpt(loaded, false);
                }
                searchAfter = hits.get(hits.size() - 1).sort();
                if (searchAfter == null || searchAfter.isEmpty()) {
                    return new Excerpt(loaded, false);
                }
            }
            boolean more = !search(query, 1, searchAfter).isEmpty();
            return new Excerpt(loaded, more);
        } catch (IOException | OpenSearchException e) {
            throw new CatalogueUnavailableException("Search index is not reachable.", e);
        }
    }

    private List<Hit<Product>> search(Query query, int size, List<String> searchAfter) throws IOException {
        SearchRequest.Builder request = new SearchRequest.Builder()
                .index(indexName)
                .size(size)
                .sort(sortSpec -> sortSpec.field(field -> field.field("id").order(SortOrder.Asc)))
                .query(query);
        if (searchAfter != null) {
            request.searchAfter(searchAfter);
        }
        SearchResponse<Product> response = client.search(request.build(), Product.class);
        return response.hits().hits();
    }
}
