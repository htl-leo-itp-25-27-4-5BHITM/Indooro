## Context

Verified starting point (code read on this branch):

- `OpenSearchStartup` (`at/htl/config`) prepares indices and sets a `volatile boolean ready`; `retry()` runs every 30 s only while not ready. `OpenSearchReadinessCheck` (`@Readiness`, name `opensearch-indices`) reports that flag. In `%test` the preparation is disabled, so `HealthEndpointTest` expects readiness 503 with the check name present.
- Health endpoints are anonymous: `application.properties` has no permission entry for `/q/*`, `HealthEndpointTest` calls them without credentials.
- `ApiResponseHeadersFilter` registers a Vert.x filter via `Filters.register(handler, 3000)` "before HTTP authentication and REST matching can terminate the request"; this is the pattern for a filter that must also see 401/404/429.
- `MobileRateLimitFilter` (`@ServerRequestFilter`) builds a 429 response for the groups `upsell`, `upsell-event`, `heavy`.
- `OpenAiRankingClient.post` has `@Bulkhead(4, queue 16)`, `@Timeout`, `@Fallback(postFallback)`; non-2xx and `IOException` return `Optional.empty()`.
- `ApiThrowableExceptionMapper` and `ApiWebApplicationExceptionMapper` create `correlationId = UUID.randomUUID()` (5xx only for the second), pass it to `ErrorLogService.record` and put it in `ApiErrorResponse.correlationId`.
- Quarkus platform 3.6.0 (`pom.xml`); `quarkus-micrometer-registry-prometheus` and `quarkus-logging-json` exist at 3.6.0 in Maven Central and are managed by the imported BOM.
- Privacy facts: the server stores no customer position (`docs/engineering/FACTS.md`); anonymous mobile routes are called by shoppers, so logs must not carry address, query or identity.

## Goals / Non-Goals

Goals:
- Every response carries `X-Request-Id`; every log line of that request carries it (MDC); one access line per request; errors link to the same id.
- Opt-in JSON logs, off by default.
- A metrics endpoint with HTTP, JVM, pool and three domain meters, not readable anonymously.
- A dependency view that reflects the present state of PostgreSQL, OpenSearch and Keycloak without changing probe behaviour.
- All of it implementable and testable on Linux without Docker, deployment manifests untouched.

Non-goals: see proposal "NOT in this change". Also not: alerting thresholds, SLOs, dashboards, log retention, trace propagation.

## Decisions

### 1. Request id: Vert.x route filter, not a JAX-RS filter

A `Filters` handler at priority 3100 (above `ApiResponseHeadersFilter` at 3000) runs for every HTTP request, including those rejected by authentication or the rate limiter and static files. A JAX-RS `ContainerRequestFilter` would miss 401/404. Alternative `quarkus.http.access-log` pattern with `%{i,X-Request-Id}`: rejected, it cannot generate ids, cannot fill the MDC and logs the query string.

Algorithm: `RequestIds.resolve(String incoming)` returns `incoming` if it matches `^[A-Za-z0-9._-]{8,64}$`, else `UUID.randomUUID().toString()`. The charset rule prevents log injection (CR/LF, JSON metacharacters) and unbounded size. The handler stores the id in `RoutingContext.put("requestId", id)`, sets the response header `X-Request-Id` immediately (headers are written when the response starts, so setting it before `next()` covers errors), calls `org.jboss.logging.MDC.put("requestId", id)`, registers `context.addBodyEndHandler` (access line, MDC removal is not needed because Quarkus keeps MDC in the Vert.x duplicated context and it ends with the request) and calls `context.next()`.

Open technical check (task 1.4, decide by test, not by guess): that the MDC value set on the event loop is visible in the worker thread that runs a `@Blocking` JAX-RS method of this application. Quarkus 3.6 provides a context-local MDC for Vert.x duplicated contexts; if the test shows it is not visible, fall back to setting the MDC in a `@ServerRequestFilter` additionally (reading the id from `CurrentVertxRequest`). The requirement in the spec does not change.

### 2. Access log line

Logger `indooro.access`, level INFO, message `method=GET path=/api/stores/{id}/layout status=200 durationMs=12`. `requestId` comes from the MDC (text format `%X{requestId}`, JSON field `mdc.requestId`). `PathTemplates.normalize(path)` strips a trailing slash, replaces segments that are all digits or match a UUID with `{id}`, and truncates the result to 120 characters. No query, no client address, no `Authorization`, no user. `/q/health/*` and `/q/metrics` are logged at DEBUG so probes do not flood the log. Duration uses `System.nanoTime()` taken in the handler.

### 3. Structured logs: switch, not default

Add `quarkus-logging-json`. `application.properties`: `quarkus.log.console.json=${LOG_JSON:false}`, `%test.quarkus.log.console.json=false`. Format: `quarkus.log.console.format=%d{yyyy-MM-dd HH:mm:ss,SSS} %-5p [%c{3.}] (%t) [%X{requestId}] %s%e%n`. Alternative: JSON default in `%prod`: rejected, it changes what operators see after the next rollout; enabling is a deployment decision (open question 1). `quarkus.log.console.json` is a run-time property in Quarkus 3.6 (verify in task 1.3 by starting the test with the property set).

### 4. Metrics

`quarkus-micrometer-registry-prometheus`. Defaults kept: `http_server_requests_seconds{method,uri,status,outcome}` (uri is the matched template; unmatched requests are bucketed by Quarkus and the number of distinct uri tags is capped by `quarkus.micrometer.binder.http-server.max-uri-tags`, default 100, keep), JVM binders. Add `quarkus.datasource.metrics.enabled=true` for pool gauges (verify the key against the Quarkus 3.6 guide in task 1.2; if the key differs, use the documented one). Custom meters, names fixed in `MetricsConfig`:

| Meter | Type | Tags (all from fixed sets) | Where |
|---|---|---|---|
| `indooro.ratelimit.rejected` | counter | `group` in `upsell`, `upsell-event`, `heavy` | `MobileRateLimitFilter.filter` at the 429 branch |
| `indooro.openai.ranking` | counter | `outcome` in `ok`, `http_error`, `io_error`, `fallback` | `OpenAiRankingClient.post` and `postFallback` |
| `indooro.dependency.up` | gauge 0/1 | `dependency` in `postgres`, `opensearch`, `keycloak` | reads the cached result of decision 6; no probe is started by a scrape |

No tag ever contains a user, store id, product id, IP or free text. Endpoint exposure: `quarkus.http.auth.policy.ops.roles-allowed=admin`, `quarkus.http.auth.permission.ops.paths=/q/metrics,/q/metrics/*,/q/health/group/*` with `policy=ops`. Alternative: `quarkus.management.*` separate port: rejected here, it needs a new container port and service wiring (deployment change). Alternative: anonymous: rejected, metrics list route names and error rates. Consequence: a Prometheus without a token cannot scrape; nothing scrapes today (open question 2).

In `%test` the existing line `%test.quarkus.http.auth.permission.admin.policy=permit` does not cover the new permission; tests use `@TestSecurity(user = "ops", roles = "admin")` (extension `quarkus-test-security` is already a test dependency) and assert that an anonymous call is rejected (401 or 403, the test records which).

### 5. Correlation id source

`RequestIds.current()` returns the request id from the MDC, or empty outside a request. Both mappers use `RequestIds.current().orElseGet(() -> UUID.randomUUID().toString())`. Effect: for every 5xx the response body `correlationId`, the `error_logs` row (`[correlationId=...]` prefix), the error log line and the access line show the same value, and the support person can search by the header value of the response. Unique-violation 409s keep `null` in the body as today. Alternative: add a new `requestId` field to `ApiErrorResponse`: rejected, the envelope belongs to EP-50 and the contract rule (`api/openapi`) would apply.

### 6. Dependency health group

`DependencyHealthCheck implements HealthCheck`, annotated `@HealthGroup("dependencies")` (SmallRye Health; served at `/q/health/group/dependencies`). Not `@Readiness`, not `@Liveness`: a failing dependency must not take pods out of the service (the mobile API still serves layouts and recipes from PostgreSQL when OpenSearch is down, and the admin API works when Keycloak is down for anonymous mobile traffic). Each dependency is a `DependencyProbe` (`String name()`, `Result check()` with `up`, `latencyMs`, `detail` code from a fixed set such as `ok`, `timeout`, `unreachable`, `http_status`):

- `PostgresProbe`: `AgroalDataSource.getConnection().isValid(1)`.
- `OpenSearchProbe`: `OpenSearchClient.ping()` (opensearch-java 2.9.0).
- `KeycloakProbe`: `GET <quarkus.oidc.auth-server-url>/.well-known/openid-configuration` with `java.net.http.HttpClient`, connect and request timeout 2 s; 2xx is up. Skipped as `disabled` when `quarkus.oidc.enabled=false` (the `%test` profile).
- OpenAI: not probed (paid, rate limited). The group adds the data entry `openai` = `configured` or `not-configured` from `openai.upsell.enabled` and a non-blank `openai.api-key`; it never makes the group DOWN and never exposes the key.

A `DependencyProbeCache` runs the probes on a small bounded executor with a 2 s deadline per probe and keeps the result for 5 s (single flight), so an anonymous flood or a Prometheus scrape cannot multiply load on the dependencies; the gauge reads the same cache. Response data contains only names, `up`, `latencyMs` and the fixed `detail` code; no host names, URLs, exception messages. Results: group status DOWN (HTTP 503) when any probe is down.

Why the `OpenSearchReadinessCheck` flag is left alone: it gates start-up (index preparation) and has a test (`HealthEndpointTest`); changing it to a live ping would alter pod routing on a transient outage.

### 7. Documentation

`backend/indooro_server/README.md` gets a section "Observability (local)": `curl -i localhost:8080/api/stores -H 'X-Request-Id: demo-12345678'`, how the id appears in the log and the `error_logs` page, `LOG_JSON=true ./mvnw quarkus:dev`, fetching a token from the local Keycloak and `curl -H "Authorization: Bearer $T" localhost:8080/q/metrics`, and the dependency group. All commands are local; no cluster command.

## Data shapes

- Header `X-Request-Id: <8..64 chars of [A-Za-z0-9._-]>`.
- Access line: `method=<M> path=<normalised> status=<n> durationMs=<n>`; MDC `requestId`.
- `/q/health/group/dependencies` body (SmallRye format): `{"status":"UP","checks":[{"name":"dependencies","status":"UP","data":{"postgres":"UP","postgres.latencyMs":3,"opensearch":"UP","opensearch.latencyMs":5,"keycloak":"UP","keycloak.latencyMs":8,"openai":"not-configured"}}]}`.

## Error cases

- Invalid incoming id (too short, too long, characters outside the set, empty): ignored, a generated id is used, no 400.
- Probe throws or exceeds 2 s: that dependency is `down` with detail `timeout` or `unreachable`; the endpoint still answers within about 2.5 s.
- Cache executor saturated: the probe result stays the previous cached value with `detail` `stale`; never blocks the request thread beyond 2 s.
- Micrometer cardinality: tag values come from fixed sets; `PathTemplates` output is only logged, never used as a tag.
- Metrics scrape without credentials: 401 or 403 from the permission, the body names no meter.

## Risks / Trade-offs

- [MDC not propagated to worker threads] -> decided by test 1.4 with the stated fallback.
- [`quarkus.log.console.json` or the datasource metrics key differ in 3.6.0] -> tasks 1.2 and 1.3 check against a started test application before the rest builds on them.
- [New extensions slow `@QuarkusTest` start-up or break `OpenApiExportTest`] -> run the whole suite in task 1.5 right after adding the dependencies; if the OpenAPI export lists `/q/metrics`, exclude it with `mp.openapi.scan.exclude.packages` or the documented key; the contract rule is not touched.
- [Access log volume on a busy store] -> one INFO line per request is about 100 bytes; health and metrics at DEBUG; the level is configurable with `quarkus.log.category."indooro.access".level`.
- [Role `admin` for metrics blocks a plain Prometheus] -> deliberate; open question 2.
- [Mapper edit conflicts with EP-50] -> two one-line edits; spec scenario describes behaviour, not code lines.
- [Jacoco/coverage] -> `at/htl/config/**` is excluded from the JaCoCo report (`pom.xml`), so new tests in that package do not change coverage figures; tests are still required by the tasks.

## Migration Plan

No data migration. Behaviour changes visible to existing deployments after the next normal rollout: response header `X-Request-Id`, an INFO line per request, `[requestId]` in the text log format, `/q/metrics` (admin only) and the dependency group (admin only). JSON logs stay off until someone sets `LOG_JSON=true`. Rollback: revert the commit; nothing is persisted.

## Test Strategy

Pure unit tests (`RequestIds`, `PathTemplates`, probe result mapping, cache TTL with a fake clock), `@QuarkusTest` for the filter on 200/401/404/429, metrics endpoint and group endpoint, stub `com.sun.net.httpserver.HttpServer` for the Keycloak probe (pattern: `OpenAiStubServer`), Mockito for the OpenSearch client and the data source. No test needs Docker, a real OpenSearch, PostgreSQL or Keycloak.

## Open Questions for the team

1. Enable JSON logs and the request id format in the deployed backend (`LOG_JSON=true` in `k8s/backend.yaml`)? That is a deployment change and a follow-up change after this one.
2. How should metrics be scraped in LeoCloud (token, a separate management port with a network policy, or no scraping)? Needs the person with cluster access; this change only delivers the admin-protected endpoint.
3. Should `/q/health/group/dependencies` stay admin-only, or be anonymous like liveness and readiness (convenient for a smoke check script, reveals which dependency is down)?
4. Should `OpenSearchReadinessCheck` additionally fail readiness when OpenSearch is unreachable at run time (stricter, but a transient outage then removes all pods)?
5. Is a client-supplied `X-Request-Id` acceptable at all, or should the server always generate it (client ids make end-to-end correlation with the iOS app possible but are untrusted input)?
