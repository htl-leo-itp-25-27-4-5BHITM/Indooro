# Indooro Admin UI source workspace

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
