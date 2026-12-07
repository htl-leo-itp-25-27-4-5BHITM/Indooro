package at.htl.admin.repository;

import at.htl.admin.entity.LayoutPublicationEntity;
import io.quarkus.hibernate.orm.panache.PanacheRepositoryBase;
import io.quarkus.panache.common.Page;
import jakarta.enterprise.context.ApplicationScoped;

import java.util.List;
import java.util.UUID;

@ApplicationScoped
public class LayoutPublicationRepository implements PanacheRepositoryBase<LayoutPublicationEntity, UUID> {

    /** Newest first. */
    public List<LayoutPublicationEntity> listByStore(UUID storeId, int limit) {
        return find("store.id = ?1 order by publishedAt desc, id desc", storeId).page(Page.ofSize(limit)).list();
    }

    /** Latest record of the store, used to name who published the version that is live now. */
    public LayoutPublicationEntity latestByStore(UUID storeId) {
        return find("store.id = ?1 order by publishedAt desc, id desc", storeId).firstResult();
    }
}
