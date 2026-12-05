package at.htl.admin.catalogimport;

import at.htl.model.Product;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/** Normalised incoming product of a row (trimmed NFC name, price rounded to cents, trimmed layout code). */
@JsonIgnoreProperties(ignoreUnknown = true)
public record ProductData(Integer id, String name, Double price, String layoutCode) {

    /** The document that apply writes for this row, stamped with the store. */
    public Product toProduct(String storeId, String storeCode) {
        return new Product(id, name, price, layoutCode, storeId, storeCode);
    }
}
