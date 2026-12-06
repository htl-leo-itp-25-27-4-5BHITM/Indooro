package at.htl.admin.catalogimport;

import at.htl.model.Product;

import at.htl.service.ProductKeys;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.text.Normalizer;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * Pure diff of normalised rows against the store's current own products (design decisions 3 and 4 of
 * add-catalog-import-sessions). No I/O; the same input always yields the same plan.
 */
public final class CatalogImportPlanner {

    public static final int MAX_NAME_LENGTH = 180;
    public static final double MAX_PRICE = 1_000_000d;
    private static final Pattern DIGITS = Pattern.compile("\\d{1,10}");

    private CatalogImportPlanner() {
    }

    /** Resolved identity of a row before validation. */
    private record Identity(Integer id, boolean adopted, boolean ambiguous, boolean invalid, List<Integer> candidates,
                            Reason keyReason) {
        Identity(Integer id, boolean adopted, boolean ambiguous, boolean invalid) {
            this(id, adopted, ambiguous, invalid, List.of(), null);
        }

        Identity(Integer id, boolean adopted, boolean ambiguous, boolean invalid, List<Integer> candidates) {
            this(id, adopted, ambiguous, invalid, candidates, null);
        }
    }

    /** Normalised key of a row: canonical key, a refusal, or neither (row without key). */
    private record KeyState(String canonical, Reason refusal) {
        static final KeyState NONE = new KeyState(null, null);
    }

    public static ImportPlan plan(List<IncomingRow> rows, List<Product> existing, LayoutCodeChecker checker) {
        return plan(rows, existing, checker, Map.of(), null);
    }

    /**
     * @param preRejections reasons raised by the row source (key = index in {@code rows}); such a row is REJECTED
     *                      unless an identity problem of the row came first, and its id still counts as seen
     * @param missingScope  {@code "category/meter"} entries: only own products below one of them can be MISSING;
     *                      null = the whole store
     */
    public static ImportPlan plan(List<IncomingRow> rows, List<Product> existing, LayoutCodeChecker checker,
                                  Map<Integer, Reason> preRejections, Collection<String> missingScope) {
        Map<Integer, Product> byId = new HashMap<>();
        Map<String, List<Product>> byNameAndCode = new HashMap<>();
        for (Product product : existing) {
            byId.put(product.getId(), product);
            byNameAndCode.computeIfAbsent(identityKey(product.getName(), product.getLayoutCode()), key -> new ArrayList<>())
                    .add(product);
        }

        Map<String, List<Product>> byKey = new HashMap<>();
        Map<String, List<Product>> keylessByNameAndCode = new HashMap<>();
        for (Product product : existing) {
            if (product.getProductKey() != null && !product.getProductKey().isBlank()) {
                byKey.computeIfAbsent(product.getProductKey(), key -> new ArrayList<>()).add(product);
            } else {
                keylessByNameAndCode.computeIfAbsent(identityKey(product.getName(), product.getLayoutCode()), key -> new ArrayList<>())
                        .add(product);
            }
        }

        // 0. product key of every row (decision 5, step 1)
        List<KeyState> keys = new ArrayList<>(rows.size());
        Map<String, Integer> keyOccurrences = new HashMap<>();
        for (IncomingRow row : rows) {
            KeyState state = keyState(row);
            keys.add(state);
            if (state.canonical() != null) {
                keyOccurrences.merge(state.canonical(), 1, Integer::sum);
            }
        }

        // 1. identity of every row
        List<Identity> identities = new ArrayList<>(rows.size());
        Map<Integer, Integer> idOccurrences = new HashMap<>();
        for (int index = 0; index < rows.size(); index++) {
            IncomingRow row = rows.get(index);
            KeyState key = keys.get(index);
            Identity identity = key.canonical() != null
                    ? resolveKeyedIdentity(row, key.canonical(), byKey, byId, keylessByNameAndCode)
                    : resolveIdentity(row, byNameAndCode);
            if (key.refusal() != null) {
                identity = new Identity(identity.id(), identity.adopted(), identity.ambiguous(), identity.invalid(),
                        identity.candidates(), key.refusal());
            } else if (key.canonical() != null && keyOccurrences.get(key.canonical()) > 1) {
                identity = new Identity(identity.id(), identity.adopted(), identity.ambiguous(), identity.invalid(),
                        identity.candidates(), new Reason(ReasonCode.KEY_DUPLICATE_IN_FILE,
                        "Schlüssel \"" + key.canonical() + "\" kommt mehrfach in der Datei vor."));
            }
            identities.add(identity);
            if (identity.id() != null) {
                idOccurrences.merge(identity.id(), 1, Integer::sum);
            }
        }

        // 2. reasons per row: identity problems first, then field validation
        List<Reason> reasons = new ArrayList<>(rows.size());
        List<ProductData> payloads = new ArrayList<>(rows.size());
        for (int index = 0; index < rows.size(); index++) {
            IncomingRow row = rows.get(index);
            Identity identity = identities.get(index);
            Reason reason = identity.keyReason() != null ? identity.keyReason() : identityReason(row, identity, idOccurrences);
            if (reason == null) {
                reason = preRejections.get(index);
            }
            if (reason == null) {
                reason = validate(row, checker).orElse(null);
            }
            reasons.add(reason);
            payloads.add(normalize(row, identity.id(), keys.get(index).canonical()));
        }

        // 3. new ids for valid id-less rows, in row order
        long nextId = Math.max(maxId(existing), maxResolved(identities)) + 1L;
        List<Integer> productIds = new ArrayList<>(rows.size());
        for (int index = 0; index < rows.size(); index++) {
            Integer id = identities.get(index).id();
            if (id == null && reasons.get(index) == null) {
                if (nextId > Integer.MAX_VALUE) {
                    reasons.set(index, new Reason(ReasonCode.ID_INVALID, "Keine freie Artikelnummer mehr verfügbar."));
                } else {
                    id = (int) nextId++;
                }
            }
            productIds.add(id);
        }

        // 4. classification
        List<PlannedRow> planned = new ArrayList<>(rows.size() + 8);
        Set<Integer> seenIds = new HashSet<>();
        for (int index = 0; index < rows.size(); index++) {
            IncomingRow row = rows.get(index);
            Integer id = productIds.get(index);
            if (identities.get(index).id() != null) {
                seenIds.add(identities.get(index).id());
            }
            // an ambiguous row protects every candidate from MISSING: they occur in a (rejected) row
            seenIds.addAll(identities.get(index).candidates());
            Reason reason = reasons.get(index);
            ProductData payload = payloads.get(index);
            if (reason != null) {
                planned.add(new PlannedRow(index + 1, row.line(), id, ImportAction.REJECTED, reason, payload, null));
                continue;
            }
            Product current = byId.get(id);
            // an absent key in the file never clears a stored key
            String key = payload.productKey() != null ? payload.productKey() : current == null ? null : current.getProductKey();
            ProductData withId = new ProductData(id, payload.name(), payload.price(), payload.layoutCode(), key);
            if (current == null) {
                planned.add(new PlannedRow(index + 1, row.line(), id, ImportAction.NEW, null, withId, null));
            } else if (sameContent(current, withId)) {
                planned.add(new PlannedRow(index + 1, row.line(), id, ImportAction.UNCHANGED, null, withId, null));
            } else {
                planned.add(new PlannedRow(index + 1, row.line(), id, ImportAction.CHANGED, null, withId, current));
            }
        }

        // 5. MISSING: own products whose id occurs in no row, valid or rejected
        List<Product> missing = existing.stream()
                .filter(product -> !seenIds.contains(product.getId()))
                .filter(product -> inScope(product, missingScope))
                .sorted(Comparator.comparing(Product::getId))
                .toList();
        int rowNo = rows.size();
        for (Product product : missing) {
            ProductData data = new ProductData(product.getId(), product.getName(), product.getPrice(), product.getLayoutCode(),
                    product.getProductKey());
            planned.add(new PlannedRow(++rowNo, 0, product.getId(), ImportAction.MISSING, null, data, product));
        }
        return new ImportPlan(List.copyOf(planned), summarize(rows.size(), planned));
    }

    private static boolean inScope(Product product, Collection<String> missingScope) {
        if (missingScope == null) {
            return true;
        }
        String code = product.getLayoutCode() == null ? "" : product.getLayoutCode().trim();
        return missingScope.stream().anyMatch(scope -> code.startsWith(scope + "/"));
    }

    static ImportSummary summarize(int rowCount, List<PlannedRow> planned) {
        EnumMap<ImportAction, Integer> counts = new EnumMap<>(ImportAction.class);
        Map<String, Integer> reasons = new LinkedHashMap<>();
        int adopted = 0;
        int moved = 0;
        for (PlannedRow row : planned) {
            counts.merge(row.action(), 1, Integer::sum);
            if (row.action() == ImportAction.CHANGED && row.before() != null && row.payload() != null) {
                if (row.before().getProductKey() == null && row.payload().productKey() != null) {
                    adopted++;
                }
                if (!java.util.Objects.equals(trimmed(row.before().getLayoutCode()), row.payload().layoutCode())) {
                    moved++;
                }
            }
            if (row.reason() != null) {
                reasons.merge(row.reason().code().name(), 1, Integer::sum);
            }
        }
        return new ImportSummary(rowCount,
                counts.getOrDefault(ImportAction.NEW, 0),
                counts.getOrDefault(ImportAction.CHANGED, 0),
                counts.getOrDefault(ImportAction.UNCHANGED, 0),
                counts.getOrDefault(ImportAction.MISSING, 0),
                counts.getOrDefault(ImportAction.REJECTED, 0),
                Map.copyOf(new java.util.TreeMap<>(reasons)),
                ImportSummary.FACH_REIHE_FORMAT_ONLY, adopted, moved);
    }

    private static Identity resolveIdentity(IncomingRow row, Map<String, List<Product>> byNameAndCode) {
        String rawId = row.id() == null ? "" : row.id().trim();
        if (!rawId.isEmpty()) {
            Integer parsed = parseId(rawId);
            return parsed == null ? new Identity(null, false, false, true) : new Identity(parsed, false, false, false);
        }
        String name = normalizeText(row.name());
        String layoutCode = row.layoutCode() == null ? "" : row.layoutCode().trim();
        if (name.isEmpty() || layoutCode.isEmpty()) {
            return new Identity(null, false, false, false);
        }
        List<Product> matches = byNameAndCode.getOrDefault(identityKey(name, layoutCode), List.of());
        if (matches.size() == 1) {
            return new Identity(matches.get(0).getId(), true, false, false);
        }
        return new Identity(null, false, matches.size() > 1, false, matches.size() > 1 ? matches.stream().map(Product::getId).toList() : List.of());
    }

    private static KeyState keyState(IncomingRow row) {
        ProductKeys.Result result = ProductKeys.normalize(row.productKey());
        if (!result.ok()) {
            return new KeyState(null, new Reason(ReasonCode.valueOf(result.reasonCode().name()), result.germanText()));
        }
        return result.hasKey() ? new KeyState(result.canonical(), null) : KeyState.NONE;
    }

    /** Decision 5, steps 2 and 3: identity of a row that carries a valid canonical key. */
    private static Identity resolveKeyedIdentity(IncomingRow row, String key, Map<String, List<Product>> byKey,
                                                 Map<Integer, Product> byId, Map<String, List<Product>> keylessByNameAndCode) {
        String rawId = row.id() == null ? "" : row.id().trim();
        Integer parsed = null;
        if (!rawId.isEmpty()) {
            parsed = parseId(rawId);
            if (parsed == null) {
                return new Identity(null, false, false, true);
            }
        }
        List<Product> owners = byKey.getOrDefault(key, List.of());
        if (owners.size() > 1) {
            List<Integer> ids = owners.stream().map(Product::getId).sorted().toList();
            return new Identity(null, false, false, false, ids, new Reason(ReasonCode.KEY_CONFLICT,
                    "Schlüssel ist mehreren Produkten zugeordnet: " + joinIds(ids) + "."));
        }
        if (owners.size() == 1) {
            Product owner = owners.get(0);
            if (parsed == null || parsed.equals(owner.getId())) {
                return new Identity(owner.getId(), false, false, false);
            }
            // the product named by the row id occurs in the file too, so it must not be reported as missing
            return new Identity(null, false, false, false, List.of(owner.getId(), parsed), new Reason(ReasonCode.KEY_ID_MISMATCH,
                    "Schlüssel gehört zu Produkt " + owner.getId() + ", die Zeile nennt Artikelnummer " + parsed + "."));
        }
        if (parsed != null) {
            Product byGivenId = byId.get(parsed);
            if (byGivenId != null && byGivenId.getProductKey() != null && !byGivenId.getProductKey().isBlank()) {
                return new Identity(null, false, false, false, List.of(parsed), new Reason(ReasonCode.KEY_ID_MISMATCH,
                        "Produkt " + parsed + " hat bereits den Schlüssel " + byGivenId.getProductKey()
                                + ", die Zeile nennt \"" + key + "\"."));
            }
            return new Identity(parsed, false, false, false);
        }
        String name = normalizeText(row.name());
        String layoutCode = row.layoutCode() == null ? "" : row.layoutCode().trim();
        if (name.isEmpty() || layoutCode.isEmpty()) {
            return new Identity(null, false, false, false);
        }
        List<Product> matches = keylessByNameAndCode.getOrDefault(identityKey(name, layoutCode), List.of());
        if (matches.size() == 1) {
            return new Identity(matches.get(0).getId(), true, false, false);
        }
        return new Identity(null, false, matches.size() > 1, false,
                matches.size() > 1 ? matches.stream().map(Product::getId).toList() : List.of());
    }

    private static String joinIds(List<Integer> ids) {
        return ids.stream().map(String::valueOf).collect(java.util.stream.Collectors.joining(", "));
    }

    private static String trimmed(String value) {
        return value == null ? null : value.trim();
    }

    private static Reason identityReason(IncomingRow row, Identity identity, Map<Integer, Integer> occurrences) {
        if (identity.invalid()) {
            return new Reason(ReasonCode.ID_INVALID,
                    "Artikelnummer \"" + row.id().trim() + "\" ist keine ganze Zahl von 1 bis 2147483647.");
        }
        if (identity.ambiguous()) {
            return new Reason(ReasonCode.ID_AMBIGUOUS,
                    "Mehrere Produkte im Markt haben denselben Namen und Layout-Code; Artikelnummer angeben.");
        }
        if (identity.id() != null && occurrences.getOrDefault(identity.id(), 0) > 1) {
            return new Reason(ReasonCode.ID_DUPLICATE_IN_FILE,
                    "Artikelnummer " + identity.id() + " kommt mehrfach in der Datei vor.");
        }
        return null;
    }

    private static Optional<Reason> validate(IncomingRow row, LayoutCodeChecker checker) {
        String name = normalizeText(row.name());
        if (name.isEmpty()) {
            return Optional.of(new Reason(ReasonCode.NAME_EMPTY, "Produktname fehlt."));
        }
        if (name.length() > MAX_NAME_LENGTH) {
            return Optional.of(new Reason(ReasonCode.NAME_TOO_LONG,
                    "Produktname ist länger als " + MAX_NAME_LENGTH + " Zeichen."));
        }
        Double price = row.price();
        if (price == null) {
            return Optional.of(new Reason(ReasonCode.PRICE_MISSING, "Preis fehlt."));
        }
        if (!Double.isFinite(price) || price < 0 || price > MAX_PRICE) {
            return Optional.of(new Reason(ReasonCode.PRICE_INVALID, "Preis muss zwischen 0 und 1 000 000 liegen."));
        }
        String layoutCode = row.layoutCode() == null ? "" : row.layoutCode().trim();
        return checker.check(layoutCode, row.regalLabel());
    }

    private static ProductData normalize(IncomingRow row, Integer id, String key) {
        Double price = row.price() != null && Double.isFinite(row.price()) ? cents(row.price()).doubleValue() : null;
        return new ProductData(id, normalizeText(row.name()), price, row.layoutCode() == null ? null : row.layoutCode().trim(), key);
    }

    private static boolean sameContent(Product current, ProductData incoming) {
        return normalizeText(current.getName()).equals(incoming.name())
                && current.getPrice() != null && cents(current.getPrice()).compareTo(cents(incoming.price())) == 0
                && current.getLayoutCode() != null && current.getLayoutCode().trim().equals(incoming.layoutCode())
                && java.util.Objects.equals(blankToNull(current.getProductKey()), incoming.productKey());
    }

    private static String blankToNull(String value) {
        return value == null || value.isBlank() ? null : value;
    }

    /** Names of the fields in which a CHANGED row differs from the stored document (name, price, layoutCode, productKey). */
    public static List<String> changedFields(Product before, ProductData after) {
        List<String> fields = new ArrayList<>(4);
        if (before == null || after == null) {
            return fields;
        }
        if (!normalizeText(before.getName()).equals(after.name())) {
            fields.add("name");
        }
        if (before.getPrice() == null || after.price() == null || cents(before.getPrice()).compareTo(cents(after.price())) != 0) {
            fields.add("price");
        }
        if (!java.util.Objects.equals(trimmed(before.getLayoutCode()), after.layoutCode())) {
            fields.add("layoutCode");
        }
        if (!java.util.Objects.equals(blankToNull(before.getProductKey()), after.productKey())) {
            fields.add("productKey");
        }
        return fields;
    }

    static BigDecimal cents(double price) {
        return BigDecimal.valueOf(price).setScale(2, RoundingMode.HALF_UP);
    }

    /** Trimmed, NFC-normalised text; null becomes the empty string. */
    static String normalizeText(String value) {
        return value == null ? "" : Normalizer.normalize(value.trim(), Normalizer.Form.NFC);
    }

    private static String identityKey(String name, String layoutCode) {
        return normalizeText(name) + "\u0000" + (layoutCode == null ? "" : layoutCode.trim());
    }

    private static Integer parseId(String text) {
        if (!DIGITS.matcher(text).matches()) {
            return null;
        }
        long value = Long.parseLong(text);
        return value >= 1 && value <= Integer.MAX_VALUE ? (int) value : null;
    }

    private static long maxId(List<Product> existing) {
        return existing.stream().map(Product::getId).filter(java.util.Objects::nonNull).mapToLong(Integer::longValue).max().orElse(0L);
    }

    private static long maxResolved(List<Identity> identities) {
        return identities.stream().map(Identity::id).filter(java.util.Objects::nonNull).mapToLong(Integer::longValue).max().orElse(0L);
    }
}
