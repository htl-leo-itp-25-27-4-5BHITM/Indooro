package at.htl.admin.catalogimport.belegplan;

import at.htl.admin.catalogimport.IncomingRow;
import at.htl.admin.catalogimport.Reason;
import at.htl.admin.catalogimport.ReasonCode;
import at.htl.model.Product;
import at.htl.service.PdfImportService.BelegplanItem;

import java.text.Normalizer;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeSet;

/** Turns parsed Belegplan items into catalogue import rows (design decisions 3 to 5). No prices are invented. */
public final class BelegplanRowMapper {

    /** Rows, pre-rejections (key = row index) and the options of the session. */
    public record Mapped(List<IncomingRow> rows, Map<Integer, Reason> preRejections, List<String> missingScope) {
    }

    private BelegplanRowMapper() {
    }

    /**
     * @param prices   price list by id (may be empty)
     * @param existing the store's own products by id (may be empty)
     * @param headers  "category/meter" of every header found, used as the removal scope
     */
    public static Mapped map(List<BelegplanItem> items, Map<Integer, Double> prices, Map<Integer, Product> existing,
                             List<String> headers) {
        List<IncomingRow> rows = new ArrayList<>(items.size());
        Map<Integer, Reason> pre = new LinkedHashMap<>();
        int index = 0;
        for (BelegplanItem item : items) {
            Double price = item.id() == null ? null : prices.get(item.id());
            if (price == null && item.id() != null) {
                Product own = existing.get(item.id());
                price = own == null ? null : own.getPrice();
            }
            String name = Normalizer.normalize(item.name() == null ? "" : item.name().trim(), Normalizer.Form.NFC);
            rows.add(new IncomingRow(index + 1, item.id() == null ? null : String.valueOf(item.id()), name, price,
                    item.layoutCode(), null));
            if (item.issueCode() != null) {
                pre.put(index, new Reason(ReasonCode.valueOf(item.issueCode()), item.issueText()));
            }
            index++;
        }
        return new Mapped(List.copyOf(rows), pre, List.copyOf(new TreeSet<>(headers)));
    }
}
