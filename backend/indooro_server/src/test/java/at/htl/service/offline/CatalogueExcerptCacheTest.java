package at.htl.service.offline;

import at.htl.service.offline.OfflinePackageBuilder.BuiltPart;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;

class CatalogueExcerptCacheTest {

    private final AtomicLong now = new AtomicLong(1_000);
    private final AtomicInteger builds = new AtomicInteger();

    private BuiltPart build(String version) {
        builds.incrementAndGet();
        return new BuiltPart("catalogue", new byte[]{1}, version, 1, false, 0);
    }

    @Test
    void reusesWithinTimeToLiveAndRebuildsAfterIt() {
        CatalogueExcerptCache cache = new CatalogueExcerptCache(30_000, 20, now::get);
        UUID store = UUID.randomUUID();

        BuiltPart first = cache.get(store, () -> build("v1"));
        now.addAndGet(29_999);
        assertSame(first, cache.get(store, () -> build("v2")));
        assertEquals(1, builds.get());

        now.addAndGet(1);
        BuiltPart rebuilt = cache.get(store, () -> build("v2"));
        assertEquals("v2", rebuilt.version());
        assertEquals(2, builds.get());
    }

    @Test
    void timeToLiveZeroNeverReuses() {
        CatalogueExcerptCache cache = new CatalogueExcerptCache(0, 20, now::get);
        UUID store = UUID.randomUUID();
        cache.get(store, () -> build("v1"));
        cache.get(store, () -> build("v2"));
        assertEquals(2, builds.get());
    }

    @Test
    void concurrentCallersShareOneBuild() throws Exception {
        CatalogueExcerptCache cache = new CatalogueExcerptCache(30_000, 20, now::get);
        UUID store = UUID.randomUUID();
        CountDownLatch release = new CountDownLatch(1);
        CountDownLatch started = new CountDownLatch(1);
        ExecutorService pool = Executors.newFixedThreadPool(5);
        try {
            List<Future<BuiltPart>> results = new ArrayList<>();
            for (int i = 0; i < 5; i++) {
                results.add(pool.submit(() -> cache.get(store, () -> {
                    started.countDown();
                    try {
                        release.await(10, TimeUnit.SECONDS);
                    } catch (InterruptedException e) {
                        Thread.currentThread().interrupt();
                    }
                    return build("shared");
                })));
            }
            assertEquals(true, started.await(10, TimeUnit.SECONDS));
            Thread.sleep(200); // let the other four callers queue up behind the running build
            release.countDown();
            BuiltPart first = results.get(0).get(10, TimeUnit.SECONDS);
            for (Future<BuiltPart> result : results) {
                assertSame(first, result.get(10, TimeUnit.SECONDS));
            }
            assertEquals(1, builds.get());
        } finally {
            pool.shutdownNow();
        }
    }

    @Test
    void evictsTheOldestStoreAtTheLimit() {
        CatalogueExcerptCache cache = new CatalogueExcerptCache(30_000, 2, now::get);
        UUID a = UUID.randomUUID();
        UUID b = UUID.randomUUID();
        UUID c = UUID.randomUUID();
        cache.get(a, () -> build("a"));
        now.addAndGet(1);
        cache.get(b, () -> build("b"));
        now.addAndGet(1);
        cache.get(c, () -> build("c"));
        assertEquals(2, cache.size());

        cache.get(b, () -> build("b2")); // still cached
        cache.get(c, () -> build("c2")); // still cached
        assertEquals(3, builds.get());
        cache.get(a, () -> build("a2")); // was evicted
        assertEquals(4, builds.get());
        assertEquals(2, cache.size());
    }

    @Test
    void failedBuildIsNotCached() {
        CatalogueExcerptCache cache = new CatalogueExcerptCache(30_000, 20, now::get);
        UUID store = UUID.randomUUID();
        assertThrows(CatalogueUnavailableException.class, () -> cache.get(store, () -> {
            throw new CatalogueUnavailableException("down", null);
        }));
        assertEquals(0, cache.size());
        BuiltPart ok = cache.get(store, () -> build("ok"));
        assertEquals("ok", ok.version());
        assertEquals(1, cache.size());
    }
}
