package at.htl.admin.catalogimport;

import jakarta.annotation.Priority;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.inject.Alternative;
import com.fasterxml.jackson.databind.JsonNode;

import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Replaces the database-backed {@link ActiveLayoutAdapter} in the default suite (no database). By default no store has
 * an active layout; tests register one with {@link #set} and must call {@link #clear} afterwards.
 */
@Alternative
@Priority(1)
@ApplicationScoped
public class TestActiveLayouts implements ActiveLayoutPort {

    private static final Map<UUID, ActiveLayout> LAYOUTS = new ConcurrentHashMap<>();

    public static void set(UUID storeId, JsonNode layout) {
        LAYOUTS.put(storeId, new ActiveLayout(UUID.randomUUID(), layout));
    }

    public static void clear() {
        LAYOUTS.clear();
    }

    @Override
    public Optional<ActiveLayout> find(UUID storeId) {
        return Optional.ofNullable(LAYOUTS.get(storeId));
    }
}
