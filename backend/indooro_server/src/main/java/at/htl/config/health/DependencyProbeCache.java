package at.htl.config.health;

import jakarta.annotation.PreDestroy;
import jakarta.enterprise.context.ApplicationScoped;

import java.time.Clock;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.FutureTask;
import java.util.concurrent.Future;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.SynchronousQueue;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Runs probes on a small bounded executor with a deadline per probe and keeps each result for a few seconds.
 * Concurrent callers share one running probe (single flight), so scrapes and anonymous floods cannot multiply the
 * load on a dependency. Reading a cached value ({@link #peek}) never starts a probe.
 */
@ApplicationScoped
public class DependencyProbeCache {

    static final long TTL_MS = 5_000;
    static final long DEADLINE_MS = 2_000;
    private static final int THREADS = 3;

    private final Clock clock;
    private final long ttlMs;
    private final long deadlineMs;
    private final ThreadPoolExecutor executor;
    private final Map<String, Entry> entries = new java.util.concurrent.ConcurrentHashMap<>();

    private static final class Entry {
        DependencyProbe.Result result;
        long storedAtMs;
        Future<DependencyProbe.Result> inflight;
        long startedNanos;
    }

    public DependencyProbeCache() {
        this(Clock.systemUTC(), TTL_MS, DEADLINE_MS);
    }

    DependencyProbeCache(Clock clock, long ttlMs, long deadlineMs) {
        this.clock = clock;
        this.ttlMs = ttlMs;
        this.deadlineMs = deadlineMs;
        AtomicInteger counter = new AtomicInteger();
        this.executor = new ThreadPoolExecutor(THREADS, THREADS, 30, TimeUnit.SECONDS, new SynchronousQueue<>(), task -> {
            Thread thread = new Thread(task, "dependency-probe-" + counter.incrementAndGet());
            thread.setDaemon(true);
            return thread;
        });
    }

    @PreDestroy
    void shutdown() {
        executor.shutdownNow();
    }

    /** The last stored result, without starting a probe. */
    public Optional<DependencyProbe.Result> peek(String name) {
        Entry entry = entries.get(name);
        if (entry == null) {
            return Optional.empty();
        }
        synchronized (entry) {
            return Optional.ofNullable(entry.result);
        }
    }

    /** Results for all probes, in order; probes run concurrently and each is bounded by the deadline. */
    public Map<String, DependencyProbe.Result> getAll(List<DependencyProbe> probes) {
        List<Future<DependencyProbe.Result>> pending = new ArrayList<>();
        Map<String, DependencyProbe.Result> results = new LinkedHashMap<>();
        for (DependencyProbe probe : probes) {
            Entry entry = entries.computeIfAbsent(probe.name(), key -> new Entry());
            synchronized (entry) {
                long now = clock.millis();
                if (entry.result != null && now - entry.storedAtMs < ttlMs) {
                    results.put(probe.name(), entry.result);
                    pending.add(null);
                    continue;
                }
                if (entry.inflight == null) {
                    try {
                        FutureTask<DependencyProbe.Result> task = new FutureTask<>(probe::check);
                        executor.execute(task);
                        entry.inflight = task;
                        entry.startedNanos = System.nanoTime();
                    } catch (RejectedExecutionException saturated) {
                        results.put(probe.name(), entry.result == null
                                ? DependencyProbe.Result.down(0, DependencyProbe.DETAIL_UNREACHABLE)
                                : entry.result.withDetail(DependencyProbe.DETAIL_STALE));
                        pending.add(null);
                        continue;
                    }
                }
                pending.add(entry.inflight);
            }
        }
        for (int i = 0; i < probes.size(); i++) {
            Future<DependencyProbe.Result> future = pending.get(i);
            if (future != null) {
                results.put(probes.get(i).name(), await(probes.get(i).name(), future));
            }
        }
        return results;
    }

    private DependencyProbe.Result await(String name, Future<DependencyProbe.Result> future) {
        Entry entry = entries.get(name);
        long startedNanos;
        synchronized (entry) {
            startedNanos = entry.startedNanos;
        }
        long remainingMs = Math.max(1, deadlineMs - (System.nanoTime() - startedNanos) / 1_000_000);
        DependencyProbe.Result result;
        try {
            result = future.get(remainingMs, TimeUnit.MILLISECONDS);
        } catch (TimeoutException timeout) {
            future.cancel(true);
            result = DependencyProbe.Result.down(deadlineMs, DependencyProbe.DETAIL_TIMEOUT);
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            result = DependencyProbe.Result.down(0, DependencyProbe.DETAIL_UNREACHABLE);
        } catch (ExecutionException | RuntimeException failed) {
            result = DependencyProbe.Result.down(0, DependencyProbe.DETAIL_UNREACHABLE);
        }
        synchronized (entry) {
            if (entry.inflight == future) {
                entry.result = result;
                entry.storedAtMs = clock.millis();
                entry.inflight = null;
            } else if (entry.result != null) {
                result = entry.result;
            }
        }
        return result;
    }
}
