package at.htl.service.offline;

import at.htl.service.offline.OfflinePackageBuilder.BuiltPart;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.eclipse.microprofile.config.inject.ConfigProperty;

import java.util.HashMap;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;
import java.util.function.LongSupplier;
import java.util.function.Supplier;

/**
 * Short-lived cache of the built catalogue part per store: time to live, bounded number of stores (oldest
 * evicted), one build at a time per store (concurrent callers wait for the same result). Failed builds are
 * not cached.
 */
@ApplicationScoped
public class CatalogueExcerptCache {

    private record Entry(long builtAtMillis, BuiltPart part) {
    }

    private final long ttlMillis;
    private final int maxStores;
    private final LongSupplier clockMillis;
    private final LinkedHashMap<UUID, Entry> entries = new LinkedHashMap<>();
    private final Map<UUID, CompletableFuture<BuiltPart>> inFlight = new HashMap<>();

    @Inject
    public CatalogueExcerptCache(
            @ConfigProperty(name = "indooro.offline-package.catalogue-cache-seconds", defaultValue = "30") long ttlSeconds,
            @ConfigProperty(name = "indooro.offline-package.cache-max-stores", defaultValue = "20") int maxStores) {
        this(ttlSeconds * 1000L, maxStores, System::currentTimeMillis);
    }

    CatalogueExcerptCache(long ttlMillis, int maxStores, LongSupplier clockMillis) {
        this.ttlMillis = Math.max(0, ttlMillis);
        this.maxStores = Math.max(1, maxStores);
        this.clockMillis = clockMillis;
    }

    public BuiltPart get(UUID storeId, Supplier<BuiltPart> loader) {
        CompletableFuture<BuiltPart> mine;
        CompletableFuture<BuiltPart> existing;
        synchronized (this) {
            Entry entry = entries.get(storeId);
            if (entry != null && clockMillis.getAsLong() - entry.builtAtMillis() < ttlMillis) {
                return entry.part();
            }
            existing = inFlight.get(storeId);
            if (existing == null) {
                mine = new CompletableFuture<>();
                inFlight.put(storeId, mine);
            } else {
                mine = null;
            }
        }
        if (mine == null) {
            try {
                return existing.join();
            } catch (CompletionException e) {
                if (e.getCause() instanceof RuntimeException runtime) {
                    throw runtime;
                }
                throw e;
            }
        }
        try {
            BuiltPart built = loader.get();
            synchronized (this) {
                entries.remove(storeId);
                entries.put(storeId, new Entry(clockMillis.getAsLong(), built));
                Iterator<UUID> oldest = entries.keySet().iterator();
                while (entries.size() > maxStores && oldest.hasNext()) {
                    oldest.next();
                    oldest.remove();
                }
                inFlight.remove(storeId);
            }
            mine.complete(built);
            return built;
        } catch (RuntimeException | Error e) {
            synchronized (this) {
                inFlight.remove(storeId);
            }
            mine.completeExceptionally(e);
            throw e;
        }
    }

    synchronized int size() {
        return entries.size();
    }
}
