# Indooro Engineering Program: shared fact base

> **2026-12-12: frozen at commit 61a3ab4d (2026-12-05).** Known false today: the `Positioning/` tree (Engine, Compare, CLI) was deleted in #611; IndooroKit builds a portable target set on Linux; "25 active changes" (now 49 active, 157 archived). Current facts: `docs/agents/`.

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
- Pilot docs: `docs/pilot-readiness/` (audit, hardware, operations, kit, team). Navigation review: `docs/archive/NAVIGATION_REVIEW.md`.
- Other: `android/` (docs only), `pilot-showcase/`, `design-tokens/`, `web-quality/`, `Beacons/` (early Node/Python beacon scanner experiments), `app/` (legacy web, not deployed).

## Existing OpenSpec changes relevant to the program (task progress on main)
- `stabilize-ios-navigation-pipeline` 85/93: session owner, 3-stage pipeline, deterministic A*, single off-route rule, recorder + replay. Open: field tasks only.
- `establish-pilot-field-measurement` 14/35: beacon standard, protocol, fixtures. Open: all physical measurements.
- `add-positioning-lab` 35/38: the browser lab. Open: first real campaign, archive.
- `improve-positioning-with-motion` 7/10: PDR behind flag. Open: evidence from real recordings.
- `add-store-setup-checklist` 7/8, `add-store-release-gate` 9/10, `add-store-scoped-catalog` 9/10, `prepare-pilot-store-operations` 19/24, `rebuild-admin-platform` 34/39, `release-pilot-backend` 23/28, `prepare-pilot-ios-build` 30/35.

## Confirmed facts
- No real beacon recording by the team exists in the repository. Accuracy numbers so far are synthetic or computed from an external public dataset (`research/beacon-signal/RESULTS.md`).
- iOS positioning is client-side; the server stores no customer position.
- Layout grid convention: 1 cell = 1 m (documented in pilot operations docs).
- Sprint story: GitHub issue #195 (measure indoor navigation in the test room). Open PRs #223 (Messtag guide), #226 (field-day debug build with shadow recording).

## Confirmed by the audits (2026-12-05)
- Beacons: 4 Accent Systems iBKS USB beacons in the test room (`Indooro1..4`); project UUID `B5CAA23B-BB89-4040-99D2-FCED3EA4A62B`, major = site, minor = beacon. `docs/pilot-readiness/hardware/beacons.csv` has a header only.
- Swift on Linux: `IndooroKit` does **not** build on Linux today. Blockers: `simd` (four free functions), `CoreGraphics`, `os`/`OSLog`, `CryptoKit`, `Combine`. Tests on macOS: IndooroKit 402 (2 skipped), root package 144, all pass. (audit 01, 04)
- Lab algorithms (`tools/beacon-lab`) are independent re-implementations, not ports of the iOS pipeline. They are not numerically equal. (audit 02)
- One positioning algorithm in the app (`PositioningPipeline.tick`); the "shadow engine" uses the same mathematics. `Positioning/Engine` is a verbatim copy of `IndooroPositioning`. (audit 01)
- Backend: no reachability validation anywhere; beacon identity stored twice (layout JSON and table); readiness has 20 codes with BLOCKING/WARNING only; release is not tied to readiness. `mvn -B verify` runs on plain Linux. (audit 03)
- Recording format `indooro-recording/2` has three parsers (Swift, TypeScript, Python) and no schema file. (audit 02)
- OpenSpec: pinned `@fission-ai/openspec@1.3.1`, schema `spec-driven`, CI runs `validate --all --strict`. (audit 04)
- Extra tests: `.github/workflows/extra-tests.yaml` runs beacon-planner, pilot-eval, pilot-data, the legacy admin Node tests, the root admin smoke suite and the test inventory check. `.github/test-inventory.json` assigns every test file to a CI suite or an exempt entry (checker `scripts/ci/check_test_inventory.py`); a new test suite needs a new inventory entry. Coverage reports are informational artifacts, never a gate.
- Backend integration tests: `*IT.java` classes run by the failsafe plugin in `mvn -B verify` (not in `mvn test`), need PostgreSQL (`DB_HOST`, `DB_PORT`; skipped locally without it, failure when `CI=true`), checked in CI by `scripts/ci/check_failsafe_reports.py`; `StoreOnboardingFullRunIT` stays manual.

- Positioning input: the preferred path feeds CoreLocation `accuracy` (Apple's distance estimate) into the pipeline; the RSSI formula (−72 dBm, n 2.8) is the fallback (`BeaconMeasurementStore.swift:84-113`, `PositioningPipeline.swift:272-290`). A simulator must emit `accuracy` too, and that emulation is an assumption.

## Still unknown (needs a human or hardware)
- TX power, advertising interval and exact model variant of the test-room beacons.
- RSSI behaviour of iPhones with these beacons in any room: no own measurement exists.
- Attenuation of filled supermarket shelves: no literature value found, no own measurement.
- Whether iBeacon frames can be read through CoreBluetooth on current iOS (forum-level evidence says no).
- Which pilot store, which floor plan format the store can deliver.
