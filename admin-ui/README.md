# Indooro Admin UI source workspace

> **2026-12-12:** all routes are cut over to this app (`/admin/next/`); statements below that no route is cut over are out of date. Current guide: `docs/agents/admin-ui.md`.

This is the source for the staged React/Vite/TypeScript Admin Platform rebuild. The candidate is packaged at `/admin/next/` inside Quarkus static resources and does not replace any current `/admin/*` route. Route cutover remains a separate OpenSpec task.

Use the pinned Node 22.23.3 runtime (or a compatible Node 24 release) and run:

```bash
cd admin-ui
npm ci
npm run typecheck
npm run lint
npm test
npm run build
npm run package:candidate
npm run verify:candidate
npm run test:browser
```

`dist/` stays local to this workspace. `package:candidate` copies the build only to Quarkus resources at `admin/next/`, including static entries for the implemented nested candidate routes. The command never replaces the current `/admin/` pages. `test:browser` uses a file-only static server to verify direct navigation and refresh; Quarkus packaging and OIDC behavior still require a running-stack check before OpenSpec task 2.2 can be closed.

Accessibility specs match `tests/browser/a11y*.spec.ts` and run in the `a11y` project only (`a11y.spec.ts`: axe on every route, `a11y-states.spec.ts`: failure states, WCAG 2.2 target size, 320 px reflow, page titles). `tests/browser/a11y-known.json` lists accepted axe findings as `{route, state, rule, reason, since}`. A finding that is not listed fails the run, and so does a listed finding that no longer occurs: remove it from the file, so the list only shrinks.

With the dedicated local stack running, `npm run test:live` verifies real Keycloak login for all three staff roles, region/store scope denial, Store Editor draft and publish behavior, anonymous mobile current-layout reads, concurrent version saves, and the one-active-version database invariant. It creates disposable local records and updates the demo users' local scope assignments. See [live stack setup](../docs/admin-rebuild/LIVE_STACK.md).

The API client is in `src/api/client.ts`; it accepts only same-origin `/api/*` paths and sends session cookies with `credentials: "same-origin"`.

The candidate loads `/api/admin/me` and provides a scoped dashboard; region, store, beacon, product, category, and recipe workflows; diagnostics for admins; and a store layout editor with draft save, version history, and explicit activation. These pages are staged under `/admin/next/`. Browser tests mock API responses; `test:live` exercises the core workflow against PostgreSQL, OpenSearch, Keycloak, and Quarkus. No existing route is cut over until its OpenSpec parity gate passes.

## Floor-plan import (editor)

"Grundriss importieren" reads an SVG in the browser (own tokenizer in `src/editor/floorplanXml.ts`, no DOM parser, no network, no entity resolution) and turns rectangles and closed shapes into reviewable proposals. Nothing is uploaded; a saved import is always a draft (`importSource` on the save request). Limits, enforced while tokenizing (constants in `floorplanXml.ts`):

| Limit | Value |
| --- | --- |
| File size | 5 MiB (UTF-8 only; UTF-16 rejected) |
| Elements | 50 000 |
| Nesting depth | 32 |
| Attribute value | 1 MiB |
| Path commands in total | 200 000 (only `M m L l H h V v Z z`) |
| Candidate shapes | 20 000 |
| Time | 10 s, enforced by terminating the worker |
| Plan size after scaling | 5 to 1000 m per edge (warning above 200 m) |
| Calibration distance | 0.5 to 500 m |
| Repeat-along-line | 0.3 to 10 m module, 0.3 to 3 m depth, 0 to 2 m gap, 1 to 200 modules |

Rejected: `<!DOCTYPE`, `<!ENTITY`, entity references other than the five predefined ones and numeric references, `<script`, `<foreignObject`, unbalanced tags. Skipped and listed with a count: other elements, curves, `<use>`, skew transforms. Fixtures: `src/editor/fixtures/plans/` (see its README); `node scripts/generate-plan-fixtures.mjs <layout.json> <out.svg>` writes a plan from a layout.

## End-to-end tests

`npm run test:e2e` drives the packaged `/admin/next/` bundle in Chromium against the unmodified Quarkus backend with a real PostgreSQL database. No `/api/` request is mocked. This differs from `test:browser` (mocked API responses, `tests/browser`) and from `test:live` (real Keycloak and the whole local stack). Instead of Keycloak, a small mock identity provider (`tests/e2e/support/mock-idp.mjs`) signs short-lived tokens for the three seeded demo subjects (admin, region manager, store manager); the backend is started with `quarkus.flyway.placeholders.demoAccess=true` so the demo assignments exist.

Flows (`tests/e2e/`): store setup with checklist and role restriction, layout edit with draft save and publish, catalogue CSV import (preview and apply), store release and withdrawal including the anonymous mobile store list. Each flow asserts the visible result and reads the stored result back through the API.

Prerequisites:

1. PostgreSQL 16 on a throwaway database, for example `docker run --rm -p 127.0.0.1:5433:5432 -e POSTGRES_DB=indooro -e POSTGRES_USER=indooro -e POSTGRES_PASSWORD=e2e-only postgres:16`.
2. OpenSearch 2.9 for the catalogue import (service `opensearch` of `docker-compose.yml`), together with `E2E_WITH_OPENSEARCH=true`.
3. The backend jar: `cd ../backend/indooro_server && mvn -B package -DskipTests` after `npm run package:candidate` (the bundle is packaged into the jar).

Environment variables: `E2E_DB_HOST` (required; only `127.0.0.1` and `localhost` are accepted unless listed in `E2E_ALLOWED_DB_HOSTS`), `E2E_DB_PORT` (5432), `E2E_DB_NAME` (indooro), `E2E_DB_USER` (indooro), `E2E_DB_PASSWORD` (e2e-only), `E2E_BACKEND_PORT` (8089), `E2E_IDP_PORT` (4191), `E2E_OPENSEARCH_HOST` and `E2E_OPENSEARCH_PORT` (127.0.0.1, 9200), `E2E_WITH_OPENSEARCH` (false), `E2E_BACKEND_JAR` (path of the runner jar), `E2E_RUN_ID` (suffix of all created codes, so runs can share one database), `E2E_CHROMIUM_PATH` (use a preinstalled Chromium).

```bash
E2E_DB_HOST=127.0.0.1 E2E_DB_PORT=5433 E2E_WITH_OPENSEARCH=true npm run test:e2e
npm run test:e2e:unit   # mock provider and guard, no database needed
```

The suite creates its own regions and stores and re-points the demo store manager to a store of the run; never run it against a database with real data. The CI job is `.github/workflows/admin-e2e.yaml`.
