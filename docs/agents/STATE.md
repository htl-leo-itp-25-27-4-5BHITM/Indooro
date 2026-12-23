# Real state of Indooro — agent guide

Verified against commit 57ba5533 (row for `mcp/indooro-mcp` and the write-control row checked against c1ccc1c3 on 2026-12-16) by code review and test runs on 2026-12-12. Section 4 rows about the rebuilt shopper flow were re-checked by code reading on 2026-12-22 (commit 0c309146); no tests were run for that. Update this page in the pull request that changes a row.

Status words: WORKS (code + automated test proving the behaviour), UNVERIFIED (code wired, proof missing), PARTIAL, NOT WIRED (code exists, no user-reachable caller), PLANNED (spec or change only), LEGACY (superseded).

## 1 One-paragraph truth

Backend, React admin and the iOS app exist, build, and are deployed (LeoCloud image `946e53c`, 2026-12-21). A store can be set up in the admin (layout editor, catalog import, beacons, readiness check, release) and the iOS app can search a product, show it on the store map and draw a route from the entrance. What is not proven: that beacon positioning works in a real store. No real measurement exists. Positioning is switched off when the app starts. Several features reported as "merged" exist only as library code that the app never calls.

## 2 What was executed on 2026-12-12 (macOS, Xcode 27.2, no Docker services)

| Suite | Result |
|---|---|
| OpenSpec strict validation | pass |
| `admin-ui` unit tests, typecheck, lint | 706 pass |
| Swift root package `IndooroNavigationCore` | 127 pass |
| `Packages/IndooroKit` `swift test` | 1234 run, 40 fail (fixture path under SwiftPM 6.4; CI green on its older toolchain) |
| iOS app simulator build (Debug) | builds with `-skipPackagePluginValidation` |
| Backend `./mvnw -B test` without Postgres/OpenSearch | 2021 run, 30 errors and 468 skips from missing services, 1 failure (`ServiceProbeTest`) |
| `tools/sim-lab` | 1438 pass |
| `tools/beacon-lab` | 1107 run, 2 golden failures under Node 24 (CI uses Node 22) |
| Python script suites, design tokens | pass |
| Not executed | Playwright, iOS UI tests, anything needing Postgres, OpenSearch or Keycloak, any device run |

CI on `main`: required workflows green. Nightly `iOS Accessibility Audit` red since 2026-12-05 (gates nothing). `ios.yaml` (full Swift suites, app build, UI tests) runs on pull requests only; on pushes to `main` only `swift-linux.yaml` runs the portable `IndooroKit` core tests (`IndooroModels`, `IndooroNavigation`, `IndooroUpsell`).

## 3 Store setup (admin)

| Feature | Status | Note |
|---|---|---|
| Login with Keycloak, 5 roles, scope checks | UNVERIFIED | role matrix tested with mocked security only; no test uses real OIDC |
| Regions, stores, beacons, beacon inventory import | WORKS | region archive does not cascade to stores and assignments |
| Layout editor: draw, multi-select, templates, undo/redo, route preview, underlay, floorplan import | WORKS | unit and Playwright tests; "autosave" is browser localStorage only |
| Layout draft, publish, publication history, rollback | WORKS | draft saves are last-writer-wins; only publish detects conflicts |
| Layout validation and reachability | WORKS | structural validation blocks save and publish with 400 (`StoreLayoutAdminService`: `validate`, on publish also `validateMobileElementIds`, `validatePublishedShelfRouting`, `validateAnchors`); only the reachability and readiness verdicts are advisory |
| Readiness evaluation, setup checklist | WORKS | checklist is computed in the frontend; the readiness overview across all stores is not built (`add-store-list-readiness-overview`) |
| Store release ("Für Kunden freigeben") | PARTIAL | hides the store only from the mobile store list and offers; layout, beacon lookup and offline package of an unreleased store stay public; release needs no green readiness. New stores start `released=false` and appear in `GET /api/mobile/stores` only when ACTIVE and released; release is admin-only (`PATCH /api/stores/{id}/release`); the DB column default is true (KI-03) |
| Catalog: products, CSV import sessions, Belegplan PDF import, product key, availability, relocation | WORKS | the deprecated `POST /api/products/bulk` rejects the entire batch with 409 while legacy documents exist, including batches with stores supplied only in the items. The iOS app never sets item availability, so unavailable products are still routed |
| Offers (admin side and mobile endpoint) | WORKS | the iOS app does not show offers |
| Access assignments, audit log (append-only), retention controls | WORKS | append-only trigger proven only in the Postgres integration tests (CI) |
| Store-viewer read-only mode | WORKS (mocked browser spec; no viewer or editor user on the local stack) | editor is read-only; Beacons and Products pages hide write controls per role (`productControls`, `canManageBeacon`, `canArchiveBeacon`) |
| Legacy static admin | LEGACY | bypassed by redirects; reachable with `?legacy=1` |

## 4 Shopper (iOS app, shipped profile `pilot`)

| Feature | Status | Note |
|---|---|---|
| Store picker (first screen, change from every tab, restore of the last store) | WORKS | simulator only: unit and UI tests, complete trip by an independent tester on 2026-12-23 (`swift/indooro-EinkaeuferFinal/docs/shopper-rebuild-2026-12/BERICHT.md`). No store map any more. First start offline ends at the picker (KI-27) |
| Three tabs „Einkauf“, „Suchen“, „Karte“; tour sheet with undo, „Nicht gefunden“ and finished state | WORKS | simulator only, same evidence; list items cannot be reordered or annotated (KI-29), weak spots in KI-33 |
| Product search, product card, shelf on map | PARTIAL | search quality is guarded by a regression set over a demo catalogue, not by a real catalogue. Screens rebuilt and tested in the simulator 2026-12-23 |
| Store map, whole-store view, zone labels | PARTIAL | camera calculation and label placement unit-tested, seen on three simulator sizes; small screens leave out some labels; contrast and clipping findings in the accessibility audit |
| Route from entrance to product (A*) | PARTIAL | deterministic routing, heavily unit-tested. Screens rebuilt and tested in the simulator 2026-12-23 |
| Shopping lists, tour with several stops, share and import | PARTIAL | lists are local to the device. Screens rebuilt and tested in the simulator 2026-12-23; share and import were not part of that test |
| Beacon store detection | UNVERIFIED | suggests a store only; needs a device and beacons |
| Live position from beacons ("Mit Ortung") | UNVERIFIED | off at app start; only trilateration in release builds; no real measurement |
| Simulated walk along the route (mode "Simulation") | WORKS | DEBUG builds only, for demonstrations; no evidence about positioning |
| Reroute when off the route | UNVERIFIED | implemented rule: more than 4 m for 2.5 s; logic proven by replay test `testWrongAisleCausesExactlyOneReroute`; behaviour in a store needs a device |
| QR anchor positioning, pilot study mode, arrival suggestion | UNVERIFIED | unit-tested logic, no field proof |
| Turn guidance banner | NOT WIRED | `GuidanceBannerView` has no caller |
| Offers and offer stop in route | NOT WIRED | endpoint and rules exist in `IndooroKit` only |
| Offline store package | NOT WIRED | package module not linked into the app; offline start uses the older layout cache |
| List refresh by product ids | WORKS | runs on store change, list open, tour start and a reopened item; a place counts only in its store. Unit tests with a fake client, store change and back checked against the local backend 2026-12-23. The tour sheet lists unavailable items (not seen with real data). Not yet: refresh on app activation, section „Nicht verfügbar“ in the list |
| Entrance detection, device RSSI offsets, aisle confidence halo (`positionQuality`, `haloRadiusMeters`) | NOT WIRED | library or CLI only; the untrusted-position banner and marker ring are a different feature and are wired (`positionBanner`, `PositionUITests`) |
| Recipes, upsell prompts, AR route preview, automatic store switch | PARTIAL | exist in profile `full` only; hidden in the shipped app; AR has no automated test |
| Grid-Bayes estimator | PARTIAL | DEBUG builds only; acceptance gate not met |
| Particle filter, fingerprint, PDR fusion, map matching, outlier handling, quality indicator, shopping-list sync, path analytics | PLANNED | no code |

## 5 Platform

| Feature | Status | Note |
|---|---|---|
| HTTP contract (129 operations) with CI parity check | WORKS | CI compares the runtime OpenAPI operations and the effective resource annotations for all 129 access classes |
| Error envelope (RFC 9457 style), mobile rate limit | PARTIAL | rate limit key is a client-controlled header |
| Recipes backend, upsell backend with OpenAI ranking | PARTIAL | recipe mapping and upsell trigger lookup ignore the store; upsell falls back to deterministic suggestions although the spec demands empty results |
| Route-order endpoint, legacy PDF convert and export endpoints | NOT WIRED | no client in this repository calls them |
| Local dev stack (`scripts/dev/stack.sh`) | UNVERIFIED | files consistent with `docs/guides/LOCAL_STACK.md`; not started during the review |
| Deployment on LeoCloud | UNVERIFIED | recorded rollout to `946e53c` (2026-12-21); live Keycloak differs from `k8s/keycloak.yaml`; backups are manual |
| Customer web finder (`/customer/`), showcase (`/showcase/`) | UNVERIFIED | tested only with mocked APIs; showcase uses fictional data |
| Simulation lab, positioning lab, benchmark gate | WORKS | as tools; every output is synthetic |
| MCP adapter `mcp/indooro-mcp` (stdio, loopback, 6 read tools; write levels `edit` and `full` with 25 write tools, two-step for destructive ones) | UNVERIFIED | local only, not deployed; `mvn -B verify` against a fake backend runs in `.github/workflows/mcp.yaml`; `smoke/smoke.py write` ran against the local stack on 2026-12-18 (46 checks) and a `claude -p` run created and archived a `TEST-` store; the smoke is not in CI; prompt injection through database text is an accepted, documented risk; no product code calls it; detail `docs/agents/tools.md` section 10 |
| Android app | PLANNED | documents only, out of scope |

## 6 Where the detail is

- Per component: the agent pages named in `AGENTS.md`.
- Requirement by requirement: `docs/agents/generated/spec-status.md` and `docs/specs/FSD.md`.
- Outstanding verification: `docs/agents/generated/open-tasks.md`.
- Priorities: `docs/agents/KNOWN-ISSUES.md`.
