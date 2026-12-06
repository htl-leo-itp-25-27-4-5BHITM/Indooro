package at.htl.admin.catalogimport;

import at.htl.model.Product;

import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Collection;
import java.util.Comparator;
import java.util.HexFormat;
import java.util.List;

/** SHA-256 hashes over canonical product documents. Pure, no I/O. */
public final class CatalogHash {

    /** Hash value that stands for "no document" (confirmed delete, or a product that does not exist). */
    public static final String ABSENT = "absent";

    private CatalogHash() {
    }

    /** Canonical text of one stored document: every field of {@link Product}, price without trailing zeros. The product key is appended only when set, so hashes of keyless documents stay as before. */
    public static String canonical(Product product) {
        return nullToEmpty(product.getId()) + "|" + nullToEmpty(product.getName()) + "|" + price(product.getPrice())
                + "|" + nullToEmpty(product.getLayoutCode()) + "|" + nullToEmpty(product.getStoreId())
                + "|" + nullToEmpty(product.getStoreCode())
                + (product.getProductKey() == null ? "" : "|key=" + product.getProductKey());
    }

    /** Hash of one stored document, or {@link #ABSENT} for null. */
    public static String document(Product product) {
        return product == null ? ABSENT : sha256(canonical(product));
    }

    /** Hash of a catalogue: the canonical documents sorted by id. Equal catalogues hash equal, independent of order. */
    public static String catalog(Collection<Product> products) {
        List<Product> sorted = products.stream()
                .sorted(Comparator.comparing(Product::getId, Comparator.nullsFirst(Comparator.naturalOrder())))
                .toList();
        MessageDigest digest = digest();
        for (Product product : sorted) {
            digest.update((canonical(product) + "\n").getBytes(StandardCharsets.UTF_8));
        }
        return HexFormat.of().formatHex(digest.digest());
    }

    /** Hash of a normalised row list, in the order of the file. */
    public static String rows(List<IncomingRow> rows) {
        MessageDigest digest = digest();
        for (IncomingRow row : rows) {
            String line = row.line() + "|" + nullToEmpty(row.id()) + "|" + nullToEmpty(row.name()) + "|"
                    + nullToEmpty(row.price()) + "|" + nullToEmpty(row.layoutCode()) + "|" + nullToEmpty(row.regalLabel())
                    + (row.productKey() == null ? "" : "|key=" + row.productKey()) + "\n";
            digest.update(line.getBytes(StandardCharsets.UTF_8));
        }
        return HexFormat.of().formatHex(digest.digest());
    }

    public static String sha256(String text) {
        return HexFormat.of().formatHex(digest().digest(text.getBytes(StandardCharsets.UTF_8)));
    }

    private static String price(Double value) {
        if (value == null) {
            return "";
        }
        BigDecimal decimal = new BigDecimal(Double.toString(value)).stripTrailingZeros();
        return decimal.signum() == 0 ? "0" : decimal.toPlainString();
    }

    private static String nullToEmpty(Object value) {
        return value == null ? "" : value.toString();
    }

    private static MessageDigest digest() {
        try {
            return MessageDigest.getInstance("SHA-256");
        } catch (NoSuchAlgorithmException impossible) {
            throw new IllegalStateException(impossible);
        }
    }
}
