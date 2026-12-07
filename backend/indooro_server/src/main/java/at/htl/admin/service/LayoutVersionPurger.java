package at.htl.admin.service;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;

import java.util.UUID;

/**
 * Loescht die Layout-Versionen einer Filiale in einer eigenen kurzen Transaktion unter der Filialsperre, die auch
 * Speichern, Wiederherstellen und Veroeffentlichen nutzen (EP-90).
 */
@ApplicationScoped
public class LayoutVersionPurger {

    private static final String DELETE_SURPLUS = """
            delete from layout_versions
             where id in (select ranked.id from (
                     select id, status,
                            row_number() over (partition by store_id order by version_no desc) as rn
                       from layout_versions where store_id = :storeId) ranked
                    where ranked.rn > :keep and ranked.status <> 'ACTIVE')
               and id not in (select layout_id from layout_publications where store_id = :storeId)
            """;

    @Inject
    StoreAdminService storeAdminService;

    @Inject
    EntityManager em;

    /** Loescht alle ungeschuetzten Versionen ausserhalb der neuesten {@code keep}; liefert die Zahl der Zeilen. */
    @Transactional(Transactional.TxType.REQUIRES_NEW)
    public long purgeStore(UUID storeId, int keep) {
        if (keep < 1) {
            return 0L; // 0 = aus; nie "alles ausser aktiv/veroeffentlicht" loeschen
        }
        storeAdminService.lockStore(storeId);
        return em.createNativeQuery(DELETE_SURPLUS)
                .setParameter("storeId", storeId)
                .setParameter("keep", keep)
                .executeUpdate();
    }
}
