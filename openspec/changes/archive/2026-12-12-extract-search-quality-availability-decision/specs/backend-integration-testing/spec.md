## ADDED Requirements

### Requirement: OpenSearch integration tests skip locally and fail in CI when the service is missing
Every backend test class that needs a real OpenSearch SHALL decide through one shared function `OpenSearchAvailability.decide(reachable, ci, port, className)`. When OpenSearch is reachable on the configured port the class SHALL run. When it is not reachable and the environment variable `CI` is not `true` (case-insensitive), the class SHALL be skipped with a reason that starts with `OpenSearch nicht erreichbar`. When it is not reachable and `CI` is `true`, the class SHALL fail with a message that names the port and the class and says that skipping is not allowed in CI; a test class SHALL NOT pass silently as skipped in CI because OpenSearch is missing. The decision function SHALL NOT read the environment or probe a socket itself.

#### Scenario: OpenSearch reachable
- **GIVEN** the probe reports the OpenSearch port reachable
- **WHEN** the decision is made with `ci` null, empty, `false`, `true` or `TRUE`
- **THEN** the outcome is run and no skip or failure is raised

#### Scenario: OpenSearch unreachable on a developer machine
- **GIVEN** the probe reports the port unreachable and `ci` is null, empty or `false`
- **WHEN** the decision is made and applied
- **THEN** the outcome is skip, the reason starts with `OpenSearch nicht erreichbar` and names the port, and the test is reported as skipped (aborted assumption)

#### Scenario: OpenSearch unreachable in CI
- **GIVEN** the probe reports the port unreachable and `ci` is `true` or `TRUE`
- **WHEN** the decision is made and applied
- **THEN** the outcome is fail, the message contains the port and the class name and states that skipping is not allowed in CI, and the test is reported as failed (assertion failure), not as skipped

#### Scenario: Every OpenSearch test class uses the shared decision
- **WHEN** `src/test/java` is searched for `getenv("CI")` and `isCi()`
- **THEN** the only hits are `PostgresAvailabilityCondition`, `OpenSearchAvailability` and the classes that decide for PostgreSQL

#### Scenario: Tests do not change the REST contract
- **WHEN** the OpenAPI export runs after the change
- **THEN** the generated document equals the committed one; no test class adds an operation
