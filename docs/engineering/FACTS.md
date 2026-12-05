# Indooro Engineering Program: shared fact base

Compact facts for agents. Verified against `origin/main` at `61a3ab4d` (2026-12-05) unless marked UNVERIFIED.
Detailed audit reports: `docs/engineering/audit/`. Research: `docs/engineering/research/`.

## Repository
- One monorepo: `git@github.com:htl-leo-itp-25-27-4-5BHITM/Indooro.git` (public). Default branch `main`, squash-merge PRs, never push to `main`.
- Program branch: `docs/engineering-program` (worktree `.claude/worktrees/engineering-program`).
- OpenSpec: schema `spec-driven`, pinned CLI `npx -y @fission-ai/openspec@1.3.1`, validate with `validate --all --strict`. Config `openspec/config.yaml`, usage `openspec/CLI_USAGE.md`. 30+ capabilities in `openspec/specs/`, 25 active changes, archive under `openspec/changes/archive/`.

## Components (paths)
- Backend: `backend/indooro_server` (Quarkus 3, Java 17, PostgreSQL + Flyway, OpenSearch, Keycloak).
- Admin UI: `admin-ui/` (React/TypeScript rebuild); legacy static admin under backend `META-INF/resources/admin`.
- iOS app: `swift/indooro-EinkaeuferFinal` (Xcode project `MCindooroApp.xcodeproj`; SwiftPM package `Packages/IndooroKit` with modules IndooroModels, IndooroNavigation, IndooroPositioning, IndooroNetworking, IndooroPersistence, IndooroTestSupport; second tree `Positioning/` with Engine, Compare, CLI).
- Positioning Lab: `tools/beacon-lab` (React 19 + TS + Vite, browser-only; import, calibration, 4 algorithms, metrics, heatmaps, replay, report, synthetic generator, placement simulation). CI `.github/workflows/beacon-lab.yaml`.
- Field scripts: `scripts/field/*` (Python), ops scripts `scripts/ops/*`, pilot data `scripts/pilot-data/*`.
- Pilot docs: `docs/pilot-readiness/` (audit, hardware, operations, kit, team). Navigation review: `docs/NAVIGATION_REVIEW.md`.
- Other: `android/` (docs only), `pilot-showcase/`, `design-tokens/`, `web-quality/`, `Beacons/` (early Node/Python beacon scanner experiments), `app/` (legacy web, not deployed).

## Existing OpenSpec changes relevant to the program (task progress on main)
- `stabilize-ios-navigation-pipeline` 85/93: session owner, 3-stage pipeline, deterministic A*, single off-route rule, recorder + replay. Open: field tasks only.
- `establish-pilot-field-measurement` 14/35: beacon standard, protocol, fixtures. Open: all physical measurements.
- `add-positioning-lab` 35/38: the browser lab. Open: first real campaign, archive.
- `improve-positioning-with-motion` 7/10: PDR behind flag. Open: evidence from real recordings.
- `add-store-setup-checklist` 7/8, `add-store-release-gate` 9/10, `add-store-scoped-catalog` 9/10, `prepare-pilot-store-operations` 19/24, `rebuild-admin-platform` 34/39, `release-pilot-backend` 23/28, `prepare-pilot-ios-build` 30/35.

## Confirmed facts
- No real beacon recording exists in the repository. All accuracy numbers so far are synthetic.
- iOS positioning is client-side; the server stores no customer position.
- Layout grid convention: 1 cell = 1 m (documented in pilot operations docs).
- Sprint story: GitHub issue #195 (measure indoor navigation in the test room). Open PRs #223 (Messtag guide), #226 (field-day debug build with shadow recording).

## Unverified assumptions (check before relying on them)
- Beacon hardware model (FSD mentions iBKS USB beacons); TX power and advertising interval not documented.
- Whether `Packages/IndooroKit` navigation/positioning modules build and test on Linux (no Apple frameworks).
- Whether the lab algorithms match the iOS pipeline numerically.
