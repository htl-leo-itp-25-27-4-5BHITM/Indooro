package at.htl.service;

import at.htl.model.Product;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * Data side of the search quality test: query file, catalogue files and port resolution. No OpenSearch, no CDI,
 * so the data check test runs everywhere. The queries are self-written; the catalogues are the demo catalogue
 * plus invented extra products. None of it is production or user data.
 */
final class SearchQualityData {

    static final String ENV_PORT = "SEARCH_QUALITY_PORT";
    static final String ENV_FALLBACK_PORT = "STORE_ISOLATION_OPENSEARCH_PORT";
    static final int DEFAULT_PORT = 9201;
    static final int MIN_QUERIES_PER_KIND = 5;

    static final Path DEMO_CATALOG = Path.of("../../demoproducts.ndjson");
    static final String EXTRA_PRODUCTS_RESOURCE = "/search-quality/extra-products.ndjson";
    static final String QUERIES_RESOURCE = "/search-quality/queries.csv";

    private SearchQualityData() {
    }

    /** One judged query. {@code top1} is the product id that must be ranked first, or null. */
    record QueryCase(String query, Set<Integer> relevantIds, String kind, Integer top1) {}

    /**
     * Port of the OpenSearch used by the quality test: {@code SEARCH_QUALITY_PORT}, then
     * {@code STORE_ISOLATION_OPENSEARCH_PORT} (the variable CI already sets), then 9201.
     */
    static int resolvePort(Map<String, String> env) {
        for (String key : List.of(ENV_PORT, ENV_FALLBACK_PORT)) {
            String raw = env.get(key);
            if (raw != null && !raw.isBlank()) {
                return Integer.parseInt(raw.trim());
            }
        }
        return DEFAULT_PORT;
    }

    /** Environment first, then system properties of the same name. */
    static int configuredPort() {
        java.util.HashMap<String, String> merged = new java.util.HashMap<>();
        for (String key : List.of(ENV_PORT, ENV_FALLBACK_PORT)) {
            String value = System.getenv(key);
            if (value == null || value.isBlank()) value = System.getProperty(key);
            if (value != null) merged.put(key, value);
        }
        return resolvePort(merged);
    }

    /** Columns: {@code query,relevantIds,kind[,top1]}; the old three-column rows keep working. */
    static List<QueryCase> parseQueries(String content) {
        String text = content.replace("\uFEFF", "");
        List<String> lines = text.lines().toList();
        List<QueryCase> cases = new ArrayList<>();
        for (int i = 1; i < lines.size(); i++) { // line 0 = header
            String line = lines.get(i);
            if (line.isBlank()) continue;
            String[] parts = line.split(",", -1);
            if (parts.length != 3 && parts.length != 4) {
                throw new IllegalStateException("queries.csv line " + (i + 1) + " has " + parts.length
                        + " columns (expected 3 or 4): " + line);
            }
            Set<Integer> relevant = Arrays.stream(parts[1].split("\\|"))
                    .map(String::trim)
                    .filter(s -> !s.isEmpty())
                    .map(Integer::valueOf)
                    .collect(Collectors.toCollection(LinkedHashSet::new));
            Integer top1 = parts.length == 4 && !parts[3].isBlank() ? Integer.valueOf(parts[3].trim()) : null;
            cases.add(new QueryCase(parts[0].trim(), relevant, parts[2].trim(), top1));
        }
        return cases;
    }

    static List<QueryCase> loadQueries() throws IOException {
        return parseQueries(readResource(QUERIES_RESOURCE));
    }

    /** Demo catalogue followed by the extra products. */
    static List<Product> loadCatalog() throws IOException {
        if (!Files.exists(DEMO_CATALOG)) {
            throw new IllegalStateException("Catalogue not found: " + DEMO_CATALOG.toAbsolutePath());
        }
        List<Product> products = new ArrayList<>(parseNdjson(Files.readString(DEMO_CATALOG, StandardCharsets.UTF_8)));
        products.addAll(parseNdjson(readResource(EXTRA_PRODUCTS_RESOURCE)));
        return products;
    }

    /** Bulk action lines ({@code {"index": ...}}) have no {@code id} field and are skipped. */
    static List<Product> parseNdjson(String ndjson) throws IOException {
        ObjectMapper mapper = new ObjectMapper();
        List<Product> products = new ArrayList<>();
        for (String line : ndjson.split("\\R")) {
            if (line.isBlank()) continue;
            JsonNode node = mapper.readTree(line);
            if (node.has("id")) {
                products.add(mapper.treeToValue(node, Product.class));
            }
        }
        return products;
    }

    static String readResource(String resource) throws IOException {
        try (InputStream in = SearchQualityData.class.getResourceAsStream(resource)) {
            Objects.requireNonNull(in, resource + " not on the classpath");
            return new String(in.readAllBytes(), StandardCharsets.UTF_8);
        }
    }
}
