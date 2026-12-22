# Known issues, priorities, and what not to build — agent guide

Found by the review of 2026-12-12 at commit 57ba5533. Nothing here was fixed by the review; it changed documents only. When you fix an item, delete its row and update `docs/agents/STATE.md` in the same pull request. New findings get the next free KI number.

## 1 Critical (block a credible pilot)

| Id | Problem | Evidence | Next step |
|---|---|---|---|
| KI-01 | The core promise is unproven. No real beacon recording by the team exists; every accuracy figure is simulated or from an external dataset. | `docs/pilot-readiness/evaluation`, `recording/schema/samples` (only samples carry `origin: measured`), change `establish-pilot-field-measurement` (21 tasks open) | Run the measurement day in the test room with the 4 beacons before any further positioning work. |
| KI-02 | The shipped app does not use beacons unless the user turns positioning on. `BeaconManager.trackingMode` starts as `.debugNoBeacons` ("Ohne Ortung"); nothing enables it. Release builds offer only trilateration. | `swift/indooro-EinkaeuferFinal/indooroApp/Managers/BeaconManager.swift` | Team decision: is the pilot product "route from entrance" or "live position"? Then set the default and test it on a device. |
| KI-03 | Store release does not protect an unfinished store. `released` is checked only in the mobile store list and in offers. Layout, lookup by beacon, offline package and route order of an unreleased store are public, so a customer standing in that store still gets it suggested by beacon. The spec asks only for the list filter and says release does not depend on readiness; the gap is in the requirement, not only in the code. | `MobileStoreService`, `OfflinePackageService` in `backend/indooro_server/src/main/java/at/htl/admin/service`; status note in `openspec/specs/admin-platform-management/spec.md` | Decide OD-3, then one change: enforce `released` on every anonymous store-scoped read. |
| KI-04 | Secrets and access before the pilot: demo and admin credentials are in git history and their rotation is not recorded; `main` has no branch protection; 45 open dependency alerts (3 critical, 10 high, most in `indooro-ad-v2`, `indooro-motion`, `pilot-showcase`); migrations V4 and V5 seed a demo admin subject that only a Flyway placeholder disables. | `docs/engineering/ABSCHLUSS.md` item 8, change archive `2026-12-12-release-pilot-backend` open tasks, `backend/indooro_server/src/main/resources/db/migration` | Rotate and record; protect `main`; update or remove the media lockfiles; verify the placeholder on the live database. |
| KI-05 | Operations are fragile: live Keycloak is 24.0.5 in `start-dev` mode without a volume and differs from `k8s/keycloak.yaml`; a restart rebuilds it from a ConfigMap and blocks login for about 4 minutes; database backups are manual copies on one laptop and iCloud. | `docs/engineering/ABSCHLUSS.md` section 0, `k8s/keycloak.yaml`, `docs/pilot-readiness/operations/BACKUP_RESTORE.md` | Bring live Keycloak to the manifest or the manifest to live; add a scheduled backup. |

## 2 Relevant (fix before or during the pilot)

| Id | Problem | Evidence | Next step |
|---|---|---|---|
| KI-06 | Login and route-level permissions are never tested against real OIDC. The test profile disables OIDC and permits the admin paths. | `backend/indooro_server/src/main/resources/application.properties` (test profile) | One integration test with a Keycloak container for login, role claims and one protected path per role. |
| KI-07 | Several changes are "merged" as library code that the iOS app never calls (guidance banner, offers, offer stop, offline package, list refresh by ids, entrance detection, device offsets, aisle confidence halo). `docs/engineering/ABSCHLUSS.md` section 1 item 8 says the app takes an offer as a stop; it does not. | `docs/agents/SPECS.md` section 5, `docs/agents/ios-app.md` | Decide per feature: wire it (app glue plus UI test) or park the change. Do not add more library features first. |
| KI-08 | The mobile rate limit trusts the first `X-Forwarded-For` hop, which the client controls. It guards the paid OpenAI plan endpoint and route order. | `MobileRateLimitFilter` and `RateLimiter` (`backend/indooro_server/src/main/java/at/htl/config/RateLimiter.java`, test `RateLimiterTest`); `application.properties` sets `quarkus.http.proxy.proxy-address-forwarding=true` | Key on the address set by the trusted ingress. |
| KI-09 | Store scoping gaps remain in recipe-to-product mapping and the upsell trigger lookup, which resolve products across all stores. | `RecipeService`, `UpsellSuggestionService` in `backend/indooro_server/src/main/java/at/htl/admin/service` | Scope the lookups by store. |
| KI-10 | Tests that pass for the wrong reason or break soon: `IndooroKit` fixture loading fails on SwiftPM 6.4 (CI will break when the macOS runner updates); the nightly accessibility audit has been red since 2026-12-05 and gates nothing; on pushes to `main` only the portable `IndooroKit` core tests run (`swift-linux.yaml`), the full Swift suites, the app build and the UI tests run on pull requests only; `StoreOnboardingFullRunIT`, the only end-to-end admin flow, is excluded from CI. | `TestFixtures` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroTestSupport`, `.github/workflows/ios-a11y-audit.yaml`, `.github/workflows/ios.yaml` | Fix the fixture path; fix the zone-label contrast and clipping or make the audit gate; decide whether `ios.yaml` should also run on pushes to `main`. |
| KI-11 | Admin data integrity: archiving a region does not cascade (stores can be created in it, assignments stay active); layout draft saves overwrite each other silently; the publish conflict code is hidden in a message prefix; layout versions are never purged by default. | `RegionAdminService`, `StoreLayoutAdminService`, `LayoutVersionPurger` | Small backend changes, one per point. |
| KI-12 | Some admin UI pages use hand-written DTO interfaces, so the generated TypeScript declarations do not type-check those API calls. | `admin-ui/src/api/generated/schema.d.ts` | Use generated types for new pages. |
| KI-13 | The walkable-cell rule differs between implementations: iOS lets `poi` block, backend `SpatialModel` and the editor do not, `StoreReadinessEvaluator` and three tools still use older rules. `spatial/DIVERGENCES.md` is out of date. | `spatial/DIVERGENCES.md`, `docs/agents/tools.md` section 4 | Decide the rule once (the spatial vectors already do), then align iOS and update the divergence list. |
| KI-14 | The app writes recordings in format `indooro-recording/2` without `origin`; readers and schema are at `/3`. Recordings from the measurement day would be tagged `unknown`. | `NavigationReplay` in `swift/indooro-EinkaeuferFinal` | Switch the writer before the measurement day (see KI-01). |
| KI-16 | A local `mvn package` produces a backend whose admin redirects to a missing page, because only CI builds the admin app and the showcase into the backend resources. | `docs/agents/admin-ui.md` section 1 | Document is enough for now; a Maven profile would remove the trap. |
| KI-17 | A ticked task in an archived change is false: `2026-09-21-harden-upsell-prefilter-quality` ticked the removal of the deterministic upsell fallback; the code and its tests still have it. Three specs disagree with each other about it. | `UpsellSuggestionService.fallbackPlanRank`; status note in `openspec/specs/mobile-upsell-quality-gates/spec.md` | Decide OD-4, then align code or specs. |
| KI-18 | External dataset import cannot run: every checksum in `tools/sim-lab/datasets/registry.json` is null, so fetch and verify refuse. The committed external-dataset figures come from a separate experiment script. | `tools/sim-lab/datasets/registry.json` | Only if external data is still wanted after KI-01: pin the checksums. |
| KI-26 | Backend texts shown in the admin UI are not in the UI's German style: readiness finding messages in the Java evaluators use ASCII transliterations ("wuerde"), "Filiale"/"Markt" and `layoutCode`; stored audit summaries and demo data say "Filiale" and "Oesterreich". The UI labels the finding codes and localises decimals only. | `backend/indooro_server/src/main/java/at/htl/admin/readiness/StoreReadinessEvaluator.java`, `admin-ui/src/findingCodes.ts` | Change the messages in the backend in its own change (the UI shows them as sent); data stays as stored. |
| KI-27 | On a first start without network and without a stored store, the store picker covers the app and cannot be closed, so the bundled floor plan is never shown. The bundled plan also carries no "fallback" notice. | `swift/indooro-EinkaeuferFinal/indooroApp/App/AppModel.swift` (`cancelStorePicker`), `swift/indooro-EinkaeuferFinal/indooroApp/Managers/StoreContext.swift` (`layoutNotice`) | Decide whether the bundled plan is still wanted; if yes, let the picker close onto it and label it. |
| KI-28 | At app start positioning is "Ohne Ortung" but map taps set a route target, although the spec disables that in this mode. It changes only after switching the mode. A target set by tap has no sheet to remove it. | `swift/indooro-EinkaeuferFinal/indooroApp/Managers/BeaconManager.swift` (`tapSetsTarget`, `turnRadioOff`) | Start with `tapSetsTarget = false` and check the tests that rely on tapping. |
| KI-29 | Open list items cannot be reordered and notes cannot be edited in the app, although the spec requires both. | `ShoppingListManager.moveOpenItems`, `updateItemNote` have no view caller | Add the UI or drop the two functions through a spec change. |
| KI-30 | Without a position the map chip reads "Standort unbekannt"; the longer status text of the positioning core ("Position unbekannt - Standort setzen oder QR-Code scannen") is not shown. | `swift/indooro-EinkaeuferFinal/indooroApp/Views/Map/MapChrome.swift` (`MapPositionChip.title`) | Show the status message when there is one, or change the requirement. |
| KI-31 | The import preview and the share selection show raw layout codes ("Regal: 520/1/1/1"), against `swift-client`. | `swift/indooro-EinkaeuferFinal/indooroApp/Views/Main/ShoppingTransferViews.swift` | Use `StoreFloor.location(ofLayoutCode:)`. |
| KI-32 | Opening the store picker removes the product shown on the map, also when the picker is closed without a choice. | `swift/indooro-EinkaeuferFinal/indooroApp/App/AppModel.swift` (`openStorePicker`) | Clear the target only when another store becomes active (`activeLayoutChanged` already does). |

## 3 Structural debt (do not fix in passing; plan it)

| Id | Debt | Why it matters |
|---|---|---|
| KI-20 | `BeaconManager` still joins ranging, store detection, heading and calibration in one class of about 1470 lines; only its position and suggestion rules have unit tests. Store list, layouts and URLs moved to `StoreContext` with typed endpoints (change `rebuild-ios-shopper-experience`). | Every radio wiring task (KI-07) lands here. Change `modernize-ios-client-architecture` covers the rest. |
| KI-21 | Three service classes hold most backend risk: `UpsellSuggestionService` (about 2600 lines), `OpenSearchService` (about 1400), `RecipeService` (about 950). | Recipes and upsell are hidden in the shipped app; do not invest there before the profile decision (section 4). No active OpenSpec change exists for upsell or recipes; the open upsell work sits in the archived changes `2026-09-21-improve-upsell-candidate-ranking` (25 open tasks) and `2026-12-12-stabilize-upsell-quality-and-request-lifecycle` (26), listed in `docs/agents/generated/open-tasks.md` section 2. |
| KI-22 | Store write lock, bulk idempotency cache and rate limiter are in-process. | The backend must stay at one replica. |
| KI-23 | Research tooling is large (about 70,000 lines across `tools/sim-lab`, `tools/beacon-lab`, field scripts) with three estimator implementations in three languages and no real data. | Maintenance cost without product effect until KI-01 is done. |
| KI-24 | About 300 documents outside OpenSpec, 23 overlapping groups, eight former "start here" files. | Handled by pointing them at `AGENTS.md`; do not add status documents, update `docs/agents/` instead. |
| KI-25 | Repository hygiene: about 230 remote branches; tracked files that do not belong (`.backend.pid`, `backend/indooro_server/src/main/java/at/code.zip`, a 10 MB `.psd`); 2084 stale lines in `api/openapi/oasdiff-accepted-breaking.txt`; dead scripts `scripts/orchestrator.js`, `scripts/programB.js`. | Cheap cleanup, separate pull request. |

## 4 Open decisions for the team (agents must not decide these)

| Id | Decision | Affects |
|---|---|---|
| OD-1 | Is the product for the pilot the profile `pilot` (as shipped) or `full`? Recipes, upsell and AR are specified as product behaviour but hidden. | iOS specs, FSD, KI-21 |
| OD-2 | Positioning default: on or off at start (KI-02); which estimator after the measurement day. | positioning changes |
| OD-3 | Does release require a green readiness verdict, and are reachability and readiness problems blocking or advisory (structural layout validation already blocks)? (KI-03) | `admin-platform-management`, `store-layout-management` |
| OD-4 | Upsell without OpenAI: empty result (spec) or deterministic fallback (code)? | `mobile-upsell-quality-gates` |
| OD-5 | Project charter in `README.md` says no live tracking, no customer accounts, no marketing analytics. On-device live positioning, offers and upsell events already stretch it; the parked changes for path analytics and shopping-list sync would break it. Update the charter or drop those changes. | parked changes |
| OD-7 | In profile `full` the upsell request carries the stable local UUID of the shopping list. Is that a customer identifier under the "no customer identifiers" requirement? | `ios-backend-integration` |
| OD-6 | Earlier team decisions TD-1 to TD-5 and later ones in `docs/engineering/backlog.yaml` are still open (beacon registry identity, staged readiness, estimator choice). | changes marked blocked or parked |

## 4b Fixed since the review

- Readiness page link "Produkt suchen" did not carry the store, so the products page asked for a market again (fixed 2026-12-18): the link is now `/admin/next/products/?storeId=<id>&q=<productId>` and `admin-ui/src/ProductsPage.tsx` reads `storeId` from the URL (`readStoreIdParam` in `admin-ui/src/productStore.ts`); test in `admin-ui/tests/browser/readiness.spec.ts`.

## 5 Deliberately not pursued

Do not start these without an explicit decision; each would add scope without moving the pilot.

| Item | Reason |
|---|---|
| New estimators: particle filter, fingerprint radio map, PDR fusion, map matching (4 changes, not started) | No real data to tune or judge them (KI-01). Grid-Bayes already failed its simulated gate. |
| More simulation, sensitivity studies, synthetic store families, lab features | Tooling already exceeds the evidence it can produce. |
| Path analytics (3 changes) and shopping-list sync (2 changes) | Against the project charter (OD-5); no code exists. |
| Android app | Out of scope by team rule; `android/` holds documents only. |
| Typing or extending the legacy static admin | Superseded by `admin-ui`; remove it when the `?legacy=1` fallback is no longer wanted. |
| Further UI quality gates and polish rounds | Existing gates are not all green or gating (KI-10); fix those first. |
| Staged store readiness, commissioning walk, store-list readiness overview | Blocked on OD-3 and on KI-01. |
| Media projects `indooro-motion`, `indooro-ad-v2` | Not product; V2 visual review was rejected on 2026-09-30. Separate effort if wanted. |

## 6 Recommended order of work

1. KI-01 with KI-14: measurement day with a writer that tags recordings; this decides OD-2 and unblocks every positioning change.
2. KI-03, KI-04, KI-05, KI-08: release gate, secrets, branch protection, Keycloak, backups, rate limit. Small, independent, needed before real customers.
3. OD-1 and KI-07: decide the product profile, then wire or park each unwired feature.
4. KI-06, KI-10: make the test signal trustworthy.
5. KI-09, KI-11, KI-12, KI-13: correctness fixes, one small change each.
6. KI-20: split `BeaconManager` only after step 3, guided by `modernize-ios-client-architecture`.
