package at.htl.service;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.ws.rs.WebApplicationException;
import jakarta.ws.rs.core.Response;

import java.time.Duration;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;

/**
 * Store-scoped writer lock shared by catalogue import sessions (apply, resume, rollback: exclusive) and every
 * ordinary product writer (upsert, delete, bulk: shared tickets). A competing writer gets HTTP 409 at once while an
 * import session holds the lock; a session waits briefly for writers that are already in flight.
 * The lock lives in this process (one backend replica); the partial unique index on APPLYING sessions guards the rest.
 */
@ApplicationScoped
public class StoreWriteLock {

    public static final String LOCKED_MESSAGE =
            "STORE_LOCKED: Das Sortiment wird gerade durch einen Import geändert. Bitte später erneut versuchen.";

    private static final class State {
        int writers;
        UUID owner;
    }

    private final Map<UUID, State> states = new HashMap<>();

    /** Ticket of an ordinary writer; close it after the write. */
    public interface Ticket extends AutoCloseable {
        @Override
        void close();
    }

    /** Registers an ordinary writer; throws 409 while an import session holds the store. */
    public synchronized Ticket acquireWriter(UUID storeId) {
        State state = states.computeIfAbsent(storeId, id -> new State());
        if (state.owner != null) {
            throw new WebApplicationException(LOCKED_MESSAGE, Response.Status.CONFLICT);
        }
        state.writers++;
        return new Ticket() {
            private boolean closed;

            @Override
            public void close() {
                release();
            }

            private void release() {
                synchronized (StoreWriteLock.this) {
                    if (!closed) {
                        closed = true;
                        State current = states.get(storeId);
                        if (current != null) {
                            current.writers--;
                            cleanup(storeId, current);
                            StoreWriteLock.this.notifyAll();
                        }
                    }
                }
            }
        };
    }

    /** True when {@code owner} now holds the store exclusively (re-entrant for the same owner). */
    public synchronized boolean tryAcquireExclusive(UUID storeId, UUID owner, Duration waitForWriters) {
        State state = states.computeIfAbsent(storeId, id -> new State());
        if (state.owner != null) {
            return state.owner.equals(owner);
        }
        state.owner = owner;
        long deadline = System.nanoTime() + waitForWriters.toNanos();
        try {
            while (state.writers > 0) {
                long remaining = deadline - System.nanoTime();
                if (remaining <= 0) {
                    state.owner = null;
                    cleanup(storeId, state);
                    return false;
                }
                java.util.concurrent.TimeUnit.NANOSECONDS.timedWait(this, remaining);
            }
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            state.owner = null;
            cleanup(storeId, state);
            return false;
        }
        return true;
    }

    public synchronized void releaseExclusive(UUID storeId, UUID owner) {
        State state = states.get(storeId);
        if (state != null && owner.equals(state.owner)) {
            state.owner = null;
            cleanup(storeId, state);
        }
    }

    public synchronized boolean isLocked(UUID storeId) {
        State state = states.get(storeId);
        return state != null && state.owner != null;
    }

    private void cleanup(UUID storeId, State state) {
        if (state.owner == null && state.writers == 0) {
            states.remove(storeId);
        }
    }
}
