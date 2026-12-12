## ADDED Requirements

### Requirement: Backend tests probe service ports through one helper
Backend test code under `src/test/java` SHALL check whether a service port accepts connections only through `at.htl.testsupport.ServiceProbe`. A test class SHALL NOT declare its own socket probe (a method named `isReachable`, or any `new Socket(` outside `ServiceProbe`), except the documented allow list of the guard test. The probe SHALL return true when the connection is accepted within the timeout and false on any `IOException` or timeout, and SHALL close its socket. OpenSearch test classes SHALL obtain their reachability through `OpenSearchAvailability.probe(port)` and decide through `OpenSearchAvailability.require(...)`. Replacing a private probe with the helper SHALL NOT change the outcome of any test class: reachable runs, unreachable without `CI=true` is skipped, unreachable with `CI=true` fails. A build SHALL fail when a new inline probe is added.

#### Scenario: Probe of a listening port
- **GIVEN** a `ServerSocket` is bound to a free loopback port chosen by `TestPorts.freePort()`
- **WHEN** `ServiceProbe.isReachable("localhost", port, 500)` is called
- **THEN** it returns true and the probing socket is closed

#### Scenario: Probe of a closed port
- **GIVEN** a loopback port that was free and is closed again
- **WHEN** `ServiceProbe.isReachable("localhost", port, 500)` is called
- **THEN** it returns false and no exception is thrown

#### Scenario: OpenSearch probe uses the local 500 ms probe
- **GIVEN** a listening loopback port
- **WHEN** `OpenSearchAvailability.probe(port)` is called
- **THEN** it returns true, and it returns false for the same port after the listener is closed

#### Scenario: A new inline probe fails the guard
- **GIVEN** a source tree in which one test class declares `private static boolean isReachable(String host, int port)` with a `new Socket()` body
- **WHEN** the guard scans the sources
- **THEN** it reports that file and line, and names `ServiceProbe` as the place for the probe

#### Scenario: The allow list and comments do not trigger the guard
- **GIVEN** `ServiceProbe.java`, an allow-listed class that uses `new Socket(`, and a class that mentions `new Socket(` only in a comment or a string
- **WHEN** the guard scans the sources
- **THEN** it reports no violation

#### Scenario: The real test tree is clean
- **WHEN** the guard scans `backend/indooro_server/src/test/java`
- **THEN** it reports no violation

#### Scenario: Outcomes of the converted classes are unchanged
- **GIVEN** the `backend-test` job with an OpenSearch and a PostgreSQL service
- **WHEN** the job runs on the head of the change
- **THEN** every converted test class reports the same `Tests run` and `Skipped` as in the baseline run recorded before the change, and the classes of the OpenSearch rule report `Skipped: 0`

#### Scenario: Unreachable service keeps the CI rule after conversion
- **GIVEN** no OpenSearch is listening on the configured port
- **WHEN** a converted OpenSearch class runs without `CI=true`, and again with `CI=true`
- **THEN** the first run reports the class as skipped with a reason starting `OpenSearch nicht erreichbar`, and the second reports it as failed naming the port and the class
