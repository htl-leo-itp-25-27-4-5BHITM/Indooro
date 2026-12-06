# indooro_server

This project uses Quarkus, the Supersonic Subatomic Java Framework.

If you want to learn more about Quarkus, please visit its website: <https://quarkus.io/>.

## Running the application in dev mode

You can run your application in dev mode that enables live coding using:

```shell script
./mvnw quarkus:dev
```

> **_NOTE:_**  Quarkus now ships with a Dev UI, which is available in dev mode only at <http://localhost:8080/q/dev/>.

## Backend Java coverage

The backend uses JaCoCo to generate report-only Java coverage for Maven test runs. From this directory, run:

```shell script
./mvnw test
```

If the wrapper is not executable on your local checkout, use `sh ./mvnw test`.

The generated reports are:

- HTML: `target/site/jacoco/index.html`
- XML: `target/site/jacoco/jacoco.xml`

The first coverage integration is intentionally non-blocking. It uses Quarkus JaCoCo support for `@QuarkusTest` tests and the JaCoCo Maven agent for regular unit tests. It does not enforce coverage thresholds and does not fail the build because a percentage is below a target. Test failures still fail the Maven run.

JaCoCo measures Java bytecode executed by the backend Maven tests. For Indooro, coverage review should focus on behavior-heavy packages such as:

- `at.htl.resource`
- `at.htl.resource.mobile`
- `at.htl.resource.admin`
- `at.htl.admin.service`
- `at.htl.service`
- repositories or utilities that contain custom query, transformation, or validation logic

The report excludes low-signal Java artifacts that would otherwise distort the first baseline:

- pure DTO/record containers under `at.htl.DTO` and `at.htl.admin.dto`
- JPA/entity classes under `at.htl.admin.entity`
- simple model classes under `at.htl.model`
- simple config classes under `at.htl.config`
- the Quarkus template `ExampleResource`

Repositories are not excluded as a package because some of them contain custom query methods that are useful to keep visible.

JaCoCo does not measure Swift, Admin JavaScript, Playwright tests, httpYac/manual API checks, Flyway SQL migrations, static resources, Docker/Kubernetes manifests, or deployed production usage. It also does not prove test quality, functional correctness, dead-code status, mutation resistance, or OpenSpec requirement coverage.

Future threshold enforcement should be handled as a separate OpenSpec change after reviewing the generated Indooro baseline. A conservative follow-up can start with low bundle/package thresholds and only later raise expectations for critical services such as recipe, upsell, product/search, and admin access boundary code.

## Property tests

The input-facing rule units (`LayoutDocumentValidator`, `LayoutReachabilityAnalyzer`, `PdfImportService.parseExtractedText`/`importFromPdf`) have property tests with [jqwik](https://jqwik.net/) (test scope only, version in the `jqwik.version` property of `pom.xml`). They are plain unit tests: no application start, no PostgreSQL, no OpenSearch. The classes are `*PropertyTest`:

```shell script
./mvnw -B test -Dtest='*PropertyTest'
```

Settings live in `src/test/resources/junit-platform.properties` (jqwik 1.6 and later no longer read `jqwik.properties`): 200 tries per property by default, failures only in the report, and the database of failed seeds in `target/jqwik-database` (it is removed by `mvn clean`; CI starts without it). A property with heavier work sets its own `@Property(tries = N)`.

CI runs with the random default seed on purpose, so every run explores new inputs. A failing property prints the jqwik report with the shrunk counterexample and a `seed`. Replay it locally with `@Property(seed = "<seed>")` on the failing method (remove the attribute afterwards) or just rerun the class: jqwik tries the previously failed sample first as long as `target/jqwik-database` exists.

Rule for a counterexample that shows a real defect: add a plain example test with the shrunk input to the example class of the unit (`LayoutDocumentValidatorTest`, `LayoutReachabilityAnalyzerTest`, `PdfImportServiceBoundsTest`), because a property alone may not hit the case again; quote the seed in the commit message; fix the defect in its own commit, or list it in the PR under "Found, not fixed" when the fix belongs to another change. Never weaken a property to make it pass without saying why in the commit message.

## Observability (local)

All commands run against `./mvnw quarkus:dev` and, for the admin-only parts, the local Keycloak of `docker-compose.yml`.

**Request id.** Every response carries `X-Request-Id`. A client value is used only if it matches `[A-Za-z0-9._-]{8,64}`, otherwise the server generates a UUID.

```shell script
curl -i localhost:8080/api/stores -H 'X-Request-Id: demo-12345678'
```

The id appears in the console line (`[demo-12345678]`), in the access line of the logger `indooro.access`
(`method=GET path=/api/stores status=401 durationMs=3`; ids in the path are replaced by `{id}`; no query string,
client address or user name is logged) and, after a 5xx, as `correlationId` in the response body and in the
`error_logs` page of the admin UI. Probe traffic (`/q/health`, `/q/metrics`) is logged at DEBUG.

**JSON logs.** Off by default. `LOG_JSON=true ./mvnw quarkus:dev` prints one JSON object per line; the id is the field `mdc.requestId`.

**Metrics (admin only).** `GET /q/metrics` needs the role `admin`. The admin web client of the local realm has
direct grants disabled, so there is no password-grant token: log in at `http://localhost:8080/admin` in a browser
and pass that session (the `q_session*` cookies) to curl, or use a token from your own Keycloak client that has the
`admin` role.

```shell script
curl -H "Authorization: Bearer $TOKEN" localhost:8080/q/metrics | grep indooro_
```

Custom meters (fixed low-cardinality tags): `indooro_ratelimit_rejected_total{group}`,
`indooro_openai_ranking_total{outcome}`, `indooro_dependency_up{dependency}` (NaN until the dependency group was
called once; a scrape never starts a probe). HTTP, JVM and datasource pool meters are the Quarkus defaults.

**Dependency health (admin only).** `GET /q/health/group/dependencies` checks PostgreSQL, OpenSearch and the Keycloak
discovery document (2 s deadline, results cached for 5 s) and reports OpenAI only as `configured` or `not-configured`.
It answers 503 when a dependency is down; `/q/health/live` and `/q/health/ready` are not affected and stay anonymous.

## Packaging and running the application

The application can be packaged using:

```shell script
./mvnw package
```

It produces the `quarkus-run.jar` file in the `target/quarkus-app/` directory.
Be aware that it’s not an _über-jar_ as the dependencies are copied into the `target/quarkus-app/lib/` directory.

The application is now runnable using `java -jar target/quarkus-app/quarkus-run.jar`.

If you want to build an _über-jar_, execute the following command:

```shell script
./mvnw package -Dquarkus.package.jar.type=uber-jar
```

The application, packaged as an _über-jar_, is now runnable using `java -jar target/*-runner.jar`.

## Creating a native executable

You can create a native executable using:

```shell script
./mvnw package -Dnative
```

Or, if you don't have GraalVM installed, you can run the native executable build in a container using:

```shell script
./mvnw package -Dnative -Dquarkus.native.container-build=true
```

You can then execute your native executable with: `./target/indooro_server-1.0-SNAPSHOT-runner`

If you want to learn more about building native executables, please consult <https://quarkus.io/guides/maven-tooling>.

## Provided Code

### REST

Easily start your REST Web Services

[Related guide section...](https://quarkus.io/guides/getting-started-reactive#reactive-jax-rs-resources)
