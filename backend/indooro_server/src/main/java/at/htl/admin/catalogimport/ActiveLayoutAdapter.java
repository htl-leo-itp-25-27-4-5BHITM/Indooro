package at.htl.admin.catalogimport;

import at.htl.admin.repository.LayoutVersionRepository;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;

import java.util.Optional;
import java.util.UUID;

/** Reads the ACTIVE layout version directly; the default-layout fallback of LayoutService is deliberately not used. */
@ApplicationScoped
public class ActiveLayoutAdapter implements ActiveLayoutPort {

    @Inject
    LayoutVersionRepository repository;

    @Override
    public Optional<ActiveLayout> find(UUID storeId) {
        return repository.findActiveByStoreId(storeId).map(v -> new ActiveLayout(v.id, v.layoutJson));
    }
}
