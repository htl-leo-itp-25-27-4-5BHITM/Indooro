package at.htl.admin.service;

import jakarta.ws.rs.ForbiddenException;

public enum AdminRole {
    ADMIN("admin"),
    REGION_MANAGER("region-manager"),
    STORE_MANAGER("store-manager"),
    STORE_EDITOR("store-editor"),
    STORE_VIEWER("store-viewer");

    private final String value;

    AdminRole(String value) {
        this.value = value;
    }

    public String value() {
        return value;
    }

    /** Bound to exactly one store: store manager, editor and viewer. */
    public boolean isStoreScoped() {
        return this == STORE_MANAGER || this == STORE_EDITOR || this == STORE_VIEWER;
    }

    /** May change data inside its scope: every role except the read-only viewer. */
    public boolean canWrite() {
        return this != STORE_VIEWER;
    }

    /** May update and archive the store itself: not the editor and not the viewer. */
    public boolean canManageStore() {
        return this != STORE_EDITOR && this != STORE_VIEWER;
    }

    public static AdminRole fromValue(String value) {
        for (AdminRole role : values()) {
            if (role.value.equals(value)) {
                return role;
            }
        }
        throw new ForbiddenException("Unbekannte Indooro Admin-Rolle.");
    }
}
