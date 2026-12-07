package at.htl.service;

import at.htl.admin.dto.CommonDtos;
import at.htl.model.Product;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.ws.rs.WebApplicationException;
import jakarta.ws.rs.core.Response;
import org.jboss.logging.Logger;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.opensearch.client.json.JsonData;
import org.opensearch.client.opensearch.OpenSearchClient;
import org.opensearch.client.opensearch._types.Script;
import org.opensearch.client.opensearch._types.FieldValue;
import org.opensearch.client.opensearch._types.OpenSearchException;
import org.opensearch.client.opensearch._types.Result;
import org.opensearch.client.opensearch._types.Refresh;
import org.opensearch.client.opensearch._types.SortOrder;
import org.opensearch.client.opensearch._types.mapping.FieldType;
import org.opensearch.client.opensearch._types.mapping.Property;
import org.opensearch.client.opensearch._types.mapping.TypeMapping;
import org.opensearch.client.opensearch._types.query_dsl.BoolQuery;
import org.opensearch.client.opensearch._types.query_dsl.Query;
import org.opensearch.client.opensearch._types.query_dsl.Operator;
import org.opensearch.client.opensearch.core.*;
import org.opensearch.client.opensearch.core.search.Hit;
import org.opensearch.client.opensearch.indices.ExistsRequest;
import org.opensearch.client.opensearch.indices.GetIndexRequest;
import org.opensearch.client.opensearch.indices.GetIndexResponse;
import org.opensearch.client.opensearch.indices.GetMappingRequest;
import org.opensearch.client.opensearch.indices.GetMappingResponse;
import org.opensearch.client.opensearch.indices.IndexState;
import org.opensearch.client.opensearch.indices.PutMappingRequest;
import org.opensearch.client.opensearch.indices.RefreshRequest;
import org.opensearch.client.opensearch.indices.UpdateAliasesRequest;
import org.opensearch.client.opensearch.indices.get_mapping.IndexMappingRecord;
import org.opensearch.client.opensearch.indices.update_aliases.Action;

import java.io.IOException;
import java.text.Collator;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.TimeUnit;
import java.util.function.Consumer;
import java.util.function.Function;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

@ApplicationScoped
public class OpenSearchService {

    private static final Logger LOG = Logger.getLogger(OpenSearchService.class);
    static final String PRODUCT_KEY_FIELD = "productKey";
    private static final float UPSELL_TRIGGER_BOOST = 3.0f;
    private static final float UPSELL_COMPLEMENT_BOOST = 2.0f;
    private static final float UPSELL_BASE_BOOST = 0.1f;
    private static final String ROUTABLE_LAYOUT_SCRIPT ="doc['layoutCode'].size() != 0 && /[0-9]{1,4}\\/[0-9]{1,3}\\/[0-9]{1,2}\\/[0-9]{1,2}/.matcher(doc['layoutCode'].value.trim()).matches()";

    /** Ergebnis eines Reindex: Quelle, Zielindex und die beiden verglichenen Dokumentzahlen. */
    public record ReindexResult(String source, String target, long sourceCount, long targetCount, String status) {}

    /**
     * Ergebnis der Alias-Umschaltung. {@code previous} sind die Versionsindizes, die den Alias vorher trugen;
     * fuer einen Rollback genuegt ein erneuter Aufruf von {@link #activateIndex(String, boolean)} mit einem dieser Namen
     * (bei abweichenden Dokumentzahlen mit {@code force=true}, siehe {@link #activateIndex(String, boolean)}).
     */
    public record ActivateResult(String alias, String index, List<String> previous) {}

    /** Ein Versionsindex {@code <prefix><N>}; {@code docCount} ist null, wenn die Zaehlung fehlschlug. */
    public record IndexVersion(String name, Long docCount, boolean active) {}

    /**
     * Zustand der Suchindizes fuer die Admin-Seite: Alias, Quellindex mit Dokumentzahl, die Versionsindizes
     * (aufsteigend nach Nummer) und die Versionen, die den Alias tragen. Eine nicht ermittelte Zahl ist null.
     */
    public record IndexOverview(String alias, String sourceIndex, Long sourceCount, List<String> activeIndices,
                                List<IndexVersion> versions) {}

    /**
     * Ergebnis der Mapping-Pruefung: {@code supported} = Subfelder {@code name.prefix} und {@code name.parts},
     * {@code compound} = Subfeld {@code name.compound} (eigener Schalter, weil ein Altindex das eine ohne das andere haben kann).
     */
    private record NameSubfieldSupport(boolean supported, boolean compound, long checkedAtNanos) {}

    /**
     * Wie lange ein Mapping-Ergebnis gilt. Mehrere Backend-Instanzen kennen nur ihren eigenen Cache; nach einer
     * Alias-Umschaltung auf einer anderen Instanz wird der Stand spaetestens nach diesem Intervall neu gelesen.
     */
    static final long NAME_SUBFIELD_CACHE_NANOS = TimeUnit.SECONDS.toNanos(60);

    private static final String NAME_PREFIX_SUBFIELD = "prefix";
    private static final String NAME_PARTS_SUBFIELD = "parts";
    private static final String NAME_COMPOUND_SUBFIELD = "compound";

    @Inject
    OpenSearchClient client;

    /** Boost des Kategorie-Hints: unter Wortvolltreffer (4) und exaktem Namen (10). */
    static final float CATEGORY_HINT_BOOST = 2f;

    @Inject
    SearchCategoryHints categoryHints;

    @ConfigProperty(name = "opensearch.index")
    String indexName;

    @ConfigProperty(name = "opensearch.index-prefix")
    String indexPrefix;

    @ConfigProperty(name = "opensearch.alias")
    String aliasName;

    /** Cache der Mapping-Pruefung. {@code null}: unbekannt oder letzte Abfrage fehlgeschlagen (dann nicht gecacht). */
    private volatile NameSubfieldSupport nameSubfieldSupport;

    /**
     * Sucht Produkte anhand eines Suchbegriffs
     */
    public List<Product> searchProducts(String query, Integer size) throws IOException {
        return searchProducts(query, size, null, null);
    }

    public List<Product> searchProducts(String query, Integer size, String storeId, String storeCode) throws IOException {
        final Integer finalSize = (size == null) ? 10 : size;
        final String q = query.trim();
        final String normalizedStoreId = normalizeStoreIdFilter(storeId);
        final String normalizedStoreCode = normalizeOptionalFilter(storeCode);
        // Subfelder name.prefix / name.parts existieren nur in Indizes mit neuem Mapping. In einem Altindex
        // wuerden diese Klauseln still nichts treffen; deshalb nur dann ins Query aufnehmen, wenn das Mapping sie hat.
        final List<String> categoryCodes = categoryHintCodes(q);
        final NameSubfieldSupport subfieldSupport = nameSubfieldSupport();
        final boolean withNameSubfields = subfieldSupport.supported();
        final boolean withCompound = subfieldSupport.compound();
        final List<String> compoundUnits = withCompound ? compoundUnits(q) : List.of();

        SearchRequest searchRequest = SearchRequest.of(s -> s
                .index(indexName)
                .size(finalSize)
                .query(qry -> qry.bool(outer -> {
                    // Aeusseres bool: die Textklauseln stehen in einem inneren bool als MUST. Der Kategorie-Hint
                    // (should, boost 2) kann damit nur umsortieren und nie Treffer hinzufuegen.
                    outer.must(textMust -> textMust.bool(b -> {
                    b
                            // 1) Exakter Name in Originalschreibweise (z.B. "Nutella") => maximaler Boost
                            .should(sh -> sh.term(t -> t
                                    .field("name.keyword")
                                    .value(v -> v.stringValue(q))
                                    .boost(10f)
                            ))
                            // 2) Phrase (z.B. "Milch 1L")
                            .should(sh -> sh.matchPhrase(mp -> mp
                                    .field("name")
                                    .query(q)
                                    .boost(6f)
                            ))
                            // 3) Alle Wörter im Namen, deutsche Analyse (Umlaute, Stamm, Synonyme)
                            .should(sh -> sh.match(m -> m
                                    .field("name")
                                    .query(FieldValue.of(q))
                                    .operator(Operator.And)
                                    .boost(4f)
                            ));
                    // 4) Präfix beim Tippen ("backp" => "Backpulver"), nur mit Subfeld name.prefix
                    if (withNameSubfields) {
                        b.should(sh -> sh.match(m -> m
                                .field("name.prefix")
                                .query(FieldValue.of(q))
                                .operator(Operator.And)
                                .boost(3f)
                        ));
                    }
                    b
                            // 5) Tippfehler ("Nutela", "Milsch"); erste Buchstaben bleiben stabil
                            .should(sh -> sh.match(m -> m
                                    .field("name")
                                    .query(FieldValue.of(q))
                                    .fuzziness("AUTO")
                                    .prefixLength(0)
                                    .maxExpansions(50)
                                    .operator(Operator.And)
                                    .boost(1.5f)
                            ));
                    // 6) Wortteile innerhalb eines Namens ("wasser" in "Mineralwasser"), nur mit Subfeld name.parts
                    if (withNameSubfields) {
                        b.should(sh -> sh.match(m -> m
                                .field("name.parts")
                                .query(FieldValue.of(q))
                                .operator(Operator.And)
                                .boost(1f)
                        ));
                    }
                    // 6c) Komposita ("Vollmilchschokolade" findet "Schokolade Vollmilch"), nur mit Subfeld name.compound.
                    // Boost 2: unter Wortvolltreffer (4) und Praefix (3), ueber den Zeichen-n-Grammen (1).
                    // 6d) EP-96: ist ein Suchbegriff zerlegbar, ersetzt eine Klausel mit allen Teilen als must 6c
                    // (Boost 2, unter Wortvolltreffer 4): die Teile eines Begriffs liegen im Index auf einer Position
                    // und waeren sonst Alternativen, ein Teil allein genuegte.
                    if (withCompound && compoundUnits.isEmpty()) {
                        b.should(sh -> sh.match(m -> m
                                .field("name.compound")
                                .query(FieldValue.of(q))
                                .operator(Operator.And)
                                .boost(2f)
                        ));
                    } else if (withCompound) {
                        b.should(sh -> sh.bool(parts -> {
                            compoundUnits.forEach(unit -> parts.must(mu -> mu.match(m -> m
                                    .field("name.compound")
                                    .query(FieldValue.of(unit))
                                    .operator(Operator.And)
                            )));
                            return parts.boost(COMPOUND_PARTS_BOOST);
                        }));
                    }
                    b
                            // 6b) Entspannt: bei mehreren Suchwoertern genuegen 75 % ("frische milch" findet "Frischmilch")
                            .should(sh -> sh.match(m -> m
                                    .field("name")
                                    .query(FieldValue.of(q))
                                    .operator(Operator.Or)
                                    .minimumShouldMatch("75%")
                                    .boost(0.6f)
                            ))
                            // 7) layoutCode exakt (bestehendes Verhalten)
                            .should(sh -> sh.term(t -> t
                                    .field("layoutCode")
                                    .value(v -> v.stringValue(q))
                                    .boost(6f)
                            ))
                            .minimumShouldMatch("1");
                    return b;
                    }));
                    // Kategorie-Hint: Produkte im Regal der erkannten Kategorie weiter nach oben (nur Umsortierung)
                    categoryCodes.forEach(code -> addCategoryShoulds(outer, code, CATEGORY_HINT_BOOST));

                    applyReadScope(outer, normalizedStoreId, normalizedStoreCode);
                    return outer;
                }))
        );

        SearchResponse<Product> response = client.search(searchRequest, Product.class);

        return response.hits().hits().stream()
                .map(Hit::source)
                .filter(p -> p != null)
                .collect(Collectors.toList());
    }

    /** Boost der Teile-Klausel 6d (EP-96): wie 6c, unter dem Wortvolltreffer (4); 2 und 3 messen gleich (Qualitaetstest). */
    static final float COMPOUND_PARTS_BOOST = 2f;

    /** Zerlegt einen Suchbegriff in Teile (EP-96); Test-Naht: ein Test ersetzt sie durch eine werfende Funktion. */
    Function<String, List<String>> compoundSplitter = CompoundQuerySplitter::split;

    private final Set<String> warnedSplitterCauses = ConcurrentHashMap.newKeySet();

    /**
     * Einheiten fuer Klausel 6d: je Teil eines zerlegten Begriffs und je unzerlegtem Begriff eine. Leer, wenn kein
     * Begriff zerlegbar ist (dann bleibt Klausel 6c) oder die Zerlegung fehlschlaegt (eine Warnung je Ursache).
     */
    private List<String> compoundUnits(String query) {
        try {
            List<String> units = new ArrayList<>();
            boolean anySplit = false;
            for (String term : query.split("[\\s\\-]+")) {
                String stripped = CompoundQuerySplitter.stripEdgePunctuation(term);
                if (stripped.isEmpty()) {
                    continue;
                }
                List<String> parts = compoundSplitter.apply(stripped);
                if (parts != null && parts.size() >= 2) {
                    anySplit = true;
                    units.addAll(parts);
                } else {
                    units.add(stripped);
                }
            }
            return anySplit ? units : List.of();
        } catch (RuntimeException e) {
            if (warnedSplitterCauses.add(e.getClass().getName())) {
                LOG.warn("Zerlegung der Suchbegriffe fehlgeschlagen, Suche mit Klausel 6c: " + e);
            }
            return List.of();
        }
    }

    /** Kategorie-Codes fuer den Hint; jeder Fehler ergibt keinen Hint (die Suche laeuft normal weiter). */
    private List<String> categoryHintCodes(String query) {
        if (categoryHints == null) {
            return List.of();
        }
        try {
            return categoryHints.codesFor(query).stream().map(String::valueOf).toList();
        } catch (RuntimeException e) {
            LOG.warn("Kategorie-Hint nicht verfuegbar, Suche ohne Hint: " + e.getMessage());
            return List.of();
        }
    }

    /**
     * Holt ein Produkt anhand seiner Produkt-ID (nicht der Dokument-ID). Ohne Store-Angabe liefert die Suche
     * das erste Treffer-Produkt ueber alle Maerkte.
     */
    public Product getProductById(Integer id) throws IOException {
        return findProductById(id, null, null, false);
    }

    /** Store-scoped lookup; without storeId and storeCode only documents without storeCode (legacy) match. */
    public Product getProductById(Integer id, String storeId, String storeCode) throws IOException {
        return findProductById(id, storeId, storeCode, true);
    }

    private Product findProductById(Integer id, String storeId, String storeCode, boolean failClosed) throws IOException {
        final String normalizedStoreId = normalizeStoreIdFilter(storeId);
        final String normalizedStoreCode = normalizeOptionalFilter(storeCode);

        SearchRequest searchRequest = SearchRequest.of(s -> s
                .index(indexName)
                .size(1)
                .query(q -> q.bool(b -> {
                    b.filter(filter -> filter.term(term -> term
                            .field("id")
                            .value(FieldValue.of(id.intValue()))
                    ));
                    if (failClosed) {
                        applyReadScope(b, normalizedStoreId, normalizedStoreCode);
                    } else {
                        applyStoreFilter(b, normalizedStoreId, normalizedStoreCode);
                    }
                    return b;
                }))
        );

        SearchResponse<Product> response = client.search(searchRequest, Product.class);
        return response.hits().hits().stream()
                .map(Hit::source)
                .filter(Objects::nonNull)
                .findFirst()
                .orElse(null);
    }

    /**
     * Holt mehrere Produkte per Produkt-ID in einer Anfrage, ohne Store-Filter wie {@link #getProductById(Integer)}.
     * Die Dokument-IDs sind `<storeCode>:<id>`, daher wird ueber das Feld `id` gesucht statt per mget ueber `_id`.
     * Je Produkt-ID liefert `collapse` hoechstens einen Treffer. Fehlende Produkte fehlen in der Map.
     * Eine leere Eingabe ergibt eine leere Map ohne Anfrage.
     */
    public Map<String, Product> getProductsByIds(Collection<String> productIds) throws IOException {
        if (productIds == null || productIds.isEmpty()) {
            return Map.of();
        }
        List<FieldValue> values = productIds.stream()
                .map(this::parseProductId)
                .filter(Objects::nonNull)
                .distinct()
                .map(id -> FieldValue.of(id.intValue()))
                .toList();
        if (values.isEmpty()) {
            return Map.of();
        }

        SearchRequest searchRequest = SearchRequest.of(s -> s
                .index(indexName)
                .size(values.size())
                .query(q -> q.terms(t -> t
                        .field("id")
                        .terms(terms -> terms.value(values))
                ))
                .collapse(c -> c.field("id"))
        );

        SearchResponse<Product> response = client.search(searchRequest, Product.class);
        return response.hits().hits().stream()
                .map(Hit::source)
                .filter(Objects::nonNull)
                .collect(Collectors.toMap(
                        product -> String.valueOf(product.getId()),
                        product -> product,
                        (first, second) -> first,
                        LinkedHashMap::new));
    }

    /**
     * Holt mehrere Produkte per numerischer Produkt-ID in einer Anfrage, ueber alle Maerkte wie {@link #getProductById(Integer)}
     * ohne Store-Filter. Liegt eine ID in mehreren Markt-Dokumenten, gewinnt das in storeCode aufsteigend erste Dokument
     * (`collapse` liefert je ID hoechstens einen Treffer). Fehlende Produkte fehlen in der Map, leere Eingabe ergibt
     * eine leere Map ohne Anfrage.
     */
    public Map<Integer, Product> getProductsByNumericIds(Collection<Integer> productIds) throws IOException {
        if (productIds == null || productIds.isEmpty()) {
            return Map.of();
        }
        List<FieldValue> values = productIds.stream()
                .filter(Objects::nonNull)
                .distinct()
                .map(id -> FieldValue.of(id.intValue()))
                .toList();
        if (values.isEmpty()) {
            return Map.of();
        }

        SearchRequest searchRequest = SearchRequest.of(s -> s
                .index(indexName)
                .size(values.size())
                .query(q -> q.terms(t -> t
                        .field("id")
                        .terms(terms -> terms.value(values))
                ))
                .collapse(c -> c.field("id"))
                .sort(sort -> sort.field(field -> field.field("storeCode")
                        .order(SortOrder.Asc)
                        .unmappedType(FieldType.Keyword)))
        );

        SearchResponse<Product> response = client.search(searchRequest, Product.class);
        Map<Integer, Product> products = new LinkedHashMap<>();
        for (Hit<Product> hit : response.hits().hits()) {
            Product product = hit.source();
            if (product != null && product.getId() != null) {
                products.putIfAbsent(product.getId(), product);
            }
        }
        return products;
    }

    private Integer parseProductId(String productId) {
        if (productId == null) {
            return null;
        }
        try {
            return Integer.valueOf(productId.trim());
        } catch (NumberFormatException exception) {
            return null;
        }
    }

    /**
     * Holt Produkte eines Marktes. Ohne storeId und storeCode nur Produkte ohne storeCode (Altbestand).
     */
    public List<Product> getAllProducts(Integer size, String storeId, String storeCode) throws IOException {
        final Integer finalSize = (size == null) ? 100 : size;
        final String normalizedStoreId = normalizeStoreIdFilter(storeId);
        final String normalizedStoreCode = normalizeOptionalFilter(storeCode);

        SearchRequest searchRequest = SearchRequest.of(s -> s
                .index(indexName)
                .query(q -> q.bool(b -> {
                    b.must(m -> m.matchAll(ma -> ma));
                    applyReadScope(b, normalizedStoreId, normalizedStoreCode);
                    return b;
                }))
                .size(finalSize)
        );

        SearchResponse<Product> response = client.search(searchRequest, Product.class);

        return response.hits().hits().stream()
                .map(Hit::source)
                .collect(Collectors.toList());
    }

    /** Admin paging restricted to one store (storeId and/or storeCode, both from the resolved store). */
    public CommonDtos.PageResponse<Product> searchAdminProductsPage(String query, int page, int size,
                                                                     String sort, Boolean routable,
                                                                     String storeId, String storeCode) throws IOException {
        return searchAdminProductsPage(query, page, size, sort, routable, null, storeId, storeCode);
    }

    /** Like above with an optional availability filter ({@code AVAILABLE}, {@code UNAVAILABLE}, {@code RELOCATED}; AVAILABLE = no value stored). */
    public CommonDtos.PageResponse<Product> searchAdminProductsPage(String query, int page, int size,
                                                                     String sort, Boolean routable, String availability,
                                                                     String storeId, String storeCode) throws IOException {
        String q = query == null ? "" : query.trim();
        long offset = (long) Math.max(page, 0) * Math.max(size, 1);
        String normalizedSort = sort == null ? "id" : sort;
        Query productQuery = buildAdminProductQuery(q, routable, availability,
                normalizeStoreIdFilter(storeId), normalizeOptionalFilter(storeCode));
        List<Product> allProducts = new ArrayList<>();
        long total = 0;
        List<String> searchAfter = null;
        final int batchSize = 500;
        while (true) {
            SearchRequest.Builder request = new SearchRequest.Builder()
                    .index(indexName)
                    .size(batchSize)
                    .trackTotalHits(track -> track.enabled(true))
                    .sort(sortSpec -> sortSpec.field(field -> field.field("id").order(SortOrder.Asc)))
                    .query(productQuery);
            if (searchAfter != null) request.searchAfter(searchAfter);
            SearchResponse<Product> response = client.search(request.build(), Product.class);
            if (searchAfter == null && response.hits().total() != null) total = response.hits().total().value();
            List<Hit<Product>> hits = response.hits().hits();
            hits.stream().map(Hit::source).filter(product -> product != null).forEach(allProducts::add);
            if (hits.size() < batchSize || hits.isEmpty()) break;
            searchAfter = hits.get(hits.size() - 1).sort();
            if (searchAfter == null || searchAfter.isEmpty()) break;
        }
        if (total == 0) total = allProducts.size();
        allProducts.sort(productComparator(normalizedSort));
        int start = (int) Math.min(offset, allProducts.size());
        int end = (int) Math.min((long) start + size, allProducts.size());
        return new CommonDtos.PageResponse<>(allProducts.subList(start, end), page, size, total);
    }

    Query buildAdminProductQuery(String q, Boolean routable, String storeId, String storeCode) {
        return buildAdminProductQuery(q, routable, null, storeId, storeCode);
    }

    Query buildAdminProductQuery(String q, Boolean routable, String availability, String storeId, String storeCode) {
        if (q.isEmpty() && routable == null && availability == null && storeId == null && storeCode == null) {
            return Query.of(query -> query.matchAll(matchAll -> matchAll));
        }
        return Query.of(query -> query.bool(bool -> {
            if (q.isEmpty()) {
                bool.must(must -> must.matchAll(matchAll -> matchAll));
            } else {
                bool.should(should -> should.term(term -> term.field("name.keyword").value(value -> value.stringValue(q)).boost(10f)));
                bool.should(should -> should.match(match -> match.field("name").query(FieldValue.of(q)).operator(Operator.And)));
                bool.should(should -> should.term(term -> term.field("layoutCode").value(value -> value.stringValue(q))));
                bool.should(should -> should.term(term -> term.field("storeCode").value(value -> value.stringValue(q))));
                if (q.matches("\\d+")) {
                    try {
                        int productId = Integer.parseInt(q);
                        bool.should(should -> should.term(term -> term.field("id").value(FieldValue.of(productId))));
                    } catch (NumberFormatException ignored) {
                        // The remaining text fields still provide useful matches for very large numbers.
                    }
                }
                bool.minimumShouldMatch("1");
            }
            applyStoreFilter(bool, storeId, storeCode);
            applyRoutableFilter(bool, routable);
            applyAvailabilityFilter(bool, availability);
            return bool;
        }));
    }

    private Comparator<Product> productComparator(String sort) {
        if ("id".equals(sort)) {
            return Comparator.comparing(Product::getId, Comparator.nullsLast(Integer::compareTo));
        }
        Collator collator = Collator.getInstance(Locale.GERMAN);
        collator.setStrength(Collator.PRIMARY);
        collator.setDecomposition(Collator.CANONICAL_DECOMPOSITION);
        return (left, right) -> {
            String leftValue = "name".equals(sort) ? left.getName() : left.getLayoutCode();
            String rightValue = "name".equals(sort) ? right.getName() : right.getLayoutCode();
            if (leftValue == null || rightValue == null) {
                if (leftValue != rightValue) return leftValue == null ? 1 : -1;
            } else {
                int compared = compareGermanNatural(leftValue, rightValue, collator);
                if (compared != 0) return compared;
            }
            return Comparator.nullsLast(Integer::compareTo).compare(left.getId(), right.getId());
        };
    }

    private int compareGermanNatural(String left, String right, Collator collator) {
        int leftIndex = 0;
        int rightIndex = 0;
        while (leftIndex < left.length() && rightIndex < right.length()) {
            boolean leftDigit = isNumericDigit(left.charAt(leftIndex));
            boolean rightDigit = isNumericDigit(right.charAt(rightIndex));
            if (leftDigit && rightDigit) {
                int leftEnd = digitRunEnd(left, leftIndex);
                int rightEnd = digitRunEnd(right, rightIndex);
                int compared = compareDigitRuns(left, leftIndex, leftEnd, right, rightIndex, rightEnd);
                if (compared != 0) return compared;
                leftIndex = leftEnd;
                rightIndex = rightEnd;
                continue;
            }
            if (leftDigit != rightDigit) {
                return collator.compare(left.substring(leftIndex, leftIndex + 1), right.substring(rightIndex, rightIndex + 1));
            }
            int leftEnd = textRunEnd(left, leftIndex);
            int rightEnd = textRunEnd(right, rightIndex);
            int compared = collator.compare(left.substring(leftIndex, leftEnd), right.substring(rightIndex, rightEnd));
            if (compared != 0) return compared;
            leftIndex = leftEnd;
            rightIndex = rightEnd;
        }
        return Integer.compare(left.length() - leftIndex, right.length() - rightIndex);
    }

    private boolean isNumericDigit(char value) { return Character.digit(value, 10) >= 0; }
    private int compareDigitRuns(String left, int leftStart, int leftEnd, String right, int rightStart, int rightEnd) {
        while (leftStart < leftEnd - 1 && Character.digit(left.charAt(leftStart), 10) == 0) leftStart++;
        while (rightStart < rightEnd - 1 && Character.digit(right.charAt(rightStart), 10) == 0) rightStart++;
        int leftLength = leftEnd - leftStart;
        int rightLength = rightEnd - rightStart;
        if (leftLength != rightLength) return Integer.compare(leftLength, rightLength);
        for (int offset = 0; offset < leftLength; offset++) {
            int compared = Integer.compare(Character.digit(left.charAt(leftStart + offset), 10),
                    Character.digit(right.charAt(rightStart + offset), 10));
            if (compared != 0) return compared;
        }
        return 0;
    }
    private int digitRunEnd(String value, int start) {
        int end = start;
        while (end < value.length() && isNumericDigit(value.charAt(end))) end++;
        return end;
    }
    private int textRunEnd(String value, int start) {
        int end = start;
        while (end < value.length() && !isNumericDigit(value.charAt(end))) end++;
        return end;
    }

    private void applyAvailabilityFilter(BoolQuery.Builder bool, String availability) {
        if (availability == null) return;
        if (ProductAvailability.Status.AVAILABLE.name().equals(availability)) {
            bool.mustNot(mn -> mn.exists(e -> e.field(ProductAvailability.FIELD_AVAILABILITY)));
        } else {
            bool.filter(f -> f.term(t -> t.field(ProductAvailability.FIELD_AVAILABILITY).value(v -> v.stringValue(availability))));
        }
    }

    private void applyRoutableFilter(BoolQuery.Builder bool,
                                     Boolean routable) {
        if (routable == null) return;
        var validLayout = org.opensearch.client.opensearch._types.query_dsl.Query.of(query -> query.script(script -> script
                .script(inline -> inline.inline(value -> value.lang("painless").source(ROUTABLE_LAYOUT_SCRIPT)))));
        if (routable) bool.filter(validLayout);
        else bool.mustNot(validLayout);
    }

    public List<Product> findUpsellCandidates(Integer size, String storeId, String storeCode) throws IOException {
        return findUpsellCandidates(size, storeId, storeCode, List.of(), List.of());
    }

    /**
     * Upsell-Kandidaten eines Marktes, relevanzsortiert. Produkte, deren layoutCode zu einer Trigger-Kategorie passt
     * (`<kat>/...` oder genau `<kat>`), zaehlen mit Boost 3.0, Komplementaer-Kategorien mit 2.0. Der Basis-Treffer
     * `match_all` (0.1) laesst Produkte ohne Kategorie-Treffer weiter zu. Sortierung: _score absteigend, dann id aufsteigend.
     */
    public List<Product> findUpsellCandidates(Integer size, String storeId, String storeCode,
                                              Collection<String> triggerCategories,
                                              Collection<String> complementaryCategories) throws IOException {
        final Integer finalSize = (size == null) ? 50 : Math.min(Math.max(size, 1), 200);
        final String normalizedStoreId = normalizeStoreIdFilter(storeId);
        final String normalizedStoreCode = normalizeOptionalFilter(storeCode);

        SearchRequest searchRequest = upsellCandidateRequest(finalSize, triggerCategories, complementaryCategories,
                b -> applyStoreFilter(b, normalizedStoreId, normalizedStoreCode));

        return searchUpsellCandidates(searchRequest);
    }

    /** Upsell-Fallback: nur Produkte ohne Markt (Altbestand), niemals Produkte anderer Maerkte. */
    public List<Product> findUnscopedUpsellCandidates(Integer size) throws IOException {
        return findUnscopedUpsellCandidates(size, List.of(), List.of());
    }

    /** Wie {@link #findUpsellCandidates(Integer, String, String, Collection, Collection)}, aber nur Produkte ohne Markt. */
    public List<Product> findUnscopedUpsellCandidates(Integer size,
                                                      Collection<String> triggerCategories,
                                                      Collection<String> complementaryCategories) throws IOException {
        final Integer finalSize = (size == null) ? 50 : Math.min(Math.max(size, 1), 200);

        SearchRequest searchRequest = upsellCandidateRequest(finalSize, triggerCategories, complementaryCategories, b -> {
            b.mustNot(mn -> mn.exists(e -> e.field("storeCode")));
            b.mustNot(mn -> mn.exists(e -> e.field("storeId")));
        });

        return searchUpsellCandidates(searchRequest);
    }

    private SearchRequest upsellCandidateRequest(Integer size,
                                                 Collection<String> triggerCategories,
                                                 Collection<String> complementaryCategories,
                                                 Consumer<BoolQuery.Builder> scope) {
        List<String> triggers = normalizeCategories(triggerCategories);
        List<String> complements = normalizeCategories(complementaryCategories).stream()
                .filter(category -> !triggers.contains(category))
                .toList();

        return SearchRequest.of(s -> s
                .index(indexName)
                .query(q -> q.bool(b -> {
                    scope.accept(b);
                    b.mustNot(mn -> mn.term(t -> t.field(ProductAvailability.FIELD_AVAILABILITY)
                            .value(v -> v.stringValue(ProductAvailability.Status.UNAVAILABLE.name()))));
                    b.should(should -> should.matchAll(ma -> ma.boost(UPSELL_BASE_BOOST)));
                    triggers.forEach(category -> addCategoryShoulds(b, category, UPSELL_TRIGGER_BOOST));
                    complements.forEach(category -> addCategoryShoulds(b, category, UPSELL_COMPLEMENT_BOOST));
                    b.minimumShouldMatch("1");
                    return b;
                }))
                .sort(sort -> sort.score(score -> score.order(SortOrder.Desc)))
                .sort(sort -> sort.field(field -> field.field("id")
                        .order(SortOrder.Asc)
                        .unmappedType(FieldType.Integer)))
                .size(size)
        );
    }

    private void addCategoryShoulds(BoolQuery.Builder bool, String category, float boost) {
        // layoutCode ist ein keyword: "430/12/3/4" beginnt mit "430/", ein reiner Kategoriewert "430" steht allein.
        bool.should(should -> should.prefix(prefix -> prefix.field("layoutCode").value(category + "/").boost(boost)));
        bool.should(should -> should.term(term -> term.field("layoutCode").value(v -> v.stringValue(category)).boost(boost)));
    }

    private List<String> normalizeCategories(Collection<String> categories) {
        if (categories == null) {
            return List.of();
        }
        return categories.stream()
                .map(this::normalizeOptionalFilter)
                .filter(Objects::nonNull)
                .distinct()
                .toList();
    }

    private List<Product> searchUpsellCandidates(SearchRequest searchRequest) throws IOException {
        SearchResponse<Product> response = client.search(searchRequest, Product.class);

        return response.hits().hits().stream()
                .map(Hit::source)
                .filter(p -> p != null)
                .collect(Collectors.toList());
    }

    /**
     * Zaehlt Altdokumente ohne storeCode (Doc-ID `<productId>`). Solange welche existieren, sperrt
     * {@link LegacyDocumentGuard} store-scoped Admin-Schreibzugriffe, sonst entstehen Doppelte neben `<storeCode>:<id>`.
     * Gleiche Abfrage wie LEGACY_QUERY in scripts/ops/migrate_products_to_store.py.
     */
    public long countLegacyProducts() throws IOException {
        CountResponse response = client.count(c -> c
                .index(indexName)
                .query(q -> q.bool(b -> b.mustNot(mn -> mn.exists(e -> e.field("storeCode")))))
        );
        return response.count();
    }

    /**
     * Dokument-ID: `<storeCode>:<productId>` fuer Produkte mit Markt, sonst `<productId>` (Altbestand).
     * Gleiche Produkt-IDs in zwei Maerkten kollidieren dadurch nicht.
     */
    public static String documentId(Product product) {
        return documentId(product.getStoreCode(), product.getId());
    }

    public static String documentId(String storeCode, Integer id) {
        String code = storeCode == null ? "" : storeCode.trim();
        return code.isEmpty() ? String.valueOf(id) : code + ":" + id;
    }

    /**
     * Indexiert ein einzelnes Produkt. {@code refresh=wait_for}: Die Antwort kommt erst, wenn das Produkt suchbar ist,
     * damit die Admin-Liste direkt nach dem Speichern neu geladen werden kann und das Produkt enthaelt.
     */
    public String indexProduct(Product product) throws IOException {
        carryOverAvailability(List.of(product));
        IndexRequest<Product> request = IndexRequest.of(i -> i
                .index(indexName)
                .id(documentId(product))
                .document(product)
                .refresh(Refresh.WaitFor)
        );

        IndexResponse response = client.index(request);
        LOG.info("Indexed product: " + product.getName() + " with result: " + response.result());

        return response.result().toString();
    }

    /**
     * Loescht ein einzelnes Produkt eines Marktes (Dokument-ID `<storeCode>:<id>`). Wie {@link #indexProduct}
     * mit {@code refresh=wait_for}, damit das Produkt nach dem Loeschen sofort aus der Liste verschwindet.
     */
    public boolean deleteProduct(Integer id, String storeCode) throws IOException {
        DeleteRequest request = DeleteRequest.of(d -> d
                .index(indexName)
                .id(documentId(storeCode, id))
                .refresh(Refresh.WaitFor)
        );

        DeleteResponse response = client.delete(request);
        boolean deleted = response.result() == Result.Deleted;

        if (deleted) {
            LOG.info("Deleted product with id: " + id + " store: " + storeCode);
        } else {
            LOG.info("Product with id " + id + " was not deleted. Result: " + response.result());
        }

        return deleted;
    }

    /**
     * Loescht mehrere Produkte eines Marktes in einem Bulk-Request mit {@code refresh=wait_for}. Ein Ergebnis je ID in
     * Eingabereihenfolge; ein bereits fehlendes Produkt (404) gilt als erledigt, weil der gewuenschte Zustand gilt.
     */
    public List<CatalogBulkResult.Row> deleteProducts(String storeCode, List<Integer> ids) throws IOException {
        BulkRequest.Builder bulkBuilder = new BulkRequest.Builder().refresh(Refresh.WaitFor);
        for (Integer id : ids) {
            String docId = documentId(storeCode, id);
            bulkBuilder.operations(op -> op.delete(d -> d.index(indexName).id(docId)));
        }
        BulkResponse response = client.bulk(bulkBuilder.build());
        List<CatalogBulkResult.Row> rows = new ArrayList<>(ids.size());
        List<org.opensearch.client.opensearch.core.bulk.BulkResponseItem> items = response.items();
        for (int i = 0; i < ids.size(); i++) {
            org.opensearch.client.opensearch.core.bulk.BulkResponseItem item = i < items.size() ? items.get(i) : null;
            String id = String.valueOf(ids.get(i));
            if (item == null || !documentId(storeCode, ids.get(i)).equals(item.id())) {
                rows.add(new CatalogBulkResult.Row(i + 1, id, "unknown", "OpenSearch returned no matching row result."));
            } else if (item.status() == 404 || (item.error() == null && item.status() >= 200 && item.status() < 300)) {
                rows.add(new CatalogBulkResult.Row(i + 1, id, "saved", null));
            } else {
                rows.add(new CatalogBulkResult.Row(i + 1, id, "failed",
                        item.error() == null ? "OpenSearch status " + item.status() : item.error().reason()));
            }
        }
        return rows;
    }

    /**
     * Holt die Dokumente eines Marktes per Dokument-ID `<storeCode>:<id>` mit mget (echtzeitfaehig, kein Refresh noetig).
     * Fehlende Produkte fehlen in der Map.
     */
    public Map<Integer, Product> getStoreProductsByIds(String storeCode, Collection<Integer> ids) throws IOException {
        if (ids == null || ids.isEmpty()) {
            return Map.of();
        }
        List<Integer> distinct = ids.stream().filter(Objects::nonNull).distinct().toList();
        List<String> docIds = distinct.stream().map(id -> documentId(storeCode, id)).toList();
        MgetResponse<Product> response = client.mget(m -> m.index(indexName).ids(docIds), Product.class);
        Map<Integer, Product> found = new LinkedHashMap<>();
        for (int i = 0; i < response.docs().size() && i < distinct.size(); i++) {
            var item = response.docs().get(i);
            if (item.isFailure()) {
                throw new IOException("mget failed for " + docIds.get(i) + ": " + item.failure().error().reason());
            }
            var result = item.result();
            if (result.found() && result.source() != null) {
                found.put(distinct.get(i), result.source());
            }
        }
        return found;
    }

    /**
     * Indexiert mehrere Produkte in einem Bulk-Request
     */
    public CatalogBulkResult indexProducts(List<Product> products) throws IOException {
        carryOverAvailability(products);
        BulkRequest.Builder bulkBuilder = new BulkRequest.Builder().refresh(Refresh.WaitFor);
        List<String> productIds = new ArrayList<>(products.size());
        List<String> docIds = new ArrayList<>(products.size());

        for (Product product : products) {
            String docId = documentId(product);
            productIds.add(String.valueOf(product.getId()));
            docIds.add(docId);
            bulkBuilder.operations(op -> op
                    .index(idx -> idx
                            .index(indexName)
                            .id(docId)
                            .document(product)
                    )
            );
        }

        BulkResponse response = client.bulk(bulkBuilder.build());
        return CatalogBulkResult.fromResponse(productIds, docIds, response);
    }

    /**
     * Whole-document writes keep the stored availability (it is operational state, written only by
     * {@link #updateAvailability}). Sets the four stored values (or null) on every product that names a store and
     * ignores whatever the request carried. Products without storeCode (legacy documents) are skipped. One search per
     * store; a failing lookup fails the write, so nothing is ever written without the carry-over.
     */
    private void carryOverAvailability(List<Product> products) throws IOException {
        Map<String, List<Product>> byStore = new LinkedHashMap<>();
        for (Product product : products) {
            if (product == null || product.getId() == null) {
                continue;
            }
            String code = product.getStoreCode() == null ? "" : product.getStoreCode().trim();
            if (code.isEmpty()) {
                continue;
            }
            byStore.computeIfAbsent(code, k -> new ArrayList<>()).add(product);
        }
        for (Map.Entry<String, List<Product>> entry : byStore.entrySet()) {
            List<Product> group = entry.getValue();
            List<FieldValue> ids = group.stream().map(Product::getId).distinct().map(id -> FieldValue.of(id.intValue())).toList();
            SearchResponse<Product> response = client.search(SearchRequest.of(s -> s
                    .index(indexName)
                    .size(ids.size())
                    .source(src -> src.filter(f -> f.includes(List.of("id", ProductAvailability.FIELD_AVAILABILITY,
                            ProductAvailability.FIELD_REASON, ProductAvailability.FIELD_TARGET,
                            ProductAvailability.FIELD_UPDATED_AT))))
                    .query(q -> q.bool(b -> b
                            .filter(f -> f.term(t -> t.field("storeCode").value(FieldValue.of(entry.getKey()))))
                            .filter(f -> f.terms(t -> t.field("id").terms(v -> v.value(ids))))))), Product.class);
            Map<Integer, Product> stored = new LinkedHashMap<>();
            for (Hit<Product> hit : response.hits().hits()) {
                if (hit.source() != null && hit.source().getId() != null) {
                    stored.putIfAbsent(hit.source().getId(), hit.source());
                }
            }
            for (Product product : group) {
                Product current = stored.get(product.getId());
                product.setAvailability(current == null ? null : current.getAvailability());
                product.setAvailabilityReason(current == null ? null : current.getAvailabilityReason());
                product.setRelocatedLayoutCode(current == null ? null : current.getRelocatedLayoutCode());
                product.setAvailabilityUpdatedAt(current == null ? null : current.getAvailabilityUpdatedAt());
            }
        }
    }

    private static final String AVAILABILITY_UPDATE_SCRIPT =
            "for (e in params.set.entrySet()) { ctx._source[e.getKey()] = e.getValue(); } "
                    + "for (k in params.remove) { ctx._source.remove(k); }";

    /**
     * Partial update of the availability fields of existing products of one store: one bulk of scripted {@code update}
     * operations that set or remove only the four availability fields (name, price and shelf are never touched), {@code refresh=wait_for}. A
     * missing document yields a failed row. Result rows are numbered by position in {@code ids}.
     */
    public CatalogBulkResult updateAvailability(String storeCode, List<Integer> ids, List<Map<String, Object>> partialDocs)
            throws IOException {
        BulkRequest.Builder bulkBuilder = new BulkRequest.Builder().refresh(Refresh.WaitFor);
        List<String> productIds = new ArrayList<>(ids.size());
        List<String> docIds = new ArrayList<>(ids.size());
        for (int i = 0; i < ids.size(); i++) {
            String docId = documentId(storeCode, ids.get(i));
            // A script (not a partial doc) because JSON null values are dropped by the client serialiser: null = remove the field.
            Map<String, Object> set = new LinkedHashMap<>();
            List<String> remove = new ArrayList<>();
            partialDocs.get(i).forEach((field, value) -> {
                if (value == null) {
                    remove.add(field);
                } else {
                    set.put(field, value);
                }
            });
            Script script = Script.of(sc -> sc.inline(in -> in.lang("painless").source(AVAILABILITY_UPDATE_SCRIPT)
                    .params(Map.of("set", JsonData.of(set), "remove", JsonData.of(remove)))));
            productIds.add(String.valueOf(ids.get(i)));
            docIds.add(docId);
            bulkBuilder.operations(op -> op.update(u -> u.index(indexName).id(docId).script(script)));
        }
        BulkResponse response = client.bulk(bulkBuilder.build());
        return CatalogBulkResult.fromResponse(productIds, docIds, response);
    }

    /**
     * Public read of several products by product id inside one store scope (fail-closed like the other public
     * reads). Missing ids are absent; the order is by id ascending.
     */
    public List<Product> getProductsByIdsInStore(Collection<Integer> ids, String storeId, String storeCode) throws IOException {
        if (ids == null || ids.isEmpty()) {
            return List.of();
        }
        final String normalizedStoreId = normalizeStoreIdFilter(storeId);
        final String normalizedStoreCode = normalizeOptionalFilter(storeCode);
        List<FieldValue> values = ids.stream().filter(Objects::nonNull).distinct()
                .map(id -> FieldValue.of(id.intValue())).toList();
        if (values.isEmpty()) {
            return List.of();
        }
        SearchRequest request = SearchRequest.of(s -> s
                .index(indexName)
                .size(values.size())
                .query(q -> q.bool(b -> {
                    b.filter(f -> f.terms(t -> t.field("id").terms(v -> v.value(values))));
                    applyReadScope(b, normalizedStoreId, normalizedStoreCode);
                    return b;
                }))
                .sort(sort -> sort.field(field -> field.field("id").order(SortOrder.Asc)
                        .unmappedType(FieldType.Integer))));
        return client.search(request, Product.class).hits().hits().stream()
                .map(Hit::source).filter(Objects::nonNull).collect(Collectors.toList());
    }

    /** Fields added to an existing product index without a reindex; value = true for keyword, false for date. */
    private static final Map<String, Boolean> ADDITIVE_PRODUCT_FIELDS = new LinkedHashMap<>();
    static {
        ADDITIVE_PRODUCT_FIELDS.put(PRODUCT_KEY_FIELD, true);
        ADDITIVE_PRODUCT_FIELDS.put(ProductAvailability.FIELD_AVAILABILITY, true);
        ADDITIVE_PRODUCT_FIELDS.put(ProductAvailability.FIELD_REASON, true);
        ADDITIVE_PRODUCT_FIELDS.put(ProductAvailability.FIELD_TARGET, true);
        ADDITIVE_PRODUCT_FIELDS.put(ProductAvailability.FIELD_UPDATED_AT, false);
    }

    /**
     * Makes sure every product index behind {@code indexName} maps {@code productKey} and the four availability fields
     * (keyword, {@code availabilityUpdatedAt} date): adds missing fields with one additive {@code putMapping} (no
     * reindex), leaves correctly typed fields alone and throws an IOException naming the field when one exists with
     * another type (the caller then reports "not ready"; fix is a reindex).
     */
    public void ensureProductMappings() throws IOException {
        GetMappingResponse response;
        try {
            response = client.indices().getMapping(GetMappingRequest.of(g -> g.index(indexName)));
        } catch (org.opensearch.client.opensearch._types.OpenSearchException e) {
            if (e.status() == 404) {
                return; // no index yet: it is created from the current definition, which maps the fields
            }
            throw e;
        }
        Map<String, IndexMappingRecord> mappings = response == null ? null : response.result();
        if (mappings == null || mappings.isEmpty()) {
            return;
        }
        for (Map.Entry<String, IndexMappingRecord> entry : mappings.entrySet()) {
            var properties = entry.getValue().mappings() == null ? null : entry.getValue().mappings().properties();
            List<String> missing = new ArrayList<>();
            for (Map.Entry<String, Boolean> field : ADDITIVE_PRODUCT_FIELDS.entrySet()) {
                var existing = properties == null ? null : properties.get(field.getKey());
                if (existing == null) {
                    missing.add(field.getKey());
                } else if (field.getValue() ? !existing.isKeyword() : !existing.isDate()) {
                    throw new IOException("Field " + field.getKey() + " of index " + entry.getKey()
                            + " is not mapped as " + (field.getValue() ? "keyword" : "date") + " (" + existing._kind()
                            + "); reindex with the current index definition");
                }
            }
            if (!missing.isEmpty()) {
                String target = entry.getKey();
                client.indices().putMapping(PutMappingRequest.of(p -> {
                    p.index(target);
                    for (String field : missing) {
                        if (ADDITIVE_PRODUCT_FIELDS.get(field)) {
                            p.properties(field, prop -> prop.keyword(k -> k));
                        } else {
                            p.properties(field, prop -> prop.date(d -> d));
                        }
                    }
                    return p;
                }));
                LOG.info("Added mappings " + missing + " to index " + target);
            }
        }
    }

    /**
     * Erstellt den Index mit der Definition aus {@link ProductIndexDefinition} (deutsche Analyse, Synonyme, Mapping).
     */
    public void createIndex() throws IOException {
        if (client.indices().exists(ExistsRequest.of(e -> e.index(indexName))).value()) {
            throw new WebApplicationException("Produktindex existiert bereits.", Response.Status.CONFLICT);
        }
        client.indices().create(ProductIndexDefinition.createIndexRequest(indexName));
        forgetNameSubfieldSupport();
        LOG.info("Index " + indexName + " created successfully");
    }

    /**
     * Löscht den Index
     */
    public void deleteIndex() throws IOException {
        if (!client.indices().exists(ExistsRequest.of(e -> e.index(indexName))).value()) {
            throw new WebApplicationException("Produktindex existiert nicht.", Response.Status.NOT_FOUND);
        }
        client.indices().delete(d -> d.index(indexName));
        forgetNameSubfieldSupport();
        LOG.info("Index " + indexName + " deleted successfully");
    }

    /**
     * Kopiert alle Produkte aus dem Quellindex ({@code opensearch.index}, Index oder Alias) in den naechsten freien
     * Versionsindex {@code <prefix><N+1>} und vergleicht die Dokumentzahlen. Loescht nichts: Quelle, vorhandene
     * Versionen und Alias bleiben unveraendert. Bei Abweichung wird nur gemeldet (500), das Ziel bleibt liegen.
     */
    public ReindexResult reindexProducts() throws IOException {
        long sourceCount = countDocuments(indexName, "Quellindex " + indexName + " existiert nicht.");
        String target = nextVersionName(versionedIndices().keySet());
        if (client.indices().exists(ExistsRequest.of(e -> e.index(target))).value()) {
            throw new WebApplicationException("Zielindex " + target + " existiert bereits. Bitte erneut versuchen.",
                    Response.Status.CONFLICT);
        }
        try {
            client.indices().create(ProductIndexDefinition.createIndexRequest(target));
        } catch (OpenSearchException e) {
            if (e.error() != null && "resource_already_exists_exception".equals(e.error().type())) {
                throw new WebApplicationException("Zielindex " + target + " existiert bereits. Bitte erneut versuchen.",
                        Response.Status.CONFLICT);
            }
            throw e;
        }

        ReindexResponse reindex = client.reindex(ReindexRequest.of(r -> r
                .source(s -> s.index(indexName))
                .dest(d -> d.index(target))
                .waitForCompletion(true)
                .refresh(true)));
        long targetCount = countDocuments(target, "Zielindex " + target + " existiert nicht.");

        int failures = reindex.failures() == null ? 0 : reindex.failures().size();
        boolean timedOut = Boolean.TRUE.equals(reindex.timedOut());
        if (sourceCount != targetCount || failures > 0 || timedOut) {
            LOG.error("Reindex " + indexName + " -> " + target + " unvollstaendig: source=" + sourceCount
                    + " target=" + targetCount + " failures=" + failures + " timedOut=" + timedOut);
            throw new WebApplicationException(String.format(Locale.ROOT,
                    "Reindex unvollständig: Quelle %s hat %d Dokumente, Ziel %s hat %d (Fehler: %d%s). "
                            + "Das Ziel wurde nicht gelöscht, der Alias ist unverändert.",
                    indexName, sourceCount, target, targetCount, failures, timedOut ? ", Zeitüberschreitung" : ""),
                    Response.Status.INTERNAL_SERVER_ERROR);
        }
        LOG.info("Reindex " + indexName + " -> " + target + " ok: " + targetCount + " Dokumente");
        return new ReindexResult(indexName, target, sourceCount, targetCount, "OK");
    }

    /**
     * Schaltet den Alias {@code opensearch.alias} auf den Versionsindex {@code targetIndex} um. Alle Entfernungen
     * und das Hinzufuegen laufen in EINEM atomaren {@code _aliases}-Request. Loescht keinen Index.
     *
     * <p>Vorher werden die Dokumentzahlen von Ziel und Quelle ({@code opensearch.index}, der Index, den das Backend
     * heute liest) nach einem Refresh verglichen. Weichen sie ab, sind zwischen Reindex und Umschaltung Schreibvorgaenge
     * passiert, die im Ziel fehlen. Dann antwortet die Methode mit 409 und schaltet nicht um. Mit {@code force=true}
     * wird trotzdem umgeschaltet.
     */
    public ActivateResult activateIndex(String targetIndex, boolean force) throws IOException {
        if (targetIndex == null || !versionPattern().matcher(targetIndex).matches()) {
            throw new WebApplicationException("Ungültiger Indexname \"" + targetIndex + "\": erwartet "
                    + indexPrefix + "<Nummer>.", Response.Status.BAD_REQUEST);
        }
        Map<String, IndexState> versions = versionedIndices();
        if (!versions.containsKey(targetIndex)) {
            throw new WebApplicationException("Index " + targetIndex + " existiert nicht.", Response.Status.NOT_FOUND);
        }

        long targetCount = refreshAndCount(targetIndex, "Zielindex " + targetIndex + " existiert nicht.");
        long sourceCount = refreshAndCount(indexName, "Quellindex " + indexName + " existiert nicht.");
        if (sourceCount != targetCount) {
            String message = String.format(Locale.ROOT,
                    "Dokumentzahlen weichen ab: Quelle %s hat %d Dokumente, Ziel %s hat %d. "
                            + "writes happened between reindex and activate; re-run reindex "
                            + "(oder force=true, um trotzdem umzuschalten). Alias unverändert.",
                    indexName, sourceCount, targetIndex, targetCount);
            if (!force) {
                throw new WebApplicationException(message, Response.Status.CONFLICT);
            }
            LOG.warn("Alias-Umschaltung auf " + targetIndex + " mit force=true trotz Abweichung: " + message);
        }

        List<String> previous = versions.entrySet().stream()
                .filter(e -> e.getValue() != null && e.getValue().aliases() != null
                        && e.getValue().aliases().containsKey(aliasName))
                .map(Map.Entry::getKey)
                .sorted()
                .toList();

        List<Action> actions = new ArrayList<>();
        for (String old : previous) {
            actions.add(Action.of(a -> a.remove(r -> r.index(old).alias(aliasName))));
        }
        actions.add(Action.of(a -> a.add(add -> add.index(targetIndex).alias(aliasName).isWriteIndex(true))));
        client.indices().updateAliases(UpdateAliasesRequest.of(u -> u.actions(actions)));
        forgetNameSubfieldSupport();

        LOG.info("Alias " + aliasName + " umgeschaltet: " + previous + " -> " + targetIndex);
        return new ActivateResult(aliasName, targetIndex, previous);
    }

    /**
     * Liest den Zustand der Suchindizes (nur lesend): Versionsindizes mit Dokumentzahl, Alias-Ziel und Quellindex.
     * Eine Zahl, die nicht gezaehlt werden kann, bleibt null und wird nicht geschaetzt.
     */
    public IndexOverview describeIndices() throws IOException {
        Map<String, IndexState> versions = versionedIndices();
        List<IndexVersion> list = new ArrayList<>();
        List<String> active = new ArrayList<>();
        versions.entrySet().stream()
                .sorted(Comparator.comparingLong(e -> versionNumber(e.getKey())))
                .forEach(entry -> {
                    boolean carriesAlias = entry.getValue() != null && entry.getValue().aliases() != null
                            && entry.getValue().aliases().containsKey(aliasName);
                    if (carriesAlias) {
                        active.add(entry.getKey());
                    }
                    list.add(new IndexVersion(entry.getKey(), countOrNull(entry.getKey()), carriesAlias));
                });
        return new IndexOverview(aliasName, indexName, countOrNull(indexName), List.copyOf(active), List.copyOf(list));
    }

    private Long countOrNull(String index) {
        try {
            return client.count(CountRequest.of(c -> c.index(index))).count();
        } catch (IOException | RuntimeException e) {
            LOG.warn("Dokumentzahl von " + index + " nicht lesbar: " + e.getMessage());
            return null;
        }
    }

    private long versionNumber(String name) {
        try {
            return Long.parseLong(name.substring(indexPrefix.length()));
        } catch (NumberFormatException | IndexOutOfBoundsException e) {
            return Long.MAX_VALUE;
        }
    }

    /** Pattern fuer Versionsnamen {@code <prefix><Zahl>}, z. B. products_v12. */
    Pattern versionPattern() {
        return Pattern.compile(Pattern.quote(indexPrefix) + "\\d+");
    }

    /**
     * Prueft im Mapping des Suchindex ({@code opensearch.index}), ob {@code name} die Subfelder {@code prefix} und
     * {@code parts} hat. Das Ergebnis wird {@link #NAME_SUBFIELD_CACHE_NANOS} lang gecacht. Schlaegt die Abfrage fehl
     * oder liefert sie kein Mapping, wird ohne die beiden Subfeld-Klauseln gesucht und nichts gecacht.
     */
    boolean nameSubfieldsAvailable() {
        return nameSubfieldSupport().supported();
    }

    /** Wie {@link #nameSubfieldsAvailable()}, fuer das Subfeld {@code name.compound}. */
    boolean nameCompoundAvailable() {
        return nameSubfieldSupport().compound();
    }

    private NameSubfieldSupport nameSubfieldSupport() {
        NameSubfieldSupport cached = nameSubfieldSupport;
        if (cached != null && System.nanoTime() - cached.checkedAtNanos() < NAME_SUBFIELD_CACHE_NANOS) {
            return cached;
        }
        try {
            GetMappingResponse response = client.indices().getMapping(GetMappingRequest.of(g -> g.index(indexName)));
            Map<String, IndexMappingRecord> mappings = response == null ? null : response.result();
            if (mappings == null || mappings.isEmpty()) {
                LOG.warn("Mapping von " + indexName + " leer: Suche ohne name.prefix/name.parts/name.compound");
                return NO_SUBFIELDS;
            }
            boolean supported = mappings.values().stream().anyMatch(OpenSearchService::hasNameSubfields);
            boolean compound = mappings.values().stream().anyMatch(OpenSearchService::hasNameCompoundSubfield);
            NameSubfieldSupport result = new NameSubfieldSupport(supported, compound, System.nanoTime());
            nameSubfieldSupport = result;
            return result;
        } catch (IOException | RuntimeException e) {
            // Nicht gecacht: die naechste Suche versucht die Abfrage erneut.
            LOG.warn("Mapping von " + indexName + " nicht lesbar, Suche ohne name.prefix/name.parts/name.compound: " + e.getMessage());
            return NO_SUBFIELDS;
        }
    }

    private static final NameSubfieldSupport NO_SUBFIELDS = new NameSubfieldSupport(false, false, 0L);

    private static boolean hasNameCompoundSubfield(IndexMappingRecord record) {
        Map<String, Property> fields = nameFields(record);
        return fields != null && fields.containsKey(NAME_COMPOUND_SUBFIELD);
    }

    private static boolean hasNameSubfields(IndexMappingRecord record) {
        Map<String, Property> fields = nameFields(record);
        return fields != null && fields.containsKey(NAME_PREFIX_SUBFIELD) && fields.containsKey(NAME_PARTS_SUBFIELD);
    }

    private static Map<String, Property> nameFields(IndexMappingRecord record) {
        TypeMapping indexMapping = record == null ? null : record.mappings();
        Property name = indexMapping == null || indexMapping.properties() == null
                ? null : indexMapping.properties().get("name");
        if (name == null || !name.isText() || name.text().fields() == null) {
            return null;
        }
        return name.text().fields();
    }

    /** Verwirft das gecachte Mapping-Ergebnis, nach jeder Aenderung an Indizes oder Alias. */
    private void forgetNameSubfieldSupport() {
        nameSubfieldSupport = null;
    }

    /** Refresh, damit alle Schreibvorgaenge sichtbar sind, danach die Dokumentzahl. */
    private long refreshAndCount(String index, String notFoundMessage) throws IOException {
        try {
            client.indices().refresh(RefreshRequest.of(r -> r.index(index)));
        } catch (OpenSearchException e) {
            if (e.status() == 404) {
                throw new WebApplicationException(notFoundMessage, Response.Status.NOT_FOUND);
            }
            throw e;
        }
        return countDocuments(index, notFoundMessage);
    }

    /** Vorhandene Versionsindizes ({@code <prefix>*}, nur Namen im Versionsmuster) mit ihren Aliasen. */
    private Map<String, IndexState> versionedIndices() throws IOException {
        Map<String, IndexState> all;
        try {
            GetIndexResponse response = client.indices().get(GetIndexRequest.of(g -> g.index(indexPrefix + "*")));
            all = response.result();
        } catch (OpenSearchException e) {
            if (e.status() == 404) {
                return Map.of();
            }
            throw e;
        }
        Pattern pattern = versionPattern();
        Map<String, IndexState> versions = new LinkedHashMap<>();
        if (all != null) {
            all.forEach((name, state) -> {
                if (pattern.matcher(name).matches()) {
                    versions.put(name, state);
                }
            });
        }
        return versions;
    }

    /** Naechster Versionsname: höchste vorhandene Nummer + 1, ohne Treffer 1. */
    String nextVersionName(Collection<String> existing) {
        Pattern pattern = Pattern.compile(Pattern.quote(indexPrefix) + "(\\d+)");
        long max = 0;
        for (String name : existing) {
            Matcher m = pattern.matcher(name);
            if (m.matches()) {
                try {
                    max = Math.max(max, Long.parseLong(m.group(1)));
                } catch (NumberFormatException ignored) {
                    // Zu grosse Nummer: kein gueltiger Versionsname, zaehlt nicht.
                }
            }
        }
        return indexPrefix + (max + 1);
    }

    /** Dokumentzahl eines Index bzw. Alias; 404 wird mit der uebergebenen Meldung als 404 gemeldet. */
    private long countDocuments(String index, String notFoundMessage) throws IOException {
        try {
            return client.count(CountRequest.of(c -> c.index(index))).count();
        } catch (OpenSearchException e) {
            if (e.status() == 404) {
                throw new WebApplicationException(notFoundMessage, Response.Status.NOT_FOUND);
            }
            throw e;
        }
    }

    /**
     * Scope for public product reads, fail-closed: without any store only documents without storeCode (legacy
     * stock, see {@link #countLegacyProducts()}) match, never products of a store.
     */
    private void applyReadScope(BoolQuery.Builder bool, String storeId, String storeCode) {
        if (storeId == null && storeCode == null) {
            bool.mustNot(mn -> mn.exists(e -> e.field("storeCode")));
            return;
        }
        applyStoreFilter(bool, storeId, storeCode);
    }

    private void applyStoreFilter(BoolQuery.Builder bool, String storeId, String storeCode) {
        if (storeId != null) {
            bool.filter(filter -> filter.term(term -> term.field("storeId").value(v -> v.stringValue(storeId))));
        }
        if (storeCode != null) {
            bool.filter(filter -> filter.term(term -> term.field("storeCode").value(v -> v.stringValue(storeCode))));
        }
    }

    /**
     * Store ids are indexed as {@code UUID.toString()} (lower case). Clients may send upper case (Swift
     * {@code UUID.uuidString}); the term filter is case sensitive, so a valid id must be lower-cased here.
     */
    static String normalizeStoreIdFilter(String value) {
        if (value == null || value.isBlank()) {
            return null;
        }
        String trimmed = value.trim();
        try {
            return java.util.UUID.fromString(trimmed).toString();
        } catch (IllegalArgumentException notAUuid) {
            return trimmed;
        }
    }

    private String normalizeOptionalFilter(String value) {
        if (value == null || value.isBlank()) {
            return null;
        }
        return value.trim();
    }
}
