package at.htl.admin.catalogimport;

import at.htl.model.Product;
import at.htl.service.CatalogStoreResolver.ResolvedStore;

import java.util.List;
import java.util.Map;

/** Writes products of one store. Results are per product id; a transport failure yields UNKNOWN, never an exception. */
public interface CatalogWritePort {

    record WriteOutcome(ApplyStatus status, String reason) {
        public static WriteOutcome saved() {
            return new WriteOutcome(ApplyStatus.SAVED, null);
        }

        public static WriteOutcome failed(String reason) {
            return new WriteOutcome(ApplyStatus.FAILED, reason);
        }

        public static WriteOutcome unknown(String reason) {
            return new WriteOutcome(ApplyStatus.UNKNOWN, reason);
        }
    }

    Map<Integer, WriteOutcome> upsert(ResolvedStore store, List<Product> products);

    /** Deleting an absent product counts as saved (the intended state holds). */
    Map<Integer, WriteOutcome> delete(ResolvedStore store, List<Integer> ids);
}
