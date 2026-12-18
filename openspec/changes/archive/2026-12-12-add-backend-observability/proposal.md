## Why

The backend can tell Kubernetes that it is alive and that its OpenSearch indices were prepared, but an operator cannot answer the usual questions: which request produced this error, how slow is a route, is a dependency down right now. Checked state (2026-12-05):

- Health: `quarkus-smallrye-health` is a dependency (`backend/indooro_server/pom.xml`), startup and liveness probes use `/q/health/live`, readiness uses `/q/health/ready` (`k8s/backend.yaml`, delivered by `harden-platform-security-baseline` 5.4). The only custom check is `OpenSearchReadinessCheck`, which reads the flag `OpenSearchStartup.isReady()`. That flag is set once by `prepare()` and never turns false again, so a later OpenSearch outage is invisible. No check reaches Keycloak. `GET /api/admin/health` (`AdminResource.health`) returns a constant `{"status":"UP"}`.
- Logs: all classes use `org.jboss.logging.Logger` with free text. No request id exists in log lines. The only identifier is the `correlationId` that `ApiThrowableExceptionMapper` and `ApiWebApplicationExceptionMapper` generate (`UUID.randomUUID()`) after a 5xx; it appears in one log line, the `error_logs` row and the response body, but not in the log lines of the failing request before the error and not in any 2xx/4xx request. No JSON log format, no access log (`quarkus.log.*` in `application.properties` only sets levels).
- Metrics: no Micrometer or other metrics extension (`grep -ri "micrometer\|metrics" backend/indooro_server/pom.xml` finds nothing). Rate-limit rejections (`MobileRateLimitFilter`), OpenAI fallbacks (`OpenAiRankingClient.postFallback`) and slow routes are not counted anywhere.
- Already covered elsewhere and not repeated here: `optimize-backend-data-access` (query counts, pools, retention jobs, `DataRetentionJob`), `release-pilot-backend` and `harden-platform-security-baseline` (probes in manifests, rollout, smoke check scripts), `ErrorLogService` (persisted 5xx), `AuditLogService` (who changed what, EP-48 extends it), `add-offline-store-package` and others (no telemetry).

## What Changes

- New request context filter (Vert.x route filter, same mechanism as `ApiResponseHeadersFilter`): accepts a client `X-Request-Id` only when it matches `[A-Za-z0-9._-]{8,64}`, otherwise generates a UUID; sets it on every response (including 401, 404, 429), puts it into the logging MDC key `requestId`, and writes one access log line per request at logger `indooro.access` (method, normalised path without query and with numeric/UUID segments replaced by `{id}`, status, duration in ms, request id). No client address, no query string, no headers, no body, no user name.
- The two exception mappers use the request id as `correlationId` when present, so error log rows, log lines and response body share one id (field names and envelope unchanged).
- Structured logs: dependency `quarkus-logging-json`; `quarkus.log.console.json` is switched by the environment variable `LOG_JSON` and is off by default (no change for existing deployments); the plain-text format gets `%X{requestId}`.
- Metrics: dependency `quarkus-micrometer-registry-prometheus`; HTTP server metrics, JVM metrics and the datasource pool metrics, plus three custom meters with fixed low-cardinality tags: `indooro.ratelimit.rejected{group}`, `indooro.openai.ranking{outcome}`, `indooro.dependency.up{dependency}`. `/q/metrics` requires the role `admin` (no anonymous exposure).
- Dependency health: new health group `dependencies` (`/q/health/group/dependencies`, role `admin`) with live checks for PostgreSQL, OpenSearch and Keycloak (OIDC discovery document) and an informational entry for OpenAI (configured yes/no, never called). Probes run with a 2 s deadline, results are cached for 5 s. Liveness and readiness stay unchanged, so a dependency outage never removes the pod from the service.
- Local run documentation (`backend/indooro_server/README.md`): how to see the request id, switch JSON logs, scrape `/q/metrics` with a token from the local Keycloak, read the dependency group.

## Capabilities

### New Capabilities

- `backend-observability`: request id and access log, structured log switch, metrics endpoint and custom meters, dependency health group.

### Modified Capabilities

- None. `backend-core` requirement "Mapped API errors use one envelope and are recorded" is not edited; the `correlationId` value changes source only (see design decision 5) and EP-50 (`unify-api-error-model`) owns the envelope.

## Impact

- Backend files: new `at/htl/config/RequestContextFilter.java`, `RequestIds.java`, `PathTemplates.java`, `MetricsConfig.java` (meter names), `at/htl/config/health/DependencyProbe.java`, `PostgresProbe.java`, `OpenSearchProbe.java`, `KeycloakProbe.java`, `DependencyHealthCheck.java`; small edits in `MobileRateLimitFilter.java` (counter), `OpenAiRankingClient.java` (outcome counter), `ApiThrowableExceptionMapper.java` and `ApiWebApplicationExceptionMapper.java` (correlation id source), `pom.xml` (two Quarkus BOM managed extensions, version 3.6.0 from the existing BOM, Apache-2.0), `application.properties` (log, micrometer, auth permission, CORS header list), `README.md`.
- Tests: `RequestContextFilterTest`, `PathTemplatesTest`, `RequestIdsTest`, `MetricsEndpointTest`, `DependencyHealthCheckTest` and per-probe tests with a local stub HTTP server, `MobileRateLimitFilterTest` and `OpenAiRankingClientTest` extensions, extended `HealthEndpointTest`.
- API contract: none. `/q/*` endpoints are not part of `openspec/specs/shared-api/openapi.yaml`; the response header `X-Request-Id` is added to `quarkus.http.cors.exposed-headers`. No change of `api/openapi`, so the contract rule is not touched.
- Database: none, no Flyway migration. Admin UI, iOS: none.
- Dependencies by EP id: none hard. Soft EP-50 (`unify-api-error-model`, edits the same two mappers; whichever merges second adapts the one-line `correlationId` source), soft EP-47 (`add-privacy-and-retention-controls`, same privacy rules for logs; this change logs no personal data), soft EP-38 and EP-43 (`MobileRateLimitFilter.java`, `application.properties` rate-limit keys).
- Shared files that can conflict: `application.properties`, `pom.xml`, `MobileRateLimitFilter.java`, `ApiThrowableExceptionMapper.java`, `ApiWebApplicationExceptionMapper.java`, `OpenAiRankingClient.java`.
- Lane: `backend-platform` (defined with this change). Cloud class 1: everything runs and is tested on Linux with `./mvnw -B test`; no Docker needed (probes are tested against local stub servers).
- NOT in this change: any change to `k8s/**`, `docker-compose.yml`, `DEPLOYMENT.md`, CI workflows, ingress or network policy; running a Prometheus, Grafana or alert rules; tracing (OpenTelemetry); a log shipper; changing liveness or readiness semantics; the error envelope (EP-50); audit log (EP-48); retention of logs (EP-47); metrics for the iOS app or admin UI; any paid service or account.
