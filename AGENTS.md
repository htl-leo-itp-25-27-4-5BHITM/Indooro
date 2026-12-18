# Indooro — entry point for coding agents

Indooro helps supermarket customers find a product inside one store: search, map, route. School project (HTL Leonding), heading for a first pilot store. Monorepo.

Read this file, then start with the one page from the router below that matches your task; open `TESTING.md` or a second page only when that page sends you there. Do not scan the repository to orient yourself.

## Components

| Component | Path | Stack | Agent page |
|---|---|---|---|
| Backend | `backend/indooro_server` | Quarkus 3, Java 17, PostgreSQL + Flyway, OpenSearch, Keycloak | `docs/agents/backend.md` |
| Admin UI (live) | `admin-ui` | React 19, TypeScript, Vite; served at `/admin/next/` | `docs/agents/admin-ui.md` |
| iOS app | `swift/indooro-EinkaeuferFinal` | Swift 6, SwiftUI, local package `IndooroKit` | `docs/agents/ios-app.md` |
| Positioning and routing core | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` | SwiftPM | `docs/agents/ios-positioning.md` |
| MCP adapter (proof of concept, local only) | `mcp/indooro-mcp` | Quarkus 3, Java 17, quarkus-mcp-server, stdio | `docs/agents/tools.md` section 10 |
| Labs, simulation, field scripts | `tools`, `scripts`, `spatial`, `channel`, `recording` | TypeScript, Python | `docs/agents/tools.md` |
| CI, local stack, deployment | `.github/workflows`, `k8s`, `scripts/dev` | GitHub Actions, Docker, Kubernetes | `docs/agents/infra.md` |

## Router: what to read for a task

| Task | Read |
|---|---|
| Anything in one component | its agent page above (layout, entry points, recipes, traps, tests) |
| "Does feature X exist / work?" | `docs/agents/STATE.md` |
| Known defects, priorities, what not to build | `docs/agents/KNOWN-ISSUES.md` |
| Where the specification of X is; how OpenSpec is used here; which documents are history | `docs/agents/SPECS.md` |
| Which tests to run for a change | `docs/agents/TESTING.md` |
| Requirements the code does not meet | `docs/agents/generated/spec-status.md` |
| Open and unverified tasks | `docs/agents/generated/open-tasks.md` |
| Functional picture in German, with state per requirement | `docs/specs/FSD.md` |

## Rules

1. Truth order: code, then `openspec/specs/` (read the status notes), then `docs/specs/FSD.md`, then `docs/agents/`. Every other document is a dated snapshot; never take a current fact from it without checking the code.
2. A ticked task, a merged change or a green test run is not proof that a user can reach a feature. Check that code is called from an entry point before you call something done. Several merged library features are not wired into the iOS app; see `docs/agents/STATE.md`.
3. Behaviour changes go through an OpenSpec change (`openspec/changes/<id>`: proposal, specs, design, tasks). Workflow and conventions: `docs/agents/SPECS.md`. Validate with `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
4. Never weaken or delete a requirement because the code does not meet it. Add a status note instead (format in `docs/agents/SPECS.md`).
5. No accuracy claims. No real beacon measurement exists; every positioning number in this repository is simulated or from an external dataset.
6. Work on a branch, open a pull request, never push to `main`. Never touch the live cluster, never commit secrets.
7. Do not extend legacy code: `app`, `swift/indooro-`, `swift/indooroApp`, `Beacons`, the static admin under `backend/indooro_server/src/main/resources/META-INF/resources/admin`.
8. Stay in scope. Do not start parked changes, new estimators, analytics or new tooling unless the task says so; reasons are in `docs/agents/KNOWN-ISSUES.md`.
9. Languages: user-facing text in the apps is German. Specs, code identifiers and agent pages are English. The FSD is German.

## Keeping this knowledge base true

- A pull request that moves, renames, adds or removes an entry point, route, module, migration, workflow or test command updates the matching page under `docs/agents/` in the same pull request.
- A pull request that changes whether a feature is reachable or proven updates `docs/agents/STATE.md`; one that fixes or finds a defect updates `docs/agents/KNOWN-ISSUES.md`.
- After editing any `tasks.md` or any status note in a spec, run `node scripts/docs/gen-agent-kb.mjs` and commit the result.
- CI (`.github/workflows/docs-check.yaml`) fails when a page under `docs/agents/` names a path that does not exist, or when the generated pages are out of date. Write paths in backticks, relative to the repository root, and name symbols instead of line numbers.
- Each page states the commit it was verified against. If you find a wrong statement, fix it; do not work around it.
- Documentation lives under `docs/` (map and rules: `docs/README.md`) or next to its component. Do not create new top-level documentation folders; move unmaintained documents to `docs/archive/`.
