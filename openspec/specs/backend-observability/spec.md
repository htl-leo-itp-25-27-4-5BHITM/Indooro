# backend-observability Specification

## Purpose
Defines request ids, the access log, optional JSON logging, Prometheus metrics, domain meters and the dependency health group of the backend. Implemented in `backend/indooro_server` (`at/htl/config/RequestContextFilter.java`, `MetricsConfig.java`, `at/htl/config/health`).
## Requirements
### Requirement: Every response carries a request id
The backend SHALL assign a request id to every HTTP request before authentication and REST matching, SHALL return it in the response header `X-Request-Id` for every status code including 401, 404 and 429, and SHALL expose the header to browsers through `quarkus.http.cors.exposed-headers`. An incoming `X-Request-Id` SHALL be used only when it matches `^[A-Za-z0-9._-]{8,64}$`; any other value, including an empty one, SHALL be ignored and replaced by a generated UUID without failing the request.

#### Scenario: Valid client id is echoed
- **GIVEN** a request `GET /api/test-error-probe/status/404` with header `X-Request-Id: demo-12345678`
- **WHEN** the response is returned
- **THEN** its status is 404 and its header `X-Request-Id` is `demo-12345678`

#### Scenario: Missing id is generated
- **GIVEN** a request without `X-Request-Id`
- **WHEN** the response is returned
- **THEN** the header `X-Request-Id` is present and is a UUID

#### Scenario: Unsafe id is replaced
- **GIVEN** requests whose `X-Request-Id` is `short`, a 65-character string, or `abc def 12345` (contains a space), or contains a line break
- **WHEN** each response is returned
- **THEN** the response header is a generated UUID and not the supplied value

#### Scenario: Rejected requests carry the id
- **GIVEN** an anonymous request to a route that requires authentication, and a request for an unknown path
- **WHEN** the responses (401 or 403, and 404) are returned
- **THEN** both contain the header `X-Request-Id`

### Requirement: Log lines of a request carry its request id
The backend SHALL put the request id into the logging context under the key `requestId` for the duration of the request, SHALL include `%X{requestId}` in the plain-text console format, and SHALL make the key available as a field in the JSON log format. Application code running on the worker thread of a blocking REST method SHALL see the same value.

#### Scenario: Id visible inside a resource method
- **GIVEN** a test-only resource that returns `MDC.get("requestId")`
- **WHEN** it is called with `X-Request-Id: demo-87654321`
- **THEN** the response body is `demo-87654321`

#### Scenario: Text format shows the id
- **GIVEN** the default configuration
- **WHEN** the property `quarkus.log.console.format` is read
- **THEN** it contains `%X{requestId}`

### Requirement: One access log line per request without personal data
The backend SHALL write one line per HTTP request to the logger `indooro.access` with the fields `method`, `path`, `status` and `durationMs`. The path SHALL be the request path without query string, without trailing slash, with every segment consisting only of digits or forming a UUID replaced by `{id}`, and cut to at most 120 characters. The line SHALL NOT contain the client address, `X-Forwarded-For`, any request or response header value, the query string, a body, a user name or a token. Requests to `/q/health` and `/q/metrics` SHALL be logged at DEBUG, all others at INFO.

#### Scenario: Path is normalised and the query is dropped
- **GIVEN** a request `GET /api/stores/42/layout/versions/7?token=secret`
- **WHEN** the access line is formatted
- **THEN** the line contains `path=/api/stores/{id}/layout/versions/{id}` and contains neither `42`, `token` nor `secret`

#### Scenario: UUID segments are replaced
- **GIVEN** the path `/api/mobile/stores/3f2b8c1e-1d9a-4c58-9a57-0d6a3b7e5f10/layout`
- **WHEN** it is normalised
- **THEN** the result is `/api/mobile/stores/{id}/layout`

#### Scenario: Long path is bounded
- **GIVEN** a path of 500 characters
- **WHEN** it is normalised
- **THEN** the result has at most 120 characters

#### Scenario: Access line for a served request
- **GIVEN** a captured `indooro.access` log
- **WHEN** `GET /api/test-error-probe/status/404` is served
- **THEN** exactly one record exists with `method=GET`, `status=404` and `durationMs` a non-negative integer, and its MDC `requestId` equals the response header

#### Scenario: Probe traffic is quiet
- **GIVEN** the logger `indooro.access` at level INFO
- **WHEN** `GET /q/health/live` is served
- **THEN** no INFO record is written for it

### Requirement: Structured logging is an opt-in switch
The backend SHALL support JSON console logging through the environment variable `LOG_JSON` (property `quarkus.log.console.json`), SHALL default it to `false`, and SHALL leave the deployment manifests unchanged.

#### Scenario: Default stays plain text
- **GIVEN** no `LOG_JSON` variable
- **WHEN** the configuration is read
- **THEN** `quarkus.log.console.json` is `false`

#### Scenario: JSON output contains the request id
- **GIVEN** a test profile with JSON logging enabled to a file handler
- **WHEN** a request with `X-Request-Id: demo-12345678` is served
- **THEN** the log file contains a line that parses as a JSON object whose `mdc.requestId` is `demo-12345678` and whose `loggerName` is `indooro.access`

### Requirement: Error records share the request id
When a request id exists, the `correlationId` of a 5xx response body, of the `error_logs` row and of the error log line SHALL equal the request id; without a request id the existing random UUID SHALL be used. The error envelope fields SHALL NOT change.

#### Scenario: Unhandled error reports the request id
- **GIVEN** a request `GET /api/test-error-probe/boom` with `X-Request-Id: demo-12345678`
- **WHEN** the 500 response is returned
- **THEN** the body field `correlationId` is `demo-12345678`, the mocked `ErrorLogService.record` received `demo-12345678` as correlation id, and no other body field was added or removed

#### Scenario: Mapper used outside a request
- **GIVEN** `ApiThrowableExceptionMapper.toResponse` called in a plain unit test without request context
- **WHEN** the response is built
- **THEN** `correlationId` is a UUID

### Requirement: Metrics are exposed to operators only
The backend SHALL provide Prometheus metrics at `/q/metrics` containing the Quarkus HTTP server, JVM and datasource pool meters, and SHALL require the role `admin` for `/q/metrics` and for every path below `/q/health/group/`. Anonymous requests SHALL be rejected. The endpoint SHALL NOT be added to `openspec/specs/shared-api/openapi.yaml`.

#### Scenario: Anonymous scrape is rejected
- **WHEN** `GET /q/metrics` is called without credentials
- **THEN** the status is 401 or 403 and the body contains no `http_server_requests`

#### Scenario: Admin scrape lists HTTP meters
- **GIVEN** an authenticated user with role `admin` and one earlier call of `/api/test-error-probe/status/404`
- **WHEN** `GET /q/metrics` is called
- **THEN** the status is 200 and the body contains `http_server_requests_seconds_count` and `jvm_memory_used_bytes`

#### Scenario: Liveness and readiness stay anonymous
- **WHEN** `GET /q/health/live` and `GET /q/health/ready` are called without credentials
- **THEN** neither response is 401 or 403

### Requirement: Domain meters have fixed low-cardinality tags
The backend SHALL count rate-limit rejections as `indooro.ratelimit.rejected` with tag `group` in {`upsell`, `upsell-event`, `heavy`}, SHALL count OpenAI ranking calls as `indooro.openai.ranking` with tag `outcome` in {`ok`, `http_error`, `io_error`, `fallback`}, and SHALL expose `indooro.dependency.up` as a gauge with value 1 or 0 and tag `dependency` in {`postgres`, `opensearch`, `keycloak`}. No meter tag SHALL contain a user, store, product, address or free text.

#### Scenario: Rate-limit rejection is counted
- **GIVEN** a `MobileRateLimitFilter` with `indooro.ratelimit.upsell.max-requests=1` and a `SimpleMeterRegistry`
- **WHEN** two upsell POST requests arrive from the same client key
- **THEN** the second is answered 429 and the counter `indooro.ratelimit.rejected{group="upsell"}` is 1

#### Scenario: OpenAI outcomes are counted
- **GIVEN** the local stub server answering 200, then 500, then a closed port, and a fallback invocation
- **WHEN** `OpenAiRankingClient.post` and `postFallback` are called accordingly
- **THEN** the counters `outcome=ok`, `http_error`, `io_error` and `fallback` are each 1

#### Scenario: Gauge follows the cached probe result
- **GIVEN** a probe cache whose OpenSearch probe returned down
- **WHEN** the gauge is read
- **THEN** `indooro.dependency.up{dependency="opensearch"}` is 0 and no probe is started by reading the gauge

### Requirement: Dependency health is reported in a separate group
The backend SHALL provide the health group `dependencies` at `/q/health/group/dependencies` with live checks for PostgreSQL, OpenSearch and the Keycloak OIDC discovery document, each bounded by a 2 s deadline, cached for 5 s with single flight, and SHALL report OpenAI only as `configured` or `not-configured` without any network call. A failing dependency SHALL make the group status DOWN (HTTP 503) and SHALL NOT change the result of `/q/health/live` or `/q/health/ready`. The response data SHALL contain only dependency names, `UP`/`DOWN`, latency in ms and a detail code from the fixed set `ok`, `timeout`, `unreachable`, `http_status`, `stale`, `disabled`.

#### Scenario: All dependencies up
- **GIVEN** probes that all return up
- **WHEN** the group check is called
- **THEN** its status is UP and data contains `postgres`, `opensearch` and `keycloak` as `UP` with a `latencyMs` each

#### Scenario: One dependency down keeps readiness unchanged
- **GIVEN** the OpenSearch probe returns down
- **WHEN** `GET /q/health/group/dependencies` (as admin) and `GET /q/health/ready` are called
- **THEN** the group answers 503 with `opensearch` `DOWN` and detail `unreachable`, and the check names of `/q/health/ready` do not include `postgres`, `opensearch` or `keycloak` other than the existing `opensearch-indices`

#### Scenario: Slow dependency times out
- **GIVEN** a Keycloak stub that answers after 5 s
- **WHEN** the Keycloak probe runs
- **THEN** it returns down with detail `timeout` after at most 2.5 s

#### Scenario: Result is cached
- **GIVEN** a probe cache with TTL 5 s and a fake clock
- **WHEN** the group check is called twice within 5 s and once after 6 s
- **THEN** the underlying probes are executed twice in total

#### Scenario: No secrets or addresses in the response
- **GIVEN** `openai.api-key=sk-test-secret` and a Keycloak URL `http://keycloak.internal:8180/realms/indooro`
- **WHEN** the group response is serialised
- **THEN** it contains neither `sk-test-secret`, `keycloak.internal` nor `8180`, and `openai` is `configured`

#### Scenario: OIDC disabled
- **GIVEN** `quarkus.oidc.enabled=false`
- **WHEN** the Keycloak probe runs
- **THEN** its detail is `disabled` and it does not make the group DOWN

#### Scenario: Group checks do not leak into probes
- **WHEN** `GET /q/health/live` and `GET /q/health/ready` are called
- **THEN** their bodies contain no check named `dependencies`

