package at.htl.admin.service;

import jakarta.ws.rs.ForbiddenException;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class AdminRoleTest {

    @Test
    void fromValueKnowsAllFiveRoles() {
        assertEquals(AdminRole.ADMIN, AdminRole.fromValue("admin"));
        assertEquals(AdminRole.REGION_MANAGER, AdminRole.fromValue("region-manager"));
        assertEquals(AdminRole.STORE_MANAGER, AdminRole.fromValue("store-manager"));
        assertEquals(AdminRole.STORE_EDITOR, AdminRole.fromValue("store-editor"));
        assertEquals(AdminRole.STORE_VIEWER, AdminRole.fromValue("store-viewer"));
        assertEquals(5, AdminRole.values().length);
    }

    @Test
    void unknownValueIsForbidden() {
        assertThrows(ForbiddenException.class, () -> AdminRole.fromValue("store-owner"));
        assertThrows(ForbiddenException.class, () -> AdminRole.fromValue(null));
    }

    @Test
    void capabilityTruthTable() {
        assertCapabilities(AdminRole.ADMIN, false, true, true);
        assertCapabilities(AdminRole.REGION_MANAGER, false, true, true);
        assertCapabilities(AdminRole.STORE_MANAGER, true, true, true);
        assertCapabilities(AdminRole.STORE_EDITOR, true, true, false);
        assertCapabilities(AdminRole.STORE_VIEWER, true, false, false);
    }

    private static void assertCapabilities(AdminRole role, boolean storeScoped, boolean canWrite, boolean canManageStore) {
        assertEquals(storeScoped, role.isStoreScoped(), role + " isStoreScoped");
        assertEquals(canWrite, role.canWrite(), role + " canWrite");
        assertEquals(canManageStore, role.canManageStore(), role + " canManageStore");
        assertTrue(role.value().equals(role.value().toLowerCase()));
        assertFalse(role.value().isBlank());
    }
}
