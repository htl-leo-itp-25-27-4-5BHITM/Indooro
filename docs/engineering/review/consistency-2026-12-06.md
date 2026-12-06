# Cross-change consistency: merged vs unmerged (2026-12-06)

Base: `eng/integration` at 9d1dd4b0. Method: merged set from `docs/engineering/backlog.yaml` (status `merged*`), open PRs from the GitHub REST API, grep of `openspec/changes/*` for names and numbers, compared with code, `openspec/specs/shared-api/openapi.yaml`, `recording/README.md` and `channel/README.md`. Fixed: only unmerged changes without an open PR. Changes with an open PR (#366 EP-22, #369 EP-19, #370 EP-23, #371 EP-48, #375 EP-10, #376 EP-55, #378 EP-64, #379 EP-44, #380 EP-42, #381 EP-52, #346 EP-05) and in-progress changes (EP-27) were not edited.

## 1. Flyway numbers

On `eng/integration`: `V1`..`V11`, `V15`..`V21` (`db/migration`, `V12`..`V14` do not exist; `V21__catalog_import_sessions.sql` is EP-15). Reserved by open PRs: `V22__belegplan_import_reports.sql` (#366, EP-22), `V23__audit_log_scope_and_append_only.sql` (#371, EP-48), `V25__layout_publications.sql` (#381, EP-52). No file for `V24`; #379 (EP-44) adds no migration file yet.

| Finding | Where | Action |
|---|---|---|
| `V21__beacon_radio_configuration.sql` hardcoded as "expected", V21 is taken | EP-14 `unify-beacon-registry-identity` design.md:6,29, proposal.md:12, tasks.md:4 | Fixed: `V<next>`, V21 taken, V22/V23/V25 reserved |
| "V20 is the latest", "EP-14 may take V21 first" | EP-18 `add-store-commissioning-walk` design.md:87, proposal.md:33 | Fixed |
| "V20 latest at writing" only as a dated snapshot, file names already `V<next>` | EP-16 tasks.md:5, EP-45 design.md:6 and tasks.md:5, EP-43 design.md:9 and tasks.md:3, EP-46 design.md:7, EP-49 proposal.md:41 | Not changed: harmless, tasks tell the implementer to run `ls ... | tail -3` |
| #371 (EP-48) proposal.md:35 and tasks.md:3 say "latest is V20" but the PR itself ships V23; #381 (EP-52) design.md:73 and proposal.md:14 say "latest is V20" | open PRs | Finding only: refresh the wording at the next push |
| `V24` unassigned; EP-44 expected V26 | | Finding: keep the rule "next free number at merge time (TD-7)"; no hardcoded number anywhere else |

## 2. OpenAPI names (`openspec/specs/shared-api/openapi.yaml`)

Merged: `getOfflinePackageManifest`, `getOfflinePackagePart` (`OfflinePackageManifest`, `OfflinePackageManifestPart`, `OfflineBeaconsPart`, `OfflineCataloguePart`), `postMobileRouteOrder` (`RouteOrder*`), `getRetentionPolicy` (`RetentionResponse`), `restoreStoreLayoutVersion`, `LayoutSaveRequest.importSource` (`LayoutImportSource`), `productKey` on products and `CatalogImportSession*`.

| Finding | Where | Action |
|---|---|---|
| Manifest rule "`bytes` and `count` non-negative" rejects the valid `count: null` of the `layout` part (`OfflinePackageManifestPart.count` is `integer or null`); design said EP-41 "not yet implemented"; beacon `uuid` format (32 hex, no hyphens, `major`/`minor` nullable) not stated | EP-74 `add-ios-offline-store-package-client` design.md:3,24 and D2 | Fixed |
| "if EP-13 added `importSource` merge both" although EP-13 is merged (`LayoutDtos.java:26`) | EP-16 tasks.md:37 | Fixed |
| Route and part names, `truncated`, `format`, `packageVersion` | EP-74, EP-79, EP-80, EP-45 | Match; no change. EP-79 `by-ids` and the offer payload follow EP-44 (#379) and EP-45 itself, not yet in OpenAPI |

## 3. Recording provenance (EP-03, `recording/README.md`)

Rule: `/2` or no session line resolves to `unknown`; file name never influences origin; `unknown` is never measured evidence; the iOS recorder still writes `/2` until task 7.1.

| Finding | Where | Action |
|---|---|---|
| `--assume-measured` upgrades `/2` to measured | EP-18 design.md:22, spec store-commissioning:4,7, tasks.md:45 | Fixed: `/2` always refused, flag removed, field recordings need the `/3` recorder switch |
| Evidence rejected by file name prefix (`synthetic-`, `rehearsal-`), "naming rule of `/2`" | EP-16 design.md:59, spec store-layout-management:78,85-88, tasks.md:13 | Fixed: name is informational; origin decides |
| Lab `DataOrigin` union "not known yet", `real` alias open, no `unknown` | EP-11 design.md:6,29,70,89, tasks.md:5, spec positioning-lab:12 | Fixed: union is `real, synthetic, simulated, external, unknown` (`tools/beacon-lab/src/core/types.ts:26`) |
| Note: EP-16 `FIELD_VERIFICATION` and EP-18 cannot receive real data before the `/3` recorder (EP-03 task 7.1, macOS) | | Finding only |
| No unmerged change uses a `measured` simulator class | | none found |

## 4. Channel model (EP-25, `channel/`)

No unmerged simlab change defines its own path-loss formula. EP-26 and EP-59 reference `channel/`; EP-17, EP-58, EP-60, EP-83 use the simulator `mean_rssi` or the EP-08 signal model without a formula of their own (EP-17 design.md:35 states a coverage probability on top of `mean_rssi`, fine). Fixed stale text: EP-59 design.md:3,7 and proposal.md:7 called EP-25 a plan; EP-26 tasks.md:6 and design.md:91 asked "if merged". Term names (`p1m_dbm`, `path_loss_n`, `sigma_shadow_db`) match `channel/README.md`. EP-59 adds `crowd_shadow` and `carry` through `channel/README.md` and `channel/vectors/crowd-shadow.json`, as EP-25 intends.

## 5. Admin-ui scope (no fix; bundle budget is a team decision)

Budget now (`admin-ui/scripts/bundle-budget.json`): initial JS 425,814 B raw / 125,550 B gzip, total JS 635,000 B raw, CSS 94,019 B raw. Unmerged changes with admin-ui scope and no `check:bundle` task, by number of named admin-ui files: EP-77 `add-admin-path-heatmap-page` (13, has a bundle task), EP-82 `add-admin-form-error-accessibility` (9), EP-54 `add-editor-undo-redo-and-autosave` (8), EP-45 offers (5), EP-24 `add-editor-route-preview` (5), EP-53 `add-beacon-plan-review-ui` (4), EP-66 `add-beacon-inventory-import` (4), EP-50 `unify-api-error-model` (3), EP-49 `add-store-staff-roles` (3), EP-81, EP-16 (editor and readiness pages). With open PRs: EP-55 (13), EP-19, EP-23. EP-13/EP-22 load `pdfjs-dist` lazily by design. Suggest one shared line in the roadmap: each admin-ui change records `npm run check:bundle` and lazy-loads new pages.
