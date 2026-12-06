package at.htl.admin.service;

import at.htl.model.Product;

import java.io.IOException;
import java.util.Collection;
import java.util.Map;

/** Product lookup of the offer service; the OpenSearch implementation is {@link OpenSearchOfferCatalog}. */
public interface OfferCatalog {

    /** Products of one store by id; missing ids are absent from the map. Throws when the catalogue is unreachable. */
    Map<Integer, Product> products(String storeCode, Collection<Integer> ids) throws IOException;
}
