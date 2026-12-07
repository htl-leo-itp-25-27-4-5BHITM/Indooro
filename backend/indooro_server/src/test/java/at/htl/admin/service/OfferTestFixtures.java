package at.htl.admin.service;

import at.htl.admin.entity.OfferStatus;
import at.htl.admin.entity.StoreOfferEntity;
import at.htl.model.Product;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.io.IOException;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

/** In-memory fakes for {@link StoreOfferService}. */
final class OfferTestFixtures {

    static final ObjectMapper JSON = new ObjectMapper();

    private OfferTestFixtures() {
    }

    static final class FakePersistence implements OfferPersistence {
        final List<StoreOfferEntity> rows = new ArrayList<>();
        int locks;

        @Override
        public void lockStore(UUID storeId) {
            locks++;
        }

        @Override
        public StoreOfferEntity save(StoreOfferEntity offer) {
            if (offer.id == null) {
                offer.id = UUID.randomUUID();
            }
            if (!rows.contains(offer)) {
                rows.add(offer);
            }
            return offer;
        }

        @Override
        public Optional<StoreOfferEntity> findInStore(UUID storeId, UUID offerId) {
            return rows.stream().filter(o -> o.id.equals(offerId) && o.storeId.equals(storeId)).findFirst();
        }

        @Override
        public List<StoreOfferEntity> findOverlapping(UUID storeId, Integer productId, LocalDate from, LocalDate to,
                                                      UUID excludeId) {
            return rows.stream()
                    .filter(o -> o.storeId.equals(storeId) && o.productId.equals(productId)
                            && o.status == OfferStatus.ACTIVE
                            && !o.validFrom.isAfter(to) && !o.validTo.isBefore(from)
                            && !o.id.equals(excludeId))
                    .sorted(Comparator.comparing((StoreOfferEntity o) -> o.validFrom).thenComparing(o -> o.id))
                    .toList();
        }

        private List<StoreOfferEntity> filtered(UUID storeId, OfferRules.State state, LocalDate today) {
            return rows.stream()
                    .filter(o -> o.storeId.equals(storeId))
                    .filter(o -> state == null || OfferRules.stateOn(o.status, o.validFrom, o.validTo, today) == state)
                    .sorted(Comparator.comparing((StoreOfferEntity o) -> o.validTo).thenComparing(o -> o.id))
                    .toList();
        }

        @Override
        public List<StoreOfferEntity> list(UUID storeId, OfferRules.State state, LocalDate today, int page, int size) {
            List<StoreOfferEntity> all = filtered(storeId, state, today);
            int from = Math.min(page * size, all.size());
            return all.subList(from, Math.min(all.size(), from + size));
        }

        @Override
        public long count(UUID storeId, OfferRules.State state, LocalDate today) {
            return filtered(storeId, state, today).size();
        }

        @Override
        public List<StoreOfferEntity> listValid(UUID storeId, LocalDate today) {
            return filtered(storeId, OfferRules.State.VALID, today);
        }
    }

    static final class FakeCatalog implements OfferCatalog {
        /** key: storeCode + ":" + id */
        final Map<String, Product> products = new HashMap<>();
        boolean down;
        int calls;

        void put(String storeCode, Product product) {
            products.put(storeCode + ":" + product.getId(), product);
        }

        @Override
        public Map<Integer, Product> products(String storeCode, Collection<Integer> ids) throws IOException {
            calls++;
            if (down) {
                throw new IOException("down");
            }
            Map<Integer, Product> found = new HashMap<>();
            for (Integer id : ids) {
                Product product = products.get(storeCode + ":" + id);
                if (product != null) {
                    found.put(id, product);
                }
            }
            return found;
        }
    }

    static final class FakeStores implements OfferStoreContext {
        final Map<UUID, StoreInfo> stores = new HashMap<>();
        final Map<UUID, JsonNode> layouts = new HashMap<>();

        @Override
        public Optional<StoreInfo> store(UUID storeId) {
            return Optional.ofNullable(stores.get(storeId));
        }

        @Override
        public JsonNode activeLayout(UUID storeId) {
            return layouts.get(storeId);
        }
    }

    static final class RecordingAudit extends AuditLogService {
        record Entry(String entityType, UUID entityId, String action, String summary, Object before, Object after) {
        }

        final List<Entry> entries = new ArrayList<>();

        @Override
        public void log(String entityType, UUID entityId, String action, String summary, Object before, Object after) {
            entries.add(new Entry(entityType, entityId, action, summary, before, after));
        }
    }

    static Product product(int id, String name, Double price, String layoutCode, String key) {
        Product product = new Product(id, name, price, layoutCode, null, "S1");
        product.setProductKey(key);
        return product;
    }

    static JsonNode layoutOf(String... idAndCategory) {
        var layout = JSON.createObjectNode();
        var array = layout.putArray("elements");
        for (int i = 0; i < idAndCategory.length; i += 2) {
            var element = array.addObject();
            element.put("type", "shelf");
            element.put("id", idAndCategory[i]);
            element.put("category", idAndCategory[i + 1]);
        }
        return layout;
    }
}
