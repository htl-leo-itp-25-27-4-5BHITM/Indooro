package at.htl.admin.service;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceException;
import jakarta.ws.rs.WebApplicationException;
import org.jboss.logging.Logger;

import java.util.List;
import java.util.UUID;

/**
 * Schritt {@code layout-versions} der taeglichen Aufbewahrung (EP-90): je Filiale mit mehr als {@code keep}
 * Layout-Versionen werden die Ueberschuesse geloescht. Keine eigene Transaktion; jede Filiale laeuft im
 * {@link LayoutVersionPurger} isoliert. Es wird kein Layout-Inhalt protokolliert.
 */
@ApplicationScoped
public class LayoutVersionRetention {

    private static final Logger LOG = Logger.getLogger(LayoutVersionRetention.class);

    @Inject
    EntityManager em;

    @Inject
    LayoutVersionPurger purger;

    /**
     * @return Summe der geloeschten Zeilen
     * @throws IllegalStateException wenn mindestens eine Filiale uebersprungen wurde (Schritt gilt als FAILED)
     */
    public long purgeAll(int keep) {
        if (keep < 1) {
            return 0L; // 0 = aus; der Job ruft den Schritt dann gar nicht auf
        }
        @SuppressWarnings("unchecked")
        List<Object> storeIds = em.createNativeQuery(
                        "select store_id from layout_versions group by store_id having count(*) > :keep")
                .setParameter("keep", (long) keep)
                .getResultList();
        long deleted = 0;
        int skipped = 0;
        for (Object id : storeIds) {
            UUID storeId = id instanceof UUID uuid ? uuid : UUID.fromString(id.toString());
            try {
                long rows = purger.purgeStore(storeId, keep);
                deleted += rows;
                if (rows > 0) {
                    LOG.infof("Layout version retention deleted %d rows for store %s", rows, storeId);
                }
            } catch (WebApplicationException | PersistenceException failure) {
                skipped++;
                LOG.warnf(failure, "Layout version retention skipped store %s", storeId);
            }
        }
        if (skipped > 0) {
            throw new IllegalStateException(skipped + " store(s) skipped in layout version retention, "
                    + deleted + " rows deleted");
        }
        return deleted;
    }
}
