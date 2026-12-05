package at.htl.admin.service;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;

import java.time.Duration;
import java.time.Instant;

/** Bulk-Loeschungen fuer Upsell-Daten. Jede Methode liefert die Anzahl geloeschter Zeilen. */
@ApplicationScoped
public class DataRetentionService {

    @Inject
    EntityManager entityManager;

    /** Loescht Cache-Eintraege, deren {@code expiresAt} aelter als {@code days} Tage vor {@code now} ist. */
    @Transactional
    public long purgeUpsellCache(Instant now, int days) {
        return executeDelete("delete from UpsellSuggestionCacheEntity c where c.expiresAt < :cutoff", now, days);
    }

    /** Loescht Upsell-Ereignisse, die aelter als {@code days} Tage sind (createdAt). */
    @Transactional
    public long purgeUpsellEvents(Instant now, int days) {
        return executeDelete("delete from UpsellEventEntity e where e.createdAt < :cutoff", now, days);
    }

    /**
     * Loescht Dismissals, deren Unterdrueckung vor mehr als {@code days} Tagen endete. Zeilen ohne
     * {@code suppressedUntil} bleiben erhalten (NULL trifft den Vergleich nicht).
     */
    @Transactional
    public long purgeUpsellDismissals(Instant now, int days) {
        return executeDelete("delete from UpsellDismissalEntity d where d.suppressedUntil < :cutoff", now, days);
    }

    /**
     * Purges catalogue import sessions (rows and snapshot cascade in the database). Removed: terminal sessions and
     * expired OPEN sessions not touched for {@code days} days; an applied session only once a newer one was applied in
     * the same store, so the newest applied session (the one that can be rolled back) always survives.
     */
    @Transactional
    public long purgeCatalogImports(Instant now, int days) {
        return executeDelete("""
                delete from ImportSessionEntity s where s.updatedAt < :cutoff and (
                    s.status in ('STALE', 'ROLLED_BACK', 'DISCARDED', 'EXPIRED', 'OPEN')
                    or (s.status in ('APPLIED', 'APPLY_PARTIAL') and exists (
                        select 1 from ImportSessionEntity n where n.storeId = s.storeId and n.appliedAt > s.appliedAt)))
                """, now, days);
    }

    private long executeDelete(String hql, Instant now, int days) {
        Instant cutoff = now.minus(Duration.ofDays(days));
        return entityManager.createQuery(hql)
                .setParameter("cutoff", cutoff)
                .executeUpdate();
    }
}
