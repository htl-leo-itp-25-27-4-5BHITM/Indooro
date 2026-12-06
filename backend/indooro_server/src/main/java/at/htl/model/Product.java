package at.htl.model;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;

public class Product {

    @JsonProperty("id")
    private Integer id;

    @JsonProperty("name")
    private String name;

    @JsonProperty("price")
    private Double price;

    @JsonProperty("layoutCode")
    private String layoutCode;

    @JsonProperty("storeId")
    private String storeId;

    @JsonProperty("storeCode")
    private String storeCode;

    /** Stable external key (canonical form of {@code at.htl.service.ProductKeys}); null when the product has none. */
    @JsonProperty("productKey")
    @JsonInclude(JsonInclude.Include.NON_NULL)
    private String productKey;

    /** Availability state ({@code UNAVAILABLE} or {@code RELOCATED}); absent = available. Written only by the availability endpoint. */
    @JsonProperty("availability")
    @JsonInclude(JsonInclude.Include.NON_NULL)
    private String availability;

    /** {@code OUT_OF_STOCK} or {@code DISCONTINUED}, only with {@code UNAVAILABLE}. */
    @JsonProperty("availabilityReason")
    @JsonInclude(JsonInclude.Include.NON_NULL)
    private String availabilityReason;

    /** Temporary shelf, only with {@code RELOCATED}; the home shelf stays in {@code layoutCode}. */
    @JsonProperty("relocatedLayoutCode")
    @JsonInclude(JsonInclude.Include.NON_NULL)
    private String relocatedLayoutCode;

    /** ISO-8601 UTC time of the last availability change, set by the server. */
    @JsonProperty("availabilityUpdatedAt")
    @JsonInclude(JsonInclude.Include.NON_NULL)
    private String availabilityUpdatedAt;

    public Product() {
    }

    public Product(Integer id, String name, Double price, String layoutCode) {
        this.id = id;
        this.name = name;
        this.price = price;
        this.layoutCode = layoutCode;
    }

    public Product(Integer id, String name, Double price, String layoutCode, String storeId, String storeCode) {
        this.id = id;
        this.name = name;
        this.price = price;
        this.layoutCode = layoutCode;
        this.storeId = storeId;
        this.storeCode = storeCode;
    }

    // Getters and Setters
    public Integer getId() {
        return id;
    }

    public void setId(Integer id) {
        this.id = id;
    }

    public String getName() {
        return name;
    }

    public void setName(String name) {
        this.name = name;
    }

    public Double getPrice() {
        return price;
    }

    public void setPrice(Double price) {
        this.price = price;
    }

    public String getLayoutCode() {
        return layoutCode;
    }

    public void setLayoutCode(String layoutCode) {
        this.layoutCode = layoutCode;
    }

    public String getStoreId() {
        return storeId;
    }

    public void setStoreId(String storeId) {
        this.storeId = storeId;
    }

    public String getStoreCode() {
        return storeCode;
    }

    public void setStoreCode(String storeCode) {
        this.storeCode = storeCode;
    }

    public String getProductKey() {
        return productKey;
    }

    public void setProductKey(String productKey) {
        this.productKey = productKey;
    }

    public String getAvailability() {
        return availability;
    }

    public void setAvailability(String availability) {
        this.availability = availability;
    }

    public String getAvailabilityReason() {
        return availabilityReason;
    }

    public void setAvailabilityReason(String availabilityReason) {
        this.availabilityReason = availabilityReason;
    }

    public String getRelocatedLayoutCode() {
        return relocatedLayoutCode;
    }

    public void setRelocatedLayoutCode(String relocatedLayoutCode) {
        this.relocatedLayoutCode = relocatedLayoutCode;
    }

    public String getAvailabilityUpdatedAt() {
        return availabilityUpdatedAt;
    }

    public void setAvailabilityUpdatedAt(String availabilityUpdatedAt) {
        this.availabilityUpdatedAt = availabilityUpdatedAt;
    }
}
