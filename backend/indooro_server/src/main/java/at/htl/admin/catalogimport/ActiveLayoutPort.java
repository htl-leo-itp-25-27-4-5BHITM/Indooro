package at.htl.admin.catalogimport;

import com.fasterxml.jackson.databind.JsonNode;

import java.util.Optional;
import java.util.UUID;

/** The ACTIVE layout version of a store (without the default-layout fallback). */
public interface ActiveLayoutPort {

    record ActiveLayout(UUID versionId, JsonNode layoutJson) {
    }

    Optional<ActiveLayout> find(UUID storeId);
}
