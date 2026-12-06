## 0. Preconditions

- [x] 0.1 Confirm nothing else already provides this: `git grep -n -i "micrometer\|X-Request-Id\|HealthGroup" backend/indooro_server/src backend/indooro_server/pom.xml` is empty and `ls openspec/changes | grep -i observ` shows only this change. If `unify-api-error-model` (EP-50) is merged, read how it builds `correlationId` and adapt group 4 (not its envelope).
- [x] 0.2 Record the starting state: `cd backend/indooro_server && ./mvnw -B test` passes (note the number of tests in the PR description).
- [x] 0.3 Create branch `eng/add-backend-observability` from `eng/integration`; commit small, push often. Do not touch `k8s/**`, `docker-compose.yml`, `DEPLOYMENT.md`, `.github/**`.

## 1. Dependencies and feasibility checks (before building on them)

- [x] 1.1 Add `io.quarkus:quarkus-micrometer-registry-prometheus` and `io.quarkus:quarkus-logging-json` to `backend/indooro_server/pom.xml` (no `<version>`, managed by `quarkus-bom` 3.6.0; both Apache-2.0).
- [x] 1.2 Add `quarkus.datasource.metrics.enabled=true` (verify the exact key in the Quarkus 3.6 datasource and micrometer guides; use the documented key if it differs) and write `MetricsEndpointTest` first with a failing assertion that `/q/metrics` (as `@TestSecurity(user="ops", roles="admin")`) contains `http_server_requests_seconds_count` and `jvm_memory_used_bytes`.
- [x] 1.3 Add to `application.properties`: `quarkus.log.console.json=${LOG_JSON:false}`, `%test.quarkus.log.console.json=false`, and the console format with `[%X{requestId}]` (design decision 3). Write a throwaway check that a `@QuarkusTest` with `quarkus.log.console.json=true` starts; if the property is build-time in 3.6.0, stop and report it as a design correction instead of switching to a build profile.
- [x] 1.4 Write `RequestContextFilterTest` skeleton with the test-only resource `RequestIdProbeResource` (`src/test/java/at/htl/resource/`, `@PermitAll`, `@GET /api/test-request-id/mdc` returning `org.jboss.logging.MDC.get("requestId")`, plus a `@Blocking` variant) to decide the MDC question of design decision 1 by test.
- [x] 1.5 Run `./mvnw -B test`; fix start-up or `OpenApiExportTest` fallout caused by the new extensions (see design Risks). No other change in this group.

## 2. Request id and access log (tests first)

- [x] 2.1 `RequestIdsTest`: `resolve` accepts `demo-12345678`, `A.b_c-1234`, rejects `short`, 65 characters, a space, `\r\n`, empty, null (generated UUID in all rejected cases). Then add `at/htl/config/RequestIds.java` (`resolve(String)`, `current()` from the MDC).
- [x] 2.2 `PathTemplatesTest`: the three path scenarios of the spec plus trailing slash, root path, `/api/v1/...`, a segment like `42abc` (kept). Then add `at/htl/config/PathTemplates.java`.
- [x] 2.3 Add `at/htl/config/RequestContextFilter.java` (`@ApplicationScoped`, `void register(@Observes Filters filters)` at priority 3100, header, MDC, `addBodyEndHandler` access line on logger `indooro.access`, DEBUG for `/q/health` and `/q/metrics`). Make 1.4 and the `RequestContextFilterTest` scenarios green: echoed id, generated id, unsafe ids, 401/403 and 404 carry the header, access line fields via a captured `java.util.logging.Handler` on `indooro.access`, no query or client address in the line, health quiet at INFO.
- [x] 2.4 Add `x-request-id` to `quarkus.http.cors.headers` and `X-Request-Id` to `quarkus.http.cors.exposed-headers`; extend `CorsPolicyTest` with one assertion for each.
- [x] 2.5 JSON scenario: `RequestContextJsonLogTest` with a `QuarkusTestProfile` setting `quarkus.log.file.enable=true`, `quarkus.log.file.path=target/observability-json.log`, `quarkus.log.file.json=true`; parse the line for `indooro.access` and assert `mdc.requestId`. If the file handler cannot be captured reliably, replace by a unit test that formats a `LogRecord` with the Quarkus JSON formatter and note this in the PR.

## 3. Metrics

- [x] 3.1 Add `at/htl/config/MetricsConfig.java` with the constants (meter names, tag keys, allowed tag values) and make `MetricsEndpointTest` of 1.2 green; add the permission block of design decision 4 (`quarkus.http.auth.policy.ops.roles-allowed=admin`, `quarkus.http.auth.permission.ops.paths=/q/metrics,/q/metrics/*,/q/health/group/*`, `policy=ops`). Tests: anonymous 401 or 403 (record which), admin 200, `/q/health/live` and `/q/health/ready` still anonymous.
- [x] 3.2 Extend `MobileRateLimitFilterTest` (plain JUnit with `SimpleMeterRegistry`; add package-private `@Inject MeterRegistry meterRegistry` to `MobileRateLimitFilter`) for the 429 counter scenario; then count in the 429 branch of `filter`.
- [x] 3.3 Extend `OpenAiRankingClientTest` (it builds the client with `new OpenAiRankingClient()`, set `client.meterRegistry = new SimpleMeterRegistry()` in `setUp`; do the same wherever the grep of 0.1 finds another `new OpenAiRankingClient`) for the four outcomes using `OpenAiStubServer` (200, 500, closed port); then add the counter calls in `post` and `postFallback`. The log lines in `OpenAiRankingClient` stay as they are.
- [x] 3.4 Verify `git grep -n "Counter\|meterRegistry" backend/indooro_server/src/main` shows no tag value taken from request data (only the constants of `MetricsConfig`).

## 4. Error correlation

- [x] 4.1 Extend `ErrorPolicyResourceTest`: with header `X-Request-Id: demo-12345678` the 500 body `correlationId` and the argument handed to `ErrorLogService.record` equal it; without the header they stay UUIDs (existing assertions). Extend `ApiThrowableUniqueViolationTest` or add a unit test for the call without request context.
- [x] 4.2 In `ApiThrowableExceptionMapper.toResponse` and `ApiWebApplicationExceptionMapper.toResponse` replace `UUID.randomUUID().toString()` by `RequestIds.current().orElseGet(() -> UUID.randomUUID().toString())`. Nothing else in these files changes.

## 5. Dependency health group

- [x] 5.1 `DependencyProbeCacheTest` (fake clock): TTL 5 s, single flight under concurrent callers, 2 s deadline per probe, stale value on executor saturation. Then add `at/htl/config/health/DependencyProbe.java` (`name()`, `check()` returning `Result(boolean up, long latencyMs, String detail)`), `DependencyProbeCache.java` (bounded executor of 3 daemon threads, `Clock` injectable).
- [x] 5.2 `KeycloakProbeTest` with a `com.sun.net.httpserver.HttpServer` stub (pattern of `OpenAiStubServer`): 200 gives up/`ok`, 500 gives down/`http_status`, delay 5 s gives down/`timeout` within 2.5 s, closed port gives `unreachable`, `quarkus.oidc.enabled=false` gives `disabled`. Then `KeycloakProbe.java` (`java.net.http.HttpClient`, URL from `quarkus.oidc.auth-server-url`).
- [x] 5.3 `OpenSearchProbeTest` and `PostgresProbeTest` with Mockito (`OpenSearchClient.ping()` true, false, throws; `AgroalDataSource` connection valid, invalid, throws). Then `OpenSearchProbe.java` and `PostgresProbe.java`.
- [x] 5.4 `DependencyHealthCheckTest`: the seven group scenarios of the spec (all up, one down, data contains only the allowed keys and detail codes, no secret or host in the serialised response, OpenAI `configured`/`not-configured`, disabled Keycloak does not make the group DOWN). Then `DependencyHealthCheck.java` (`@HealthGroup("dependencies")`, `@ApplicationScoped`) and the gauge registration in `MetricsConfig` or a `@Observes StartupEvent` bean reading the cache without starting probes.
- [x] 5.5 Extend `HealthEndpointTest`: `/q/health/live` and `/q/health/ready` bodies contain no check named `dependencies`; `/q/health/group/dependencies` anonymous is rejected, as admin it answers (503 in the test profile because no OpenSearch or PostgreSQL runs, record which probes are down) with the allowed keys only. Also assert what `GET /q/health` contains. If it lists the group check, add `/q/health` to the `ops` permission paths and note it in the PR (design risk 4).

## 6. Documentation

- [x] 6.1 Add the section "Observability (local)" to `backend/indooro_server/README.md` as in design decision 7; every command must work against `./mvnw quarkus:dev` and the local Keycloak of `docker-compose.yml` (read-only use of the compose file, no edit). Mark the metrics and group access as admin-only.
- [x] 6.2 Update `openspec/specs` only through the archive step of this change (no manual spec edit); do not edit `openspec/specs/shared-api/openapi.yaml`.

## 7. Verification

- [x] 7.1 `cd backend/indooro_server && ./mvnw -B verify` passes (needs no OpenSearch container for the new tests; integration tests that already need one run as in CI with `STORE_ISOLATION_OPENSEARCH_PORT`).
- [x] 7.2 `git diff --stat origin/eng/integration -- k8s docker-compose.yml DEPLOYMENT.md .github openspec/specs api` is empty.
- [x] 7.3 `git grep -n "X-Forwarded-For\|remoteAddress\|getQuery\|rawQuery" backend/indooro_server/src/main/java/at/htl/config/RequestContextFilter.java` is empty (privacy rule of the spec).
- [ ] 7.4 Manual local check (`(Lokal: Docker)` for the compose Keycloak): start the backend, `curl -i` shows `X-Request-Id`, the console line carries the id, `LOG_JSON=true` prints JSON with `mdc.requestId`, `/q/metrics` with an admin token lists the three custom meters after provoking a 429.
- [x] 7.5 `npx -y @fission-ai/openspec@1.3.1 validate add-backend-observability --strict` and `validate --all --strict`; tick finished tasks; write the PR status note (what was verified, answers found for design decisions 1 and 3, open questions 1 to 5 unchanged).
