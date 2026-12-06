package at.htl.admin.catalogimport.belegplan;

import java.util.HashMap;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

public class InMemoryBelegplanReportStore implements BelegplanReportStore {

    public final Map<UUID, Stored> stored = new HashMap<>();

    @Override
    public void save(Stored value) {
        stored.put(value.sessionId(), value);
    }

    @Override
    public Optional<Stored> find(UUID sessionId) {
        return Optional.ofNullable(stored.get(sessionId));
    }
}
