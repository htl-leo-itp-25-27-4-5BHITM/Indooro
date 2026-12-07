## Why

Several living documents state things the code no longer does, or point at files that do not exist. Operators and new team members follow them. Evidence (audit `docs/engineering/audit/02-positioning-lab-and-field-tools.md` lines 15, 150, 195, 259; `03-backend-and-digitalization.md` lines 252, 337 item 9; `04-tests-ci-openspec.md` lines 176, 212), each re-verified against the repository:

- `docs/pilot-readiness/operations/STORE_DATA_ENTRY.md` lines 76 and 302 say `BEACON_STANDARD.md` "existiert noch nicht" and tell the reader not to configure beacons. The file exists (`docs/pilot-readiness/hardware/BEACON_STANDARD.md`, 99 lines).
- `docs/pilot-readiness/kit/spar-markt/README.md` line 15 says beacons can only be assigned one by one ("25 × Zuweisen", about 3 minutes). `admin-ui/src/BeaconsPage.tsx` has selection checkboxes, "Auswahl zuweisen an" and `assignBeaconsToStore` (one confirmation, a per-beacon `POST /api/beacons/{id}/assign` loop).
- `tools/beacon-lab/docs/IOS_INTEGRATION_SPEC.md` line 3 says the app side "erfolgt in einem separaten PR". `indooro-recording/2` is implemented and archived as `openspec/changes/archive/2026-11-27-extend-navigation-recording-metadata`.
- `tools/beacon-lab/docs/TESTING.md` lines 7 and 8 state "521 Tests in 47 Dateien" and "23 Tests"; the audit counted 530 tests in 48 files. Hard-coded counts rot with every commit.
- `docs/ui-quality-gates.md` line 95 names `scripts/check-bundle-budget.mjs` and `scripts/bundle-budget.json`; the files are `admin-ui/scripts/…` and `pilot-showcase/scripts/…`.
- `docs/PROJECT_HANDOVER.md` line 55 and `docs/v1-production-history.md` line 11 name `scripts/generate-audio.mjs`; the file is `indooro-motion/scripts/generate-audio.mjs` (line 44 of the handover is correct).
- `docs/pilot-readiness/hardware/BEACON_STANDARD.md` line 67 and `CHECKLIST_GROSSER_RAUM.md` call `openspec/changes/add-beacon-placement-planner/` "geplant"; it is archived as `2026-10-18-add-beacon-placement-planner` and `PLANNER.md` exists. `POSITIONING_DECISION.md` line 9 and `kit/testprotokoll.md`, `evaluation/METHOD.md` point at `openspec/changes/compare-positioning-pipelines/` and `…/add-pilot-study-mode/`, which are archived under `openspec/changes/archive/2026-11-27-…` and `2026-10-18-…`.
- `docs/pilot-readiness/hardware/PARAMETER_ANALYSIS.md` names `swift/indooro-EinkaeuferFinal/indooroApp/Utilities/StabilizedNavigationConfig.swift`; the file lives in `Packages/IndooroKit/Sources/IndooroNavigation/`.
- `docs/pilot-readiness/team/STATUS.md` is a snapshot of 2026-10-18 with test counts that no longer hold, and nothing says so.

Nothing stops the next drift: a scan of the living docs finds 306 backticked repository paths, of which about 15 are wrong after resolving relative names (the rest are relative references or branch names). No CI job looks at documentation.

## What Changes

- Fix the documents listed above (text only, German stays German). Test counts are replaced by the command that produces them. Stale snapshots get a one-line banner instead of a rewrite.
- New dependency-free checker `scripts/docs/check-doc-references.mjs` (Node 22, no packages): for a fixed list of living documents it verifies that every relative Markdown link target exists and that every backticked token that looks like a repository path exists (resolved against the repository root, the document's directory and its ancestors; `path:line` and `path::symbol` suffixes stripped; globs, placeholders and URLs skipped).
- Checker configuration `scripts/docs/doc-reference-check.json`: `include` globs, `exclude` globs (historical records such as `docs/pilot-readiness/02_BRANCH_ANALYSIS.md`, `docs/engineering/review/**`) and `allow` entries `{doc, token, reason}` for tokens that are not paths (branch names, planned files). Every allow entry needs a reason; the checker fails on an allow entry that no longer matches anything.
- New workflow `.github/workflows/docs-check.yaml` (own file, same pattern as `spatial-model.yaml`) running the checker and its unit tests on pull requests that touch documentation or the checker.
- No product code, no API, no migration.

## Capabilities

### New Capabilities

- `documentation-integrity`: living documents reference only existing repository paths, and a CI check enforces it.

### Modified Capabilities

- None. (`project-overview` "Legacy documentation is audit input, not runtime truth by itself" is not changed.)

## Impact

- Files: `docs/pilot-readiness/{operations/STORE_DATA_ENTRY.md, kit/spar-markt/README.md, hardware/{BEACON_STANDARD,CHECKLIST_GROSSER_RAUM,POSITIONING_DECISION,PARAMETER_ANALYSIS}.md, evaluation/METHOD.md, kit/testprotokoll.md, team/STATUS.md}`, `docs/{ui-quality-gates,PROJECT_HANDOVER,v1-production-history}.md`, `tools/beacon-lab/docs/{IOS_INTEGRATION_SPEC,TESTING}.md`; new `scripts/docs/*`, `.github/workflows/docs-check.yaml`.
- Lane: `docs` (new; added to `backlog.yaml` with this change). Shared files that can conflict: none of the other backlog changes edit these documents; `.github/workflows/ci.yaml` is not touched (EP-28 owns it).
- Dependencies: none (EP id). Soft: EP-28 (CI) only for naming; no ordering.
- Cloud class 1 (Linux, Node only).
- NOT in the change: `openspec/changes/add-store-scoped-catalog/tasks.md` 4.3 ("iOS sends no storeCode", stale per `ProductSearchStore.swift:51`) belongs to an existing change of other people that this program never edits; it is named as an open question in `design.md` for the team. The broken `generate:samples` script in `tools/beacon-lab/package.json` is removed by EP-11 (`extend-positioning-lab-for-benchmarks`). Java versus Swift anchor blocking is code, owned by EP-02 and EP-12. Rewriting historical documents. Spell checking, prose style, external URL checks. Contradictions between OpenSpec specs and code (iOS spec drift is `fix-ios-contract-and-spec-drift`).
