# 04 Tests, CI and OpenSpec conventions

Read-only inventory of the Indooro monorepo, verified against `origin/main` (`61a3ab4d`, 2026-12-05) in worktree `docs/engineering-program`. Sources: `.github/workflows/*.yaml`, `package.json` files, `backend/indooro_server/pom.xml`, `application.properties`, `Package.swift` files, `openspec/`. No test suite was run; the only command executed is `openspec validate --all --strict`.

Legend: **[CI]** verified from CI config. **[code]** verified from repository files. **[assumed]** not verified by running it.

---

## 1. CI workflows

Six workflows. Only `ci.yaml` runs on PRs to `main`; PRs to the integration branch `pilot/first-store` run only `ios.yaml`, `beacon-lab.yaml` and `field-tools.yaml` (`ci.yaml` triggers only on `main`/`master`).

| Workflow | Triggers | Path filter | Runner | Jobs and exact commands | macOS | Services / containers | Versions |
|---|---|---|---|---|---|---|---|
| `ci.yaml` ("Build and Push Backend") | push `main`/`master`; PR to `main`/`master` (types opened, synchronize, reopened, ready_for_review) | push: backend, admin-ui, pilot-showcase, design-tokens, web-quality, openspec, api, api-tests, scripts/contract, redocly.yaml, package.json. PR: none on the workflow level, per-job via `dorny/paths-filter` (`changes` job) | ubuntu-latest, ubuntu-24.04 (browser jobs) | `changes`: dorny/paths-filter. `contract`: `npm run contract:lint`, `contract:test`, `node --test design-tokens/build.test.mjs`, `design-tokens/build.mjs --check`, `contract:types:check`, `contract:mobile:check`, `contract:parity`, oasdiff breaking check (PR only, `docker run tufin/oasdiff@sha256:…`), `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`. `backend-test`: admin-ui `npm test`, `npm run package:candidate`, `check:bundle`; pilot-showcase `npm test`, `npm run package:backend`, `check:bundle`; `mvn -B verify` in `backend/indooro_server`; `python3 -I -m unittest discover scripts/ops`. `admin-ui-browser`: `npm run lint`, `typecheck`, `npm run test:browser`, `check:bundle`, `npm run test:visual -- --update-snapshots=none`. `pilot-showcase-browser`: `npm run build`, `check:bundle`, `npm run test:e2e`, `npm run test:visual -- --workers=1`. `web-quality`: `npm run test:a11y`, `npm run test:visual -- --update-snapshots=none`. `build-and-push` (push only for image): `mvn -B -U package -DskipTests` with retry, docker build-push to ghcr.io. | No | `opensearchproject/opensearch:2.9.0` service container (port 9200, single-node, security off) for `backend-test` only. No Postgres service. Docker used by the oasdiff step on the runner daemon and by the image build. | Node 22.23.3 (`admin-ui/.nvmrc`, also used by contract, web-quality and build jobs); Java 21 Temurin (pom compiles `release 17`); Python: `python3` default on runner; Playwright Chromium via `npx playwright install --with-deps` |
| `beacon-lab.yaml` ("Positioning Lab") | PR to `main`, `master`, `pilot/first-store`; push `main`, `master` | `tools/beacon-lab/**`, the workflow file | ubuntu-latest (`test`), ubuntu-24.04 (`e2e`, pinned: Playwright 1.60 cannot install Chromium on ubuntu 26.04) | `test`: `npm ci`, `npm run typecheck`, `npm test` (vitest), `npm run build`. `e2e`: `npx playwright install --with-deps chromium`, `npx playwright test` (CI=true); uploads report on failure. | No | None | Node from `admin-ui/.nvmrc` (22.23.3); beacon-lab has no own `.nvmrc` |
| `field-tools.yaml` ("Field tools") | push `main`/`master`; PR (any branch) | `scripts/field/**`, workflow file | ubuntu-latest | `unittest`: `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` | No (Swift steps stubbed by `scripts/field/stub_swift.py`) | None | Python 3.12 |
| `ios.yaml` ("iOS Tests") | PR to `pilot/first-store`, `main`; types incl. ready_for_review | `swift/indooro-EinkaeuferFinal/**`, `scripts/dev/mock_mobile_api.py`, `api/openapi/**`, `scripts/export-mobile-openapi.mjs`, `openspec/specs/shared-api/**`, `design-tokens/**`, workflow | `mobile-contract`: ubuntu-latest. `swift-tests`: macos-latest (skipped on draft PRs) | `mobile-contract`: `npm ci`, `npm run contract:mobile:check`. `swift-tests`: `swift test` (root package `swift/indooro-EinkaeuferFinal`), `swift test` (`Packages/IndooroKit`), `xcodebuild build` Debug and "MCindooroApp (Release)" generic iOS (unsigned), starts `scripts/dev/mock_mobile_api.py 18090` with `MOCK_DATASET=ui-test-store`, `xcodebuild test -scheme MCindooroApp -skip-testing:MCindooroAppUITests/AccessibilityAuditUITests` (one retry on simulator boot error). | Yes (swift-tests) | Local mock API on 127.0.0.1:18090 (python, not a container) | Node from `admin-ui/.nvmrc`; Swift: root `swift-tools-version 5.10`, IndooroKit `6.0`; iOS simulator: first available iPhone on runner; app targets iOS 18.5 (FACTS) |
| `ios-a11y-audit.yaml` ("iOS Accessibility Audit") | schedule `30 2 * * *` (nightly UTC); `workflow_dispatch` (ref input, default main) | none | macos-latest, 90 min | Resolves an iPhone simulator, starts the mock API, `xcodebuild test -only-testing:MCindooroAppUITests/AccessibilityAuditUITests` with xcresult; summarizes into step summary; uploads xcresult for 14 days. Not PR-gated by design. | Yes | Local mock API on 18090 | Xcode default on runner |
| `visual-baselines.yaml` ("Visual baselines") | `workflow_dispatch` only (inputs: ref, project in admin-ui, pilot-showcase, web-quality, all) | none | ubuntu-24.04 (matrix), 20 min | `npm ci`, `npx playwright install --with-deps chromium`, optional `npm run build` (pilot-showcase), `npm run test:visual -- --update-snapshots=all --workers=1`, copies PNGs and uploads artifact. Used to regenerate Linux baselines. | No | None | Node per project `.nvmrc` |

Notes:
- `ci.yaml` `backend-test` runs all admin-ui and pilot-showcase unit tests before `mvn verify`, so the Java job depends on the Node-built bundle (`ShowcaseStaticResourceTest` uses `assumeTrue(bundlePresent())`).
- `ci.yaml` `changes` job: on PRs only `dorny/paths-filter` decides `backend`, `admin-ui`, `pilot-showcase`, `web-quality` jobs. Draft PRs skip all heavy jobs except `contract`.
- Concurrency: PR runs cancel in progress; push to main runs do not.

---

## 2. Test inventory and local commands

Counts: file counts exact; case counts are grep approximations (`@Test`, `@ParameterizedTest`, `it(`/`test(`, `func test*`). Swift tests are XCTest only (zero `@Test` macros).

| Component | Test files | Approx. cases | Local command | Source |
|---|---|---|---|---|
| Backend (`backend/indooro_server/src/test`) | 109 .java (41 with `@QuarkusTest`; 2 `*IT.java`; helpers `OpenAiStubServer`, `ErrorPolicyProbeResource`) | 768 `@Test`/`@ParameterizedTest` annotations | `cd backend/indooro_server && ./mvnw -B verify` (CI: same, with `STORE_ISOLATION_OPENSEARCH_PORT=9200`). Single class: `./mvnw -B test -Dtest=StoreIsolationOpenSearchIntegrationTest` | pom.xml, ci.yaml [CI][code] |
| admin-ui unit | 29 (`src/**/*.test.ts(x)`) | 260 `it`/`test` calls | `cd admin-ui && npm test` (`node --import tsx --test src/api/*.test.ts src/*.test.ts src/editor/*.test.ts`) | admin-ui/package.json [code] |
| admin-ui Playwright (browser + visual) | 37 spec files (35 functional/a11y in `tests/browser/`, 2 in `tests/browser/visual/`) | 238 `test(` calls | `cd admin-ui && npm run test:browser` (pretest builds candidate); visual: `npm run test:visual` | [code][CI] |
| Legacy admin Node tests (root package `admin:test`) | `backend/indooro_server/src/test/js/*.test.mjs` (several files) | not counted | `npm run admin:test` (root) | root package.json [code] |
| pilot-showcase unit (vitest) | 18 `*.test.ts` in `src/` | part of 232 combined | `cd pilot-showcase && npm test` | [code] |
| pilot-showcase Playwright | 14 spec files (`tests/e2e/*`, `tests/a11y`, `tests/e2e/visual`) | part of 232 combined | `npm run test:e2e` (desktop, mobile, a11y); `npm run test:visual` | [code] |
| tools/beacon-lab (vitest) | 48 `*.test.ts(x)` in `src/` | part of 567 combined | `cd tools/beacon-lab && npm test`, `npm run typecheck` | [code] |
| tools/beacon-lab Playwright | 7 spec files (`e2e/`, desktop + Pixel 7 mobile project) | part of 567 combined | `npm run test:e2e` (starts `npm run build && npm run preview`) | [code] |
| web-quality | 1 (`tests/pages.spec.mjs`) | 3 `test(` | `cd web-quality && npm run test:a11y`; `npm run test:visual` | [code] |
| Swift `IndooroKit` (`Packages/IndooroKit/Tests`, 6 targets: Models, Navigation, Networking, Persistence, Positioning, Upsell) | 56 .swift | 402 `func test*` | `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` [CI] | [CI] |
| Swift root package `swift/indooro-EinkaeuferFinal/Tests` (IndooroNavigationCoreTests, IndooroPilotSupportTests, IndooroPositioningCompareTests) | 20 .swift (incl. helpers) | 144 `func test*` | `cd swift/indooro-EinkaeuferFinal && swift test` [CI] | [CI] |
| App unit tests `MCindooroAppTests` | 13 files | 87 `func test*` | `xcodebuild test -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=<iPhone>' -skip-testing:MCindooroAppUITests/AccessibilityAuditUITests CODE_SIGNING_ALLOWED=NO -skipPackagePluginValidation`; local helper per STATUS: `sh scripts/ios/run-ui-tests.sh` | [CI] ios.yaml, STATUS |
| XCUITests `MCindooroAppUITests` (incl. `AccessibilityAuditUITests`, 13 files) | 13 files, 1 of which is audit | 36 `func test*` | Same scheme; needs mock: `MOCK_DATASET=ui-test-store python3 scripts/dev/mock_mobile_api.py 18090`. Audit only: `-only-testing:MCindooroAppUITests/AccessibilityAuditUITests` (ios-a11y-audit.yaml) | [CI] |
| Field scripts `scripts/field` | 12 `test_*.py` | 108 (per STATUS 2026-10-17) | `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` [CI] | [CI] |
| Ops scripts `scripts/ops/tests` | 8 `test_*.py` (package with `__init__.py`) | not counted | `python3 -I -m unittest discover scripts/ops` [CI] | [CI] |
| Pilot evaluation `scripts/pilot-eval` | 4 `test_*.py` | 128 (per STATUS) | `python3 -I -m unittest discover scripts/pilot-eval` | STATUS [code] (not in CI) |
| Pilot data `scripts/pilot-data` | 1 | 43 (per STATUS) | `python3 -I -m unittest discover scripts/pilot-data` | STATUS [code] (not in CI) |
| Beacon planner `scripts/beacon-planner` | 2 (`test_planner.py`, `test_units.py`) | 55 (per STATUS) | `python3 -I -m unittest discover -s scripts/beacon-planner -p 'test_*.py'` | STATUS [code] (not in CI) |
| Contract Node tests | `scripts/contract/*.test.mjs` (3), `api-tests/httpyac/support/contract.test.mjs` (1), `design-tokens/build.test.mjs` (1) | not counted | `npm run contract:test`; `node --test design-tokens/build.test.mjs` | [CI] |
| httpyac API tests `api-tests/httpyac` | 8 `.http` suites | n/a | `npm run api:test` (needs `api-tests/httpyac/.env` and a running backend, documented against LeoCloud); CI runs none of them | [code] README; not referenced in CI |

Notes:
- Backend `*IT.java` files (`UnderlayPostgresIT`, `StoreOnboardingFullRunIT`) are **not executed** by `mvn verify`: the pom has no failsafe plugin, and surefire's default includes do not match `*IT.java` [code]. The `*IntegrationTest` classes do match `*Test` and run.
- Backend repository tests (`admin/repository/*Test`) are plain unit tests without `@QuarkusTest` [code]. A tasks.md annotation in an active change says statement-budget checks need a real PostgreSQL, so that check is not in CI.
- `scripts/beacon-planner`, `scripts/pilot-eval`, `scripts/pilot-data` are not run in any workflow [code, grep of `.github`].

---

## 3. Cloud and Linux compatibility

Question: can the component build and test in a plain Linux container, without Docker-in-Docker?

| Component | Plain Linux container? | Needs Docker or DinD? | Verified how |
|---|---|---|---|
| Backend `mvn verify` | **Yes**, with JDK 21 and Maven | No Testcontainers (0 references in src or pom). No Quarkus Dev Services: `%test` sets an explicit `quarkus.datasource.jdbc.url` (`application.properties` line 58), which disables Dev Services. OpenSearch is supplied by a CI service container, not Docker by the test | [CI] ci.yaml runs `mvn -B verify` on ubuntu-latest with only an OpenSearch service and no Postgres. [code] pom. Standalone `mvn` test still needs the admin bundle only for `ShowcaseStaticResourceTest` (skipped otherwise) |
| Backend OpenSearch tests (`StoreIsolationOpenSearchIntegrationTest`, `ProductReindexIntegrationTest`, `ProductWriteVisibilityIntegrationTest`, `SearchQualityTest`) | Only with a reachable OpenSearch on `STORE_ISOLATION_OPENSEARCH_PORT` (default 9201) | Only if you start OpenSearch yourself | [code] `Assumptions.assumeTrue(reachable)`; the isolation test fails instead of skipping when `CI=true` [CI] |
| Admin-ui unit tests | Yes | No | [CI] ubuntu-24.04 |
| Admin-ui Playwright | Yes, with root or apt for `playwright install --with-deps` | No | [CI] `admin-ui-browser`; Linux visual baselines are generated on ubuntu-24.04 and must stay on that base |
| pilot-showcase, web-quality, beacon-lab (unit and e2e) | Yes | No | [CI] |
| Field Python tests | Yes, stdlib only, Python 3.12 | No | [CI] field-tools.yaml on ubuntu-latest |
| Ops Python tests | Yes | No | [CI] |
| pilot-eval, pilot-data, beacon-planner Python tests | Expected yes (stdlib) | No | [assumed]: not run in CI |
| Contract tooling (redocly, oasdiff) | `contract:lint`, `contract:types:check`, `contract:parity` run on Linux. oasdiff breaking check needs the Docker CLI with a daemon | Yes, for the oasdiff step only (PR-only) | [CI] ci.yaml |
| IndooroKit and root Swift packages (`swift test`) | **No.** Modules import `simd`, `CoreGraphics`, `CryptoKit`, `Combine` without guards | No Docker; needs macOS with Xcode | [CI] ios.yaml comment and runner `macos-latest` |
| App unit and UI tests (`xcodebuild test`) | **No.** Requires Xcode and an iOS simulator | No Docker | [CI] ios.yaml, ios-a11y-audit.yaml |
| Mock mobile API for UI tests | Yes (python3) | No | [CI] |
| httpyac API tests | Yes from Node, but need a live backend, Keycloak tokens and LeoCloud | No | [code] README; not in CI |

Swift package tests in CI, by runner:
- macos-latest, `ios.yaml` `swift-tests`: root package `swift test` and IndooroKit `swift test` (on every non-draft PR touching `swift/**` or the listed shared files).
- macos-latest, `ios.yaml`: `xcodebuild test` for `MCindooroAppTests` + `MCindooroAppUITests`, skipping the accessibility audit.
- macos-latest, nightly `ios-a11y-audit.yaml`: `AccessibilityAuditUITests` only.
- Not in CI: `Packages/IndooroKit` modules are not run on Linux at all.

Open question from FACTS (whether IndooroKit navigation and positioning build on Linux): **confirmed no** via the `ios.yaml` comment [CI], though the reason given is the un-guarded framework imports, not a test failure.

---

## 4. OpenSpec conventions as practiced

### Setup and rules
- `openspec/config.yaml`: schema `spec-driven`. The `rules` section sets proposal, specs, design and tasks rules (Why/What/Impact, `### Requirement:`, at least one `#### Scenario:`, SHALL/MUST, checkbox format `- [ ] X.Y`).
- Validation: `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.

### Sample of well-formed changes (active)

| Change | Files | Size (lines) | Notes |
|---|---|---|---|
| `add-store-release-gate` | proposal.md, tasks.md, specs/admin-platform-management/spec.md | 18 / 21 / 18 | Minimal change: no design.md because the decision fits in proposal. Tasks grouped `## 1. Backend`, `## 2. Contract and UI`, `## 3. Ops and docs`, `## 4. Verification`. Last task: `- [ ] 4.2 Human step: ...` (English label). |
| `add-positioning-lab` | proposal.md, design.md, tasks.md, specs/positioning-lab/spec.md | 36 / 46 / 67 / 349 | proposal sections `## Why`, `## What Changes`, `## Capabilities` (`### New Capabilities`, `### Modified Capabilities`), `## Impact`. design sections `## Context`, `## Goals / Non-Goals`, `## Decisions`, `## Implemented vs. planned`, `## Risks / Trade-offs`, `## Migration / Rollback`. Tasks mark implemented items `[x]` with file references in parentheses. |
| `stabilize-ios-navigation-pipeline` | proposal.md, design.md, tasks.md, 3 spec deltas | 52 / 161 / 134 / 32, 219, 73 | Largest design: `## Context`, `## Goals / Non-Goals`, `## Decisions` with `### D1`…`### D11`, `## Risks / Trade-offs`, `## Change ordering and ownership`, `## Migration Plan`, `## Open Questions`. Tasks sections `## 1. OpenSpec And Preparation`, `## 2. Test Package And Baseline (no behavior change)`, etc. |

### Archived changes (examples)
- `archive/2026-10-17-add-store-pilot-readiness-check`: proposal, design, tasks, specs/store-layout-management/spec.md; 98 lines total. Task notes record evidence inline, e.g. `(backend 146/0 before, 182/0 after; ...)`.
- `archive/2026-11-04-add-smoke-check-store-gate`: proposal, tasks, specs/deployment-operations/spec.md; 23 lines total. No design.md for a small change.
- Archive folder names: `YYYY-MM-DD-<change-name>`; 40 entries.

### Formats (observed)
- **Proposal headings:** `## Why`, `## What Changes`, `## Impact` (25/25). `## Capabilities` with `### New Capabilities` and `### Modified Capabilities` in 21 of 25.
- **Delta spec headers:** `## ADDED Requirements` (155 uses), `## MODIFIED Requirements` (30), `## REMOVED Requirements` (2), `## RENAMED Requirements` (2). Permanent specs use `## Requirements`.
- **Requirement and scenario:** `### Requirement: <name>` followed by normative text with SHALL/MUST, then `#### Scenario: <name>` with bold `- **GIVEN**`, `- **WHEN**`, `- **THEN**` bullets. Totals across changes and archive: 697 requirements, 1483 scenarios.
- **Design headings:** `## Context`, `## Goals / Non-Goals`, `## Decisions` (21), `## Risks / Trade-offs` (16), `## Migration Plan` (11) or `## Migration / Rollback` (5), `## Open Questions` (4). Decisions may be numbered `### D1 – …`.
- **Tasks:** `## N. <Title>` sections, `- [ ] N.M <text>` checkboxes (805 total across 25 active tasks.md). Common section titles: Verification (12), Setup (5), Tests (4), Backend (4), Documentation (2).
- **Annotations:** German `(Mensch: …)` marks human-only steps (about 60 occurrences); English `Human step:` appears in a few changes. Owner tags appear in prose and in `tasks.md` as `Person A`, `Person B`, `Person C`, `Erik`. Verification tasks commonly list the exact commands (`npx … validate --all --strict`, `./mvnw test`, `npm run contract:check`).
- **Language:** proposal, spec and design text is English (24 of 25 proposals; German-word check flagged 1). Tasks and task notes are mixed, with German notes common in the pilot-readiness changes.
- **Dependencies:** no structured `depends on` field. Dependencies are stated in prose: in tasks (`erst nach 14.1 und fix-ios-contract-and-spec-drift`, `hängt an 12.1`), and in design.md `## Change ordering and ownership`. Overlap ownership is resolved in design.md, as the config rules require.
- **Naming:** verb-first kebab-case in 23 of 25 active changes (`add-`, `fix-`, `harden-`, `improve-`, `establish-`, `prepare-`, `protect-`, `release-`, `stabilize-`, `rebuild-`, `optimize-`, `modernize-`, `complete-`, `extend-`). Exceptions: `indooro-motion-graphics-film`, `indooro-premium-ad-v2` (noun-first).
- **Sizes:** active changes 3 to 36 files (median around 5). Proposals average about 34 lines.
- **Active changes:** 25 (`openspec/changes/*`, excluding `archive`). Specs: 36 directories under `openspec/specs/` (config text says 30; the count is 36).

### Capabilities in `openspec/specs/` (36)

| Capability | Lines | Purpose (short) |
|---|---|---|
| admin-authentication | 118 | Keycloak OIDC login, session, logout, current-user identity for the Admin Platform |
| admin-dashboard | 155 | Cross-cutting contract of the static Admin UI: module structure, role-aware navigation, session bootstrap |
| admin-platform-management | 609 | Protected staff workflows: regions, stores, beacons, layouts, audit and error logs |
| admin-recipe-product-mapping-selection | 61 | Map recipe ingredients to catalog products through searchable selection |
| admin-role-access-control | 150 | Role and scope based access (`admin`, `region-manager`, `store-manager`) |
| backend-core | 161 | Quarkus structure, PostgreSQL/OpenSearch split, Flyway-only schema evolution, auth, audit |
| backend-test-coverage-reporting | 93 | Reproducible JaCoCo reports, inclusion and exclusion rules |
| beacon-placement-planning | 37 | Admin editor beacon coverage overlay and placement planning |
| catalog-maintenance-operations | 174 | OpenSearch product and category maintenance: index setup, bulk import, deployment utilities |
| customer-web-experience | 104 | Anonymous customer web under `/customer/` |
| deployment-operations | 234 | Local development and LeoCloud deployment, Kubernetes manifests, rollout checks |
| domain-model | 275 | Core domain: regions, stores, beacons, assignments, layout versions, logs, persistence |
| editor-floorplan-underlay | 21 | Calibrated floor plan underlay behind the layout editor |
| ios-backend-integration | 141 | Client contract between the iOS app and the backend: base URL, consumed routes, tolerant decoding |
| ios-client-architecture | 186 | Source tree, build baseline, five-tab shell, store ownership of the iOS app |
| ios-product-planning | 89 | "Planung" tab: product search and category browsing |
| ios-recipe-experience | 104 | "Rezepte" tab: recipe list, detail, ingredient mapping |
| ios-store-map-experience | 190 | "Karte" tab: store overview, indoor map, markers, route line |
| keycloak-deployment | 97 | Keycloak realm and client, container import, OIDC configuration, LeoCloud URLs |
| mobile-ar-navigation | 102 | Optional iOS AR route preview |
| mobile-positioning-navigation | 345 | iOS positioning and route guidance: iBeacon anchors, Blue Dot confidence, route line |
| mobile-shopping-lists | 340 | Local iOS shopping lists, item status, route ordering |
| mobile-store-detection | 215 | Anonymous store detection, public mobile routes, beacon-based lookup |
| mobile-upsell-quality-gates | 107 | AI-first upsell validation contract, empty results instead of fallbacks |
| mobile-upsell-suggestions | 226 | Upsell and cross-sell suggestions on mobile |
| pdf-catalog-import | 140 | Planned PDF catalog ingestion: validation, all-or-nothing import |
| pilot-evaluation | 26 | Pilot metrics against versioned acceptance criteria |
| pilot-study-mode | 39 | On-device study mode with anonymous CSV/JSONL export |
| product-catalog-search | 299 | Public product and category search, OpenSearch expectations, layout-code semantics |
| project-overview | 127 | Mission, MVP boundaries, stakeholders, OpenSpec governance |
| qr-anchor-positioning | 29 | QR anchors that set the shopper position from a scanned code |
| recipe-catalog-shopping | 129 | Public read-only recipe APIs and ingredient-to-product mapping |
| shared-api | 122 | Shared HTTP contract: `openapi.yaml` and its rules |
| store-layout-management | 364 | Store-specific layout versions, editing, publication, mobile layout access |
| swift-client | 96 | Platform contract of the iOS client, split across `ios-*` and `mobile-*` |
| ui-quality | 39 | UI quality gates (accessibility, visual, bundle budgets). **Purpose still reads `TBD - created by archiving change add-ui-quality-gates`** |

Config says "30 capabilities"; the directory holds 36. The `ui-quality` purpose placeholder violates the config rule to replace TBD purposes after archive.

---

## 5. OpenSpec validate

Command: `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` (exit 0).

Result: **61 passed, 0 failed** (25 changes, 36 specs). No warnings were printed, so the `rules.specs` YAML warning did not appear in this run. The output is saved at `/private/tmp/claude-501/s/375198692349/scratchpad/validate.txt`.

Note: `docs/pilot-readiness/team/STATUS.md` reports `openspec validate --all --strict 64/64` on 2026-10-18; the count has since dropped to 61 after archives.

---

## 6. Branch and PR conventions

**Commit style** (last 60 commits on `origin/main`): Conventional Commits with scope in parentheses, PR number suffix `(#NNN)`, squash-merge. Top prefixes: `docs(openspec)` 8, `fix(ios)` 5, `test(ios)` 4, `feat(admin)` 4, `docs(polish)` 3, `ci` 3, `test(admin-ui)` 2. Breaking changes use `feat!:` (#231).

**Branch prefixes** (remote branches): `codex/*` 10 (agent work), `docs/*` 9, `claude/*` 1, `feat/*` 1, `fix/*` 1, `website` 1, plus the integration branches `pilot/*` used in the pilot team workflow (`pilot/first-store` integration, `pilot/erik-…`, `pilot/ios-…`, `pilot/store-…`, `postpilot/ios-architecture`). This worktree uses `docs/engineering-program`.

**Open PRs (4):**

| PR | Title | Draft | Changed top-level paths (count) |
|---|---|---|---|
| #245 | docs(cicd): CI/CD presentation and Lerntext | no | `docs/archive/presentations/cicd` (19) |
| #226 | feat(app): field-day debug build with shadow recording (#195) | no | `swift/indooro-EinkaeuferFinal` (16), `scripts/field` (7), `openspec/changes` (3), `docs/pilot-readiness` (1), `scripts/ios` (1) |
| #223 | docs(field): Messtag guide, checklist and marker sheet (#195) | **draft** | `docs/pilot-readiness` (6), `scripts/field` (3), `tools/beacon-lab` (1) |
| #221 | docs(team): sprint 195 preparation status tracker | no | `docs/pilot-readiness` (1) |

File-level overlap between open PRs: **none**. Shared areas: #226 and #223 both touch `scripts/field` and `docs/pilot-readiness` (different files). #223 is the only PR touching `tools/beacon-lab`. All four PRs are authored by Erik (`bico37`). Expect merge conflicts in `docs/pilot-readiness/` if the same team docs are edited.

---

## 7. Team ownership and status

Source: `docs/pilot-readiness/team/README.md` (table of persons), `STATUS.md`.

| Person | Machine | Area |
|---|---|---|
| Erik | Mac | Admin completion, integration, navigation, measurement replay, app tests and CI, pilot readiness page, releases, partners |
| Person A | Mac | iOS app (pilot build, study mode, accessibility, arrival suggestion) |
| Person B | Windows | Backend, catalog, search, operations, security (`release-pilot-backend`, store-scoped catalog, product search quality) |
| Person C | Windows | Field data, hardware, pilot kit, web finder, evaluation (store operations, beacon planner, field measurement, web finder, pilot evaluation, editor coverage overlay) |

Integration rule: only Erik merges into `pilot/first-store`. B merges into `main` after review.

Status: `STATUS.md` was last updated **2026-10-18**. Today is 2026-12-05, so the table is about seven weeks stale; treat its test numbers as historical. Its human-waiting list still names open items (LeoCloud rollout, physical beacon measurements, VoiceOver check, Keycloak prod realm, contract breaking-change decision for release #162).

---

## Key findings

1. CI has no Postgres service. Backend tests run in CI without a database, so the repository tests run without one. Real-database checks are not covered by CI.
2. `*IT.java` (2 files) are not run by `mvn verify` (no failsafe plugin). The `StoreOnboardingFullRunIT` and `UnderlayPostgresIT` therefore run only when invoked explicitly.
3. The 3 OpenSearch backend integration tests skip outside CI unless the port is set. Inside CI (`CI=true`) `StoreIsolationOpenSearchIntegrationTest` fails instead of skipping.
4. Swift package tests and iOS app tests can run only on macOS. No Linux path exists for IndooroKit or the root package. Only `ios.yaml` runs them on PRs; the nightly audit is separate.
5. PRs into `pilot/first-store` get no backend, admin-ui or contract CI. Only `ios.yaml`, `beacon-lab.yaml` and `field-tools.yaml` run there.
6. `scripts/pilot-eval`, `scripts/pilot-data`, `scripts/beacon-planner` tests are not in any workflow.
7. `ui-quality` spec purpose is still the archive placeholder.
8. httpyac tests are not in CI at all.

## Not verified
- No test suite was executed. Case counts are grep-based and approximate.
- "Plain Linux container" verdicts for pilot-eval, pilot-data, beacon-planner and backend-without-OpenSearch are marked assumed.
