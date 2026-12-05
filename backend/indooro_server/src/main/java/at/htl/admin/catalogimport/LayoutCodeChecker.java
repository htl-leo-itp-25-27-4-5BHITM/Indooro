package at.htl.admin.catalogimport;

import at.htl.admin.readiness.ShelfMatching;
import com.fasterxml.jackson.databind.JsonNode;

import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

/**
 * Checks product layout codes against the shelves of one layout document. Shared by import sessions and the bulk
 * endpoint so both report the same reason codes and texts.
 *
 * <p>The layout carries no capacity for {@code fach} and {@code reihe}; they are checked by format and range only.
 */
public final class LayoutCodeChecker {

    public static final Pattern LAYOUT_CODE = Pattern.compile("^(\\d{1,4})/(\\d{1,3})/(\\d{1,2})/(\\d{1,2})$");
    public static final int MIN_POSITION = 1;
    public static final int MAX_POSITION = 99;

    /** A shelf of the layout as far as matching needs it. */
    public record Shelf(String category, Integer meter, String label) {
    }

    private final List<Shelf> shelves;

    public LayoutCodeChecker(List<Shelf> shelves) {
        this.shelves = List.copyOf(shelves);
    }

    /** Reads the shelves from a layout document ({@code elements[]} with category, optional meter and label). */
    public static LayoutCodeChecker fromLayout(JsonNode layout) {
        List<Shelf> found = new ArrayList<>();
        JsonNode elements = layout == null ? null : layout.get("elements");
        if (elements != null && elements.isArray()) {
            for (JsonNode element : elements) {
                String type = text(element, "type");
                String category = text(element, "category");
                if ("beacon".equals(type) || "entrance".equals(type) || ShelfMatching.categoryBase(category) == null) {
                    continue;
                }
                Integer meter = null;
                JsonNode meterNode = element.get("meter");
                if (meterNode != null && meterNode.isNumber() && meterNode.canConvertToInt()) {
                    meter = meterNode.intValue();
                }
                found.add(new Shelf(category, meter, text(element, "label")));
            }
        }
        return new LayoutCodeChecker(found);
    }

    public int shelfCount() {
        return shelves.size();
    }

    /** Format, range and shelf checks of a layout code; empty when the code is acceptable. */
    public Optional<Reason> checkLayoutCode(String layoutCode) {
        Matcher matcher = layoutCode == null ? null : LAYOUT_CODE.matcher(layoutCode);
        if (matcher == null || !matcher.matches()) {
            return Optional.of(new Reason(ReasonCode.LAYOUT_CODE_FORMAT,
                    "Layout-Code muss die Form kategorie/meter/fach/reihe haben, z. B. 520/2/3/1."));
        }
        int fach = Integer.parseInt(matcher.group(3));
        int reihe = Integer.parseInt(matcher.group(4));
        if (fach < MIN_POSITION || fach > MAX_POSITION) {
            return Optional.of(new Reason(ReasonCode.FACH_OUT_OF_RANGE, "Fach muss zwischen 1 und 99 liegen."));
        }
        if (reihe < MIN_POSITION || reihe > MAX_POSITION) {
            return Optional.of(new Reason(ReasonCode.REIHE_OUT_OF_RANGE, "Reihe muss zwischen 1 und 99 liegen."));
        }
        if (matchingShelves(layoutCode).isEmpty()) {
            return Optional.of(new Reason(ReasonCode.SHELF_NOT_FOUND, "Kein Regal " + matcher.group(1) + "/"
                    + matcher.group(2) + " (kategorie/meter) im aktiven Layout."));
        }
        return Optional.empty();
    }

    /** A given label must equal the label of a matching shelf (trimmed, case-insensitive). Blank labels are ignored. */
    public Optional<Reason> checkLabel(String layoutCode, String regalLabel) {
        if (regalLabel == null || regalLabel.isBlank()) {
            return Optional.empty();
        }
        List<Shelf> matching = matchingShelves(layoutCode);
        String wanted = regalLabel.trim();
        boolean ok = matching.stream().anyMatch(shelf -> shelf.label() != null && shelf.label().trim().equalsIgnoreCase(wanted));
        if (ok) {
            return Optional.empty();
        }
        String known = matching.stream().map(Shelf::label).filter(label -> label != null && !label.isBlank())
                .distinct().collect(Collectors.joining(", "));
        return Optional.of(new Reason(ReasonCode.SHELF_LABEL_MISMATCH, "Regal-Label \"" + wanted
                + "\" passt nicht zum Layout (Label im Layout: " + (known.isEmpty() ? "keines" : known) + ")."));
    }

    /** All checks of one row in the order of the spec: layout code first, then the label. */
    public Optional<Reason> check(String layoutCode, String regalLabel) {
        Optional<Reason> codeProblem = checkLayoutCode(layoutCode);
        return codeProblem.isPresent() ? codeProblem : checkLabel(layoutCode, regalLabel);
    }

    private List<Shelf> matchingShelves(String layoutCode) {
        return shelves.stream()
                .filter(shelf -> ShelfMatching.matches(shelf.category(), shelf.meter(), layoutCode))
                .toList();
    }

    private static String text(JsonNode node, String field) {
        JsonNode value = node == null ? null : node.get(field);
        return value == null || !value.isTextual() || value.asText().isBlank() ? null : value.asText().trim();
    }
}
