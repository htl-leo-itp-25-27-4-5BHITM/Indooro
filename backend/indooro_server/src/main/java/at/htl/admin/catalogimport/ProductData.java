package at.htl.admin.catalogimport;

import at.htl.model.Product;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/** Normalised incoming product of a row (trimmed NFC name, price rounded to cents, trimmed layout code). */
@JsonIgnoreProperties(ignoreUnknown = true)
public record ProductData(Integer id, String name, Double price, String layoutCode, String productKey) {

    public ProductData(Integer id, String name, Double price, String layoutCode) {
        this(id, name, price, layoutCode, null);
    }

    /** The document that apply writes for this row, stamped with the store. */
    public Product toProduct(String storeId, String storeCode) {
        Product product = new Product(id, name, price, layoutCode, storeId, storeCode);
        product.setProductKey(productKey);
        return product;
    }
}
