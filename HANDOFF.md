# HANDOFF: Sprint review 3 (MCP server, admin UX, specs and wiki)

Working memory of the orchestrator. Planned 2026-12-16. Replaces the finished iOS map handoff.

**Goal (product state):** On Erik's Mac, with the local stack running, an AI client answers a German question about a demo store by calling Indooro MCP tools and prepares a catalogue correction that a person applies in the admin panel; and the six main admin workflows need clearly less scrolling than before, proven by measurements on the same data.

## Base and limits

- Integration branch: `sprint3/integration`, cut from `origin/review/project-consolidation` (PR 629: consolidated specs and agent wiki, CI green, not merged by the team yet). Package PRs target `sprint3/integration`. The final PR to `main` is opened, never merged.
- No merge to `main`, no deployment, no change to LeoCloud, no real credentials. Only the local stack (`scripts/dev/stack.sh`, `docs/guides/LOCAL_STACK.md`).
- Claude workers only, at most 3 in parallel, Sonnet by default.
- The rule in `docs/agents/KNOWN-ISSUES.md` section 5 against further UI polish is lifted by Erik for package B only. Team decisions OD-1 to OD-7 stay open.

## Findings that shaped the plan

1. Backend runs Quarkus 3.6.0. `quarkus-mcp-server` 1.0.0 already builds on Quarkus 3.20, 1.13.2 on 3.33, 2.1.1 on 3.40. Embedding MCP would force a platform upgrade of the live backend, so MCP becomes a separate adapter.
2. All needed functions exist as REST endpoints with role and scope checks. The adapter needs no backend change.
3. Admin measurements from the existing captures at 1440 px width: products 2610 px high for 12 rows (three stacked buttons per row, import panel always open); readiness 1436 px with findings below the fold; store detail is a single column of seven sections, several screens long. Editor shows the store name twice and wraps its toolbar. Dashboard quick links repeat the navigation.
4. Wiki and spec alignment exist in PR 629. An audit sampled about 115 claims and corrected 10. Package C tests that result; it does not redo it.

## Packages

| Id | Content | Change | Owner files | Depends on |
|---|---|---|---|---|
| A1 | MCP adapter with read tools, tests | `add-admin-mcp-server-poc` 1-3 | `mcp/`, its CI entries | - |
| A2 | Gated import preparation, client proof, demo script | same, 4-5 | `mcp/` | A1 |
| B0 | Stack up, baseline captures and measurements, Impeccable setup and critique | `restructure-admin-workspace-density` 1 | capture script, `PRODUCT.md`, `DESIGN.md` | - |
| B1 | Shell, shared page header, filter bar, table row actions | same, 2 | `admin-ui/src/style.css`, shared components, `main.tsx` | B0 |
| B2 | Store list, store detail, readiness, dashboard | same, 3 | those pages and their tests | B1 |
| B3 | Products, imports, beacons, viewer write controls | same, 4 | those pages and their tests | B1 |
| B4 | Editor chrome | same, 5 | `admin-ui/src/editor/`, `EditorRoute.tsx` | B1 |
| B5 | After-measurement, Linux baselines, regression | same, 6 | snapshots | B2-B4 |
| C1 | Fresh-agent test of the wiki and spec sample audit | none | findings only | - |
| C2 | Fix proven weaknesses | none | `docs/agents/`, `openspec/specs/` status notes | C1, after A and B |

B2, B3 and B4 may not edit `style.css`; page rules go to a page stylesheet. A needed shared rule goes through the orchestrator.

If time or limits run short, cut in this order: B4, C2 extras, A2 write tool. Never cut A1 client proof, B2, B3 or the after-measurement.

## C1 method

Five fresh agents, each with one typical task and only the repository: (1) add a readiness rule, (2) add a field to the mobile store list, (3) explain why a product is not routable and where to fix it, (4) find why a store-viewer sees write buttons, (5) state whether the iOS app shows offers and prove it. Write the expected files and facts before starting them. Record right or wrong answers, files opened, and wrong turns. Then audit about 30 spec or wiki claims that PR 629 did not sample, weighted to admin, readiness, import and beacon specs. Code is not automatically right: classify each mismatch as code defect, stale spec or open decision. Fix only what failed.

## Status

**Final 2026-12-16:** all packages merged into `sprint3/integration`, changes archived, PR #631 to main ready for review (not merged, contains PR 629). Vault note updated (`01 Projects/Schule/Indooro/00 Indooro – Übersicht.md`). Local stack left running with the final admin build (`http://localhost:8080/admin/next/`).


2026-12-16: stack up (project `indooro-dev`, reused existing volumes, `.env` copied from worktree `devstack`), backend via `stack.sh backend` with JDK 21, log `.agent-state/backend.log`.
A1 merged (#630). Draft final PR #631 to main. A2 runs as subagent (session start refused in event turns).
Sessions: A1 `a1-mcp-read` (local_66df5982), B0 `b0-baseline` (local_1c122d45), C1 `c1-wiki-test` (local_f143aa68, results in shared notes folder). Next: A2, B1 after A1/B0 merge.

## Decisions

- Transport stdio for the proof of concept, HTTP with OAuth as documented target (see design of the MCP change).
- The MCP adapter never applies an import, publishes a layout or releases a store. People do that in the admin panel.

### C1 result (2026-12-16)
5/5 fresh-agent tasks right. 36 claims checked: 26 right; wrong: 1 code defect (viewer sees forbidden beacon/product buttons, = B3 task 4.3), 3 stale spec, 5 stale doc, 1 open decision. Details `c1-results.md` in shared notes folder. Spot check by orchestrator: beacon UUID claim confirmed (spec 8-40 chars, code `[0-9a-f]{32}`). C2 fixes after A and B merge.
- Effort: Erik 2026-12-16 wants high effort for all workers and orchestrator (Agent effort=high, sessions set to high).

### Merged / verified (2026-12-16)
- #632 A2 (gate, run.sh, README), #633 B0 (baseline: 1440 height/first row: store-detail 14422/1322, products 3728/886, readiness 1608/908, beacons 2650/528; DEMO-DICHT seed). Note B0: readiness half-height 804 px below viewport 900, target stays, will be reported as measured.
- Orchestrator proof 5.2: fresh `claude -p` with `run.sh` config, German request. Tools: find_unroutable_products, analyze_store_layout. Answer: 9100011 `540/1/1/1`, 9100012 `520/9/1/1`, layout v1 6 shelves, readiness RED; all equal to REST (readiness PRODUCT_NO_SHELF x2, RED, 6 shelves). Declined to guess shelves (correct). Store user -> foreign DEMO-LEER readiness 403 (REST). Non-loopback backend URL -> start refused. Transcript `scratchpad/demo/run1.jsonl` (not in git).
- B1 running as subagent (effort high).
- #634 A3 security hardening merged (independent review: 0 high, 2 medium fixed). #635 B1 merged (PageHeader, FilterBar, RowActions, page CSS hooks; stores first row 529 -> 237). Contract: `docs/agents/admin-ui.md` 6b.
- B2, B3, B4 running as subagents (ports 5183/5184/5185); common brief kept in scratchpad `bcommon.md`. Workers do not commit `open-tasks.md`; orchestrator regenerates after merges.
- Cleanup before end: discard open import sessions b89c1dc3, 06d937fb on DEMO-MITTE.
- #636 B2 merged: store detail 14422 -> 1621, readiness 1608 -> 900 (viewport floor, content ~700), first finding 908 -> 167, dashboard 1194 -> 900. Clicks unchanged. B5 todo: `.table-scroll` shadow uses --surface (overrides in StoresPage.css/StoreDetailPage.css), dead rules `.dashboard-columns` `.quick-links` `.metric`, legacy `.page-intro` `.eyebrow` `.store-filters`, measurement selector for store detail, check `editor-route-preview.spec.ts` type-ahead failure on base.
- #637 B4 merged: editor canvas 1440 +32% (369744 -> 486434 px2), 1920 +12%; one header line from 1380 px. B5 todo: dead style.css rules .editor-route-header, .editor-release-note; measurement script lacks editor support; 'Vorschau & Versionen'/'Store-Detail öffnen' look like text, not buttons.
- #638 B3 merged: products 3728 -> 1725 (46 %), first row 886 -> 307; beacons 2650 -> 1825, first row 528 -> 269; CSV import 3 clicks before/after; viewer write controls hidden (mock test, no viewer user on local stack). B5 todo also: measure script csv step must click 'CSV-Import'; seed categories odd (Aepfel in Körperpflege) = demo data only.
- #639 C2 merged: 8 of 10 C1 errors fixed (status notes, no requirement text changed), 1 fixed by code (#638), 1 team decision (category bulk import).
- Independent admin review: 0 high, 1 medium (store-editor/viewer lost audit entries >5), 7 low. B6 fixes 1-6, 8 (running). Finding 7 (dashboard quick links removed) accepted as deliberate.
- #640 B6 merged: review findings 1-6, 8 fixed. CSV import clicks to chooser: baseline 3, now 2. a11y specs after last small edit only via CI on #631.
- CI: admin-e2e hit Maven Central 429 on 3 heads (40bc2b0a, 834dfa03, 5300e188); reruns. Infra, not code; noted for final PR.
- #641 B5 merged (after-measurement `measurements/RESULT.md`, CSS cleanup, 50 Linux baselines from run 49765542999). CSV import missed target (4 vs 3 clicks) after #640 -> B7 restores one-click path (running).
- Orchestrator walk 6.3 (2026-12-16, Playwright, real backend, http://localhost:8080/admin/next/; note: 127.0.0.1:8080 fails Keycloak redirect_uri): admin light+dark: store detail -> readiness -> product search -> edit; beacon assign select (6 free); products CSV panel; store detail -> editor. store-manager (indooro-store): sees only DEMO-MITTE, products and beacons pages OK. Pre-existing (not changed): readiness "Produkt suchen" link carries no store, products page then asks for the market.
- Demo import sessions 06d937fb, b89c1dc3 discarded via REST.

## Follow-up 2026-12-18 (owner request)

Owner asked: MCP must do everything without the admin UI; fix security concerns; Impeccable before/after; decide and do open items.

- #644 MCP write tools: `INDOORO_MCP_WRITE_LEVEL` off/edit/full, 25 write tools, full tools and import apply two-step with one-time token. Fresh `claude -p` built store TEST-ERIK (category, 3 products, 3 beacons, layout v2, readiness GREEN, released) via MCP only.
- #645 store-viewer demo account `indooro-viewer`, readiness link carries store, category bulk import built, iBeacon 32-hex UUID requirement; task 6.3 walked. `stack.sh init` appends missing generated secrets to old `.env`.
- #646 rendered Impeccable scan (light 25/16/12, dark 26/17/8), dark placeholder contrast fix, `LegacyDocumentGuard` on admin bulk and import apply.
- Archived: `2026-12-18-extend-admin-mcp-write-tools`, `2026-12-18-align-beacon-uuid-rule`, `2026-12-18-guard-legacy-documents-in-bulk-and-import-writes`.
- Linux visual baselines regenerated (run 50271393953).
- Decisions: no LeoCloud deployment (AGENTS.md rule 6, team decision); product import stays CSV only.

## Final 2026-12-18 (owner request: finish, deploy, team guide)

Owner asked in chat to finish the sprint, merge to `main`, deploy and write a guide for the team (he is absent at the review). This replaces the earlier "no LeoCloud deployment" decision.

- #647–#652 merged into `sprint3/integration` (skill, store detail and release warning, confirm dialog and sidebar groups, clarify/polish with Impeccable 0 findings, OpenAPI access classes, legacy guard on `POST /api/products/bulk`). CI races in the confirm test helper fixed (`363ee73b`, `4f19effa`).
- #631 squash-merged to `main` as `2e4fd7e`; all `main` workflows green after one rerun (GitHub runner outage on checkout).
- LeoCloud rollout `:2e4fd7e` (image only; no migration, manifest or realm change). Backup, smoke result and rollback point in `docs/pilot-readiness/operations/RELEASES.md`. MCP adapter not deployed.
- Team guide: `docs/guides/SPRINT_REVIEW_3.md`, linked from `README.md`.
- Open for humans: browser login on the live admin; online credentials for the team come from Erik; KI-26 backend copy.
