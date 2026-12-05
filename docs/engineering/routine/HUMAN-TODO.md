# Open tasks for humans

Maintained by the routine. Tasks tagged `(Lokal: …)`, `(Gerät: …)`, `(Mensch: …)` of merged changes.


## define-spatial-store-model (EP-02, merged into eng/integration, PR #287)

- (Mensch: Team, TD-9) Confirm the spatial model decisions in `spatial/README.md` / `spatial/DIVERGENCES.md`: `poi` no longer blocks; coolers, freezers and checkouts block in web and sim; `entranceSnapMaxMeters` 2.0; `aisleReach` 3; `accessAngle` convention (side = floor(angle/90 + 0.5) mod 4, 0 = top); unknown element types keep blocking.
- (Mensch: owner of `LAYOUT_CONVENTIONS.md`) State origin top left, y down and rotation direction there; reconcile its 5–200 m `gridSize` range with the validator's limit of 1000.
- Archive order: run `openspec archive define-spatial-store-model` only after the team confirmed the decisions above.

## port-navigation-core-to-linux (EP-01, merged into eng/integration, PR #286)

Person with a Mac + Xcode (macOS CI job `swift-tests` on PR #286 was green, which covers part of this):

- (Lokal: macOS/Xcode) 0.2 Record macOS starting numbers: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` (expect 402/2 skipped) and `cd swift/indooro-EinkaeuferFinal && swift test` (expect 144).
- (Lokal: macOS/Xcode) 4.1b `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && INDOORO_CORE_ONLY=1 swift package describe --type json` lists only the portable targets.
- (Lokal: macOS/Xcode) 5.2, 5.3 Root package: `cd swift/indooro-EinkaeuferFinal && swift test` after the deletion of `Positioning/Engine` and the switch to the `IndooroNavigationTestKit` / `IndooroPositioning` products.
- (Lokal: macOS/Xcode) 6.2 Full-precision macOS vs Linux replay comparison (`swift test --filter NavigationReplayTests`) and set the tolerances in `swift/indooro-EinkaeuferFinal/TESTING.md` to 10x the observed maximum.
- (Lokal: macOS/Xcode) 9.2, 9.2a `swift test` and `INDOORO_CORE_ONLY=1 swift test` in IndooroKit, root `swift test`, `xcodebuild build -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -skipPackagePluginValidation`; check `SIMDShim.swift` contributes no symbols on Apple.
- (Mensch: Team) Decide whether `Swift core (Linux)` becomes a required check once the workflow reaches `main`.

## add-layout-reachability-validation (EP-12, merged into eng/integration, PR #289)

- (Lokal: Docker) 4.3 `scripts/ops/full_run/run_full_local.sh`: synthetic market must stay GREEN (analyzer reported nothing on the spar-markt kit layout).
- (Lokal: macOS/Xcode) 0.1b, 0.6 Swift/iOS entrance-to-shelf results on the shared vectors must agree with the new validator.
- (Lokal: macOS/Xcode) 6.1–6.4 iOS: show "Kein Weg zu diesem Regal" for unreachable targets (remove `#if DEBUG` guard in `BeaconManager.rebuildNavigationPipeline`), unit test, `swift test` + Xcode scheme tests.
- (Mensch: Team, TD-9) `store-layout-current.json` gets 8 `SHELF_ACCESS_BLOCKED` warnings because every shelf carries the editor default `accessAngle` 90; decide whether the editor default or the rule changes. Spec now states the designated-side rule.
- Note: pre-existing Playwright timing flake `admin-ui/tests/browser/page-states.spec.ts:29` (passes alone).

## add-catalog-import-sessions (EP-15, merged into eng/integration, PR #288)

- (Mensch: Team) 0.4 Confirm default `indooro.catalog.layout-code-validation=enforce` and whether real retailer article numbers fit an integer id.
- (Mensch: owner of add-store-scoped-catalog) 7.3 Stale note in `openspec/changes/add-store-scoped-catalog/tasks.md` task 4.3: fix only if that change is still active and its owner agrees.
- (Lokal: Docker) 6.4 Extend `scripts/ops/full_run/run_full_local.sh` with a re-import step and run it once.
- (Mensch) 8.4 First import of a real retailer file through the session path; record rejected-row reasons and time.
- (Mensch, TD-7) Flyway: this change uses `V21__catalog_import_sessions.sql`; re-check numbering when bringing `eng/integration` to `main`. CI `backend` job now has a Postgres 16 service.
- Note: legacy `POST /api/products/bulk` and product indexing now return 409 `STORE_LOCKED` while an import session applies (writer lock, in-process only).
