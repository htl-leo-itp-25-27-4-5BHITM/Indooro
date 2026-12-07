package at.htl.admin.service;

import at.htl.admin.entity.UserAccessStatus;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;

import java.time.Duration;
import java.time.Instant;

/** Bulk-Loeschungen und Anonymisierungen. Jede Methode liefert die Anzahl betroffener Zeilen. */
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

    /**
     * Opt-in: anonymisiert die Akteure von Audit-Eintraegen, die aelter als {@code days} Tage sind und nicht von
     * {@code SYSTEM} stammen (Label wird {@link RetentionPolicy#ANONYMISED}, Subject NULL). Bei {@code USER_ACCESS}
     * werden zusaetzlich Vorher-/Nachher-JSON geleert und die Zusammenfassung auf die Aktion reduziert. Zeilen werden
     * nie geloescht; der Trigger von {@code audit_logs} laesst dafuer nur diese Spalten zu. Rueckgabe: Summe der Zeilen beider Anweisungen. Ein zweiter Lauf aendert nichts.
     */
    @Transactional
    public long anonymiseAuditActors(Instant now, int days) {
        Instant cutoff = now.minus(Duration.ofDays(days));
        // audit_logs is append-only (guard trigger of change add-admin-audit-log); this transaction may rewrite only
        // actor and content columns. The setting ends with the transaction.
        entityManager.createNativeQuery("select set_config('indooro.audit_anonymise', 'on', true)").getSingleResult();
        long actors = entityManager.createQuery("""
                        update AuditLogEntity a set a.actorLabel = :marker, a.actorSubject = null
                        where a.createdAt < :cutoff and (a.actorRole is null or a.actorRole <> 'SYSTEM')
                        and (a.actorSubject is not null or a.actorLabel is null or a.actorLabel <> :marker)
                        """)
                .setParameter("marker", RetentionPolicy.ANONYMISED)
                .setParameter("cutoff", cutoff)
                .executeUpdate();
        long content = entityManager.createQuery("""
                        update AuditLogEntity a set a.beforeJson = null, a.afterJson = null, a.summary = a.action
                        where a.entityType = 'USER_ACCESS' and a.createdAt < :cutoff
                        and (a.actorRole is null or a.actorRole <> 'SYSTEM')
                        and (a.beforeJson is not null or a.afterJson is not null
                             or a.summary is null or a.summary <> a.action)
                        """)
                .setParameter("cutoff", cutoff)
                .executeUpdate();
        return actors + content;
    }

    /**
     * Opt-in: anonymisiert deaktivierte Zugangszuordnungen, deren letzte Aenderung mehr als {@code days} Tage zurueckliegt
     * (Name wird {@link RetentionPolicy#ANONYMISED}, E-Mail NULL, Subject {@code anon-<id>}). Aktive Zeilen, Rolle,
     * Geltungsbereich und Status bleiben unveraendert. {@code updatedAt} wird durch das Bulk-Update nicht erneuert.
     */
    @Transactional
    public long anonymiseDisabledAccess(Instant now, int days) {
        Instant cutoff = now.minus(Duration.ofDays(days));
        return entityManager.createQuery("""
                        update UserAccessAssignmentEntity u set u.username = :marker, u.email = null,
                            u.keycloakSubject = concat('anon-', cast(u.id as string))
                        where u.status = :disabled and u.updatedAt < :cutoff and u.keycloakSubject not like 'anon-%'
                        """)
                .setParameter("marker", RetentionPolicy.ANONYMISED)
                .setParameter("disabled", UserAccessStatus.DISABLED)
                .setParameter("cutoff", cutoff)
                .executeUpdate();
    }

    private long executeDelete(String hql, Instant now, int days) {
        Instant cutoff = now.minus(Duration.ofDays(days));
        return entityManager.createQuery(hql)
                .setParameter("cutoff", cutoff)
                .executeUpdate();
    }
}
