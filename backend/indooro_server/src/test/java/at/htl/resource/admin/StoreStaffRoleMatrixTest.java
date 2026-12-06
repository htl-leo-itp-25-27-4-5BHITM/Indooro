package at.htl.resource.admin;

import io.quarkus.security.Authenticated;
import jakarta.annotation.security.RolesAllowed;
import jakarta.ws.rs.DELETE;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.PATCH;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.PUT;
import jakarta.ws.rs.Path;
import org.junit.jupiter.api.Test;

import java.io.File;
import java.lang.reflect.Method;
import java.lang.reflect.Modifier;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Reflection guard (no Quarkus): every JAX-RS method of the admin resource package that a store manager may call is
 * classified for the two store staff roles. A new mutating endpoint inherits the class-level role list; this test
 * fails until the author narrows it, so a new write endpoint is never open to the read-only role by accident.
 */
class StoreStaffRoleMatrixTest {

    private static final String PACKAGE = "at.htl.resource.admin";
    private static final Set<String> EDITOR_DENIED = Set.of("updateStore", "archiveStore", "archiveBeacon");
    private static final Set<String> STORE_ROLES_DENIED = Set.of("createStore", "releaseStore", "withdrawStore", "createBeacon", "bulkCreate");
    private static final Set<String> READ_CLASSES = Set.of("StoreAdminResource", "StoreLayoutAdminResource",
            "StoreLayoutUnderlayResource", "BeaconAdminResource", "AdminProductResource", "StoreReadinessResource",
            "RegionAdminResource", "AdminCurrentUserResource");

    private record Endpoint(Class<?> type, Method method, List<String> roles, boolean mutating, boolean read) {
        String label() {
            return type.getSimpleName() + "#" + method.getName();
        }
    }

    private static List<Class<?>> resourceClasses() throws Exception {
        List<Class<?>> classes = new ArrayList<>();
        var urls = StoreStaffRoleMatrixTest.class.getClassLoader().getResources(PACKAGE.replace('.', '/'));
        while (urls.hasMoreElements()) {
            File dir = new File(urls.nextElement().toURI());
            File[] files = dir.listFiles();
            if (files == null) {
                continue;
            }
            for (File file : files) {
                String name = file.getName();
                if (!name.endsWith(".class") || name.contains("$")) {
                    continue;
                }
                Class<?> type = Class.forName(PACKAGE + "." + name.substring(0, name.length() - 6));
                if (type.isAnnotationPresent(Path.class) && !classes.contains(type)) {
                    classes.add(type);
                }
            }
        }
        return classes;
    }

    private static List<Endpoint> endpoints() throws Exception {
        List<Endpoint> endpoints = new ArrayList<>();
        for (Class<?> type : resourceClasses()) {
            RolesAllowed classRoles = type.getAnnotation(RolesAllowed.class);
            for (Method method : type.getDeclaredMethods()) {
                boolean read = method.isAnnotationPresent(GET.class);
                boolean mutating = method.isAnnotationPresent(POST.class) || method.isAnnotationPresent(PUT.class)
                        || method.isAnnotationPresent(PATCH.class) || method.isAnnotationPresent(DELETE.class);
                if (!read && !mutating || !Modifier.isPublic(method.getModifiers())) {
                    continue;
                }
                RolesAllowed methodRoles = method.getAnnotation(RolesAllowed.class);
                List<String> roles;
                if (methodRoles != null) {
                    roles = List.of(methodRoles.value());
                } else if (method.isAnnotationPresent(Authenticated.class)) {
                    roles = List.of("*");
                } else if (classRoles != null) {
                    roles = List.of(classRoles.value());
                } else {
                    continue;
                }
                endpoints.add(new Endpoint(type, method, roles, mutating, read));
            }
        }
        return endpoints;
    }

    @Test
    void scanFindsTheStoreResources() throws Exception {
        Set<String> names = new TreeSet<>();
        for (Endpoint endpoint : endpoints()) {
            if (endpoint.roles().contains("store-manager")) {
                names.add(endpoint.type().getSimpleName());
            }
        }
        assertTrue(names.containsAll(READ_CLASSES), "found " + names);
    }

    @Test
    void viewerIsNeverListedOnAMutatingMethod() throws Exception {
        for (Endpoint endpoint : endpoints()) {
            if (endpoint.mutating()) {
                assertFalse(endpoint.roles().contains("store-viewer"), endpoint.label() + " lists store-viewer");
            }
        }
    }

    @Test
    void storeManagementIsClosedToTheEditor() throws Exception {
        int seen = 0;
        for (Endpoint endpoint : endpoints()) {
            if (EDITOR_DENIED.contains(endpoint.method().getName())) {
                seen++;
                assertFalse(endpoint.roles().contains("store-editor"), endpoint.label() + " lists store-editor");
                assertTrue(endpoint.roles().contains("store-manager"), endpoint.label() + " must stay open to store-manager");
            }
        }
        assertEquals(3, seen);
    }

    @Test
    void adminOnlyStoreActionsExcludeEveryStoreRole() throws Exception {
        int seen = 0;
        for (Endpoint endpoint : endpoints()) {
            if (STORE_ROLES_DENIED.contains(endpoint.method().getName()) && endpoint.type().getSimpleName().matches("Store.*|Beacon.*")) {
                seen++;
                for (String role : List.of("store-manager", "store-editor", "store-viewer")) {
                    assertFalse(endpoint.roles().contains(role), endpoint.label() + " lists " + role);
                }
                assertTrue(endpoint.roles().contains("admin"), endpoint.label());
            }
        }
        assertEquals(5, seen);
    }

    @Test
    void everyReadOfTheStoreResourcesIncludesBothStaffRoles() throws Exception {
        int seen = 0;
        for (Endpoint endpoint : endpoints()) {
            if (!READ_CLASSES.contains(endpoint.type().getSimpleName()) || !endpoint.read() || endpoint.mutating()) {
                continue;
            }
            if (endpoint.method().getName().equals("identity")) {
                assertEquals(List.of("*"), endpoint.roles());
                continue;
            }
            seen++;
            assertTrue(endpoint.roles().contains("store-editor"), endpoint.label() + " misses store-editor");
            assertTrue(endpoint.roles().contains("store-viewer"), endpoint.label() + " misses store-viewer");
        }
        assertTrue(seen >= 15, "only " + seen + " reads found");
    }

    @Test
    void editorMayMaintainContent() throws Exception {
        Set<String> contentWrites = Set.of("saveLayoutVersion", "activateLayoutVersion", "restoreLayoutVersion", "put",
                "delete", "updateBeacon", "assignBeacon", "releaseBeacon", "upsertProduct", "deleteProduct", "bulkImport");
        Set<String> found = new TreeSet<>();
        for (Endpoint endpoint : endpoints()) {
            if (contentWrites.contains(endpoint.method().getName()) && READ_CLASSES.contains(endpoint.type().getSimpleName())) {
                found.add(endpoint.method().getName());
                assertTrue(endpoint.roles().contains("store-editor"), endpoint.label() + " misses store-editor");
            }
        }
        assertEquals(new TreeSet<>(contentWrites), found);
    }

    /**
     * Import, availability and offer resources are not part of the staff role scope: every endpoint stays closed to both
     * new roles. A later change that opens one has to update this test and the spec on purpose.
     */
    @Test
    void importAndAvailabilityResourcesStayClosedToTheStaffRoles() throws Exception {
        Set<String> closed = Set.of("AdminProductAvailabilityResource", "BelegplanImportResource", "CatalogImportSessionResource", "StoreOfferAdminResource");
        Set<String> found = new TreeSet<>();
        for (Endpoint endpoint : endpoints()) {
            if (closed.contains(endpoint.type().getSimpleName())) {
                found.add(endpoint.type().getSimpleName());
                assertFalse(endpoint.roles().contains("store-viewer"), endpoint.label() + " lists store-viewer");
                assertFalse(endpoint.roles().contains("store-editor"), endpoint.label() + " lists store-editor");
            }
        }
        assertEquals(new TreeSet<>(closed), found);
    }
}
