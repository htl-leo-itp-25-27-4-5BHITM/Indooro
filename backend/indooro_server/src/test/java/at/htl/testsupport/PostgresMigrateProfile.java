package at.htl.testsupport;

import io.quarkus.test.junit.QuarkusTestProfile;

import java.util.Map;

/** Shared profile of the PostgreSQL integration tests: Flyway migrates the database at start-up. */
public class PostgresMigrateProfile implements QuarkusTestProfile {
    @Override
    public Map<String, String> getConfigOverrides() {
        return Map.of("quarkus.flyway.migrate-at-start", "true");
    }
}
