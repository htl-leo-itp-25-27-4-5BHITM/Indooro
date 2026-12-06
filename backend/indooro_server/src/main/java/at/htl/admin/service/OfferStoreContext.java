package at.htl.admin.service;

import com.fasterxml.jackson.databind.JsonNode;

import java.util.Optional;
import java.util.UUID;

/** Store facts the offer service needs; the database implementation is {@link PersistentOfferStoreContext}. */
public interface OfferStoreContext {

    record StoreInfo(UUID id, String storeCode, boolean active, boolean released) {
    }

    Optional<StoreInfo> store(UUID storeId);

    /** Layout JSON of the active layout version of the store, or null when there is none. */
    JsonNode activeLayout(UUID storeId);
}
