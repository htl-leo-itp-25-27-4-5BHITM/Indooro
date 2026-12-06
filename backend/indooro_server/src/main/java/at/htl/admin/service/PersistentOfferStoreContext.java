package at.htl.admin.service;

import at.htl.admin.entity.LayoutVersionEntity;
import at.htl.admin.entity.RecordStatus;
import at.htl.admin.repository.LayoutVersionRepository;
import at.htl.admin.repository.StoreRepository;
import com.fasterxml.jackson.databind.JsonNode;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;

import java.util.Optional;
import java.util.UUID;

@ApplicationScoped
public class PersistentOfferStoreContext implements OfferStoreContext {

    @Inject
    StoreRepository storeRepository;

    @Inject
    LayoutVersionRepository layoutVersionRepository;

    @Override
    public Optional<StoreInfo> store(UUID storeId) {
        return storeRepository.findByIdOptional(storeId)
                .map(store -> new StoreInfo(store.id, store.storeCode, store.status == RecordStatus.ACTIVE, store.released));
    }

    @Override
    public JsonNode activeLayout(UUID storeId) {
        return layoutVersionRepository.findActiveByStoreId(storeId)
                .map((LayoutVersionEntity version) -> version.layoutJson)
                .orElse(null);
    }
}
