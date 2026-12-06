package at.htl.admin.service;

import at.htl.admin.entity.StoreEntity;

import java.util.UUID;

/**
 * Store and region an audit entry belongs to. {@link #NONE} marks a global entry. The region is the one the store
 * belongs to when the entry is written; it is not updated when the store moves later.
 */
public record AuditScope(UUID storeId, UUID regionId) {

    public static final AuditScope NONE = new AuditScope(null, null);

    public static AuditScope of(StoreEntity store) {
        if (store == null) {
            return NONE;
        }
        return new AuditScope(store.id, store.region == null ? null : store.region.id);
    }

    public static AuditScope ofRegion(UUID regionId) {
        return new AuditScope(null, regionId);
    }
}
