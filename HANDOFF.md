# HANDOFF: polish-platform-consistency (final)

Goal: make every Indooro platform polished, consistent and production-ready. OpenSpec change `polish-platform-consistency`, archived as `openspec/changes/archive/2026-11-25-polish-platform-consistency/` (specs applied to `openspec/specs/`).

## Merged PRs

| Package | PR | What changed |
|---|---|---|
| P0 OpenSpec change | #228 | Proposal, design (contracts D1-D4, ownership), spec deltas, tasks |
| P1 Backend 201 + Location | #231 | Create POSTs answer `201 Created` + `Location` + empty body; upserts 201/204 + `Location`; GET for every target; tolerant admin client and legacy admin; OpenAPI, httpyac, backend tests |
| P2 Admin pages and tables | #232 | Store create lands on store detail; shared `DataTable`; unified buttons, German copy, loading/empty/error states |
| P2 follow-up | #236 | Codes and ids stay on one line in tables |
| P3 Layout editor | #234 | Editor fills the viewport; canvas and panels scroll internally |
| P4 iOS sweep | #235 | Truncation, Dynamic Type, safe-area, German copy; map labels, hint, subtitle, rounded clip |
| P5a Pilot showcase | #233 | Layout and copy at 375/768/1440 px |
| P5b Legacy web + Android docs | #229 | `app/` marked legacy (not deployed); Android contract doc updated |
| P6 Customer web + landing | #230 | Landing copy, focus, mobile spacing; customer map labels not clipped |
| P7 Admin responsive | #238 | 390/768 px layouts, menu instead of sidebar, single h1, compact beacon actions |
| P7 follow-up | #240 | Stacked card tables on phones |
| P8 Browser tests | #237 | Playwright suite green, polish contract assertions |
| P8 follow-up | #239 | CI jobs `admin-ui-browser` and `pilot-showcase-browser` (lint, typecheck, Playwright) |
| CI Maven retry | #241 | `build-and-push` retries Maven Central HTTP 429/503 (resolver retry + up to 3 reruns with `-U`) |
| Admin spec race | #242 | Exact create-button locators (empty-state "Ersten Beacon anlegen" made the locator ambiguous) |
| Showcase CI stability | #243 | Functional specs run with reduced motion; tour spotlight NaN rect fixed |

## Decisions
- D1: create = 201 + Location + empty body; upsert = 201 create / 204 update, both with Location; action endpoints unchanged.
- D2: clients read only path and query of `Location` (same-origin behind the proxy) and still accept a JSON body.
- Browser CI jobs pin `ubuntu-24.04` because Playwright 1.60 cannot install Chromium on Ubuntu 26.04.
- `app/**` is not deployed; served static web lives in `backend/indooro_server/src/main/resources/META-INF/resources/`.

## Remaining limits
- iOS 26.2 simulator runtime is not installed on the dev Mac: `xcodebuild` build/test ran only in CI. iOS screenshots come from iOS 18.6 simulators (iPhone SE 3, iPhone 16 Pro).
- Not simulator-verified on iOS: AR, camera scanner, permission banner, upsell sheet, study mode, list transfer sheets. The 16 Pro map screenshot predates the final grid clip.
- The 201 + Location contract is not yet deployed to LeoCloud; admin web and backend should roll out together (the clients are tolerant, so order does not matter).
- Integration on main `3b8b5480`: admin-ui typecheck, lint, 260 unit tests, build green; Playwright 238/238 on rerun (first full run had one failure in `beacons.spec.ts:11`, which passed 3x in isolation and in the full rerun: root cause fixed in #242); pilot-showcase 166 tests and build green.

# HANDOFF: add-ui-quality-gates (archived)

Overview of all UI rework per platform: [docs/polish/OVERVIEW.md](docs/polish/OVERVIEW.md).

Goal: guard the redesign with automated quality gates: visual regression (A), accessibility (B), shared design tokens (C), loading/empty/error states (D), dark mode (E) and bundle budgets (F). OpenSpec change archived as `openspec/changes/archive/2026-11-29-add-ui-quality-gates/` (specs applied to `openspec/specs/`, including the new `ui-quality` spec).

## Merged PRs

| Package | PR | What changed |
|---|---|---|
| OpenSpec | #250, #256 | Proposal and spec deltas; archived two verified changes and reconciled task status |
| CI minutes | #246 | `changes` path-filter job, per-PR concurrency cancel, draft PRs skip heavy jobs |
| A Visual regression | #249, #248, #252 | Playwright `toHaveScreenshot` for customer web + landing, pilot showcase (108 baselines), admin UI (42 baselines); Linux-only baselines |
| A Baseline tooling | #257 | `visual-baselines.yaml` workflow, `scripts/visual-baselines.sh`, `docs/visual-baselines.md`; editor canvas `contain: size` fixes the flaky 768 px screenshot |
| B Web accessibility | #249, #254, #251 | axe-core 4.14.1 (wcag2a/aa, wcag21a/aa), serious and critical findings fail, light and dark theme |
| B iOS accessibility | #247 | XCUITest `performAccessibilityAudit()` on main screens; runs in `ios-a11y-audit.yaml` (nightly 02:30 UTC + manual), skipped in PR `swift-tests` |
| C Design tokens | #255, #253 | `design-tokens/tokens.json` (DTCG) generates CSS vars `--ind-*`, TS and `IndooroTokens.swift`; `--check` in the contract job catches stale output |
| D States | #258 | Shared loading, empty and error states |
| F Performance | #259 | Bundle budgets (`check-bundle-budget.mjs`, +10 % headroom); admin routes lazy-loaded (initial gzip JS −27 %) |
| E Dark mode | #260, #263 | Dark token aliases, `[data-theme=dark]` + `prefers-color-scheme`; admin header has a compact icon switch "Darstellung" (Hell/Dunkel/System); showcase and customer web follow the OS (no selector) |
| B iOS audit triage | #261, #266, #267, #271 | Real fixes (palette contrast, Dynamic Type, wrapping) and narrow, documented exclusions; audits for recipes, tour and dialog states; task 2.8 closed |
| Verification | #265, #268 | Documented gates; 768 px a11y coverage, full axe reports kept as CI artifacts |
| C Token integration | #269, #270 | Customer web and iOS use the generated tokens for all exact matches |
| iOS copy and labels | #274 | Umlauts, VoiceOver labels for map, stop markers and tour panel; Dynamic Type verified up to AXXXL (modernize-ios-client-architecture 12.2-12.4) |
| iOS simulator evidence | #275 | Token parity `8bab3863` vs `9af1309e`: 24 pairs pixel identical (`docs/polish/ios-tokens/`); captures and fixes for upsell, permission banner, study mode, transfer sheets, store map (`docs/polish/ios-screens/`) |

## Decisions
- Visual baselines are Linux-only and generated in CI (no Docker on the dev Mac). Refresh: run `scripts/visual-baselines.sh <project> [ref]`, review the diff, commit. Never refresh baselines to hide an unintended change.
- iOS accessibility audits are not a PR gate: they run nightly and on demand (`gh workflow run ios-a11y-audit.yaml -f ref=<branch>`) and upload the xcresult as artifact `ios-a11y-audit`.
- Audit exclusions only for reproduced false positives, matched by screen, issue type and exact element; each cites the run and screenshot evidence.
- The repository is public, so GitHub Actions minutes are free; #246 still keeps CI fast.
- Light theme output stays byte-identical to the pre-dark-mode tokens.

## Remaining limits
- Map overlay text stays capped at `.xxxLarge` on purpose; the audit reports this as partial Dynamic Type support.
- #273 merged 2026-12-05 (dark appearance and rename alert audits; PR UI tests green after reverting the planning top-inset layout and the app-wide tint, found by CI bisect PRs #278–#280). The iOS audit is still red (product-search and settings `Fertig` contrast, two evidence tests); follow-up `codex/ios-audit-rest` finishes `extend-ios-ui-verification` 1.3/1.4, then archive the change.
- #282 merged 2026-12-05: settings `Fertig` contrast, settings VoiceOver modal scope, product-search evidence fixed, audit timeout 90 min. Audit still red (run 47481157228): planning (light/dark/empty) and light settings nil-element contrast from list text under the floating tab bar, plus recipe metadata below the tab-bar boundary in testZ. Opaque tab-bar appearance did not help and was dropped. No exclusions added. Next: fix the tab-bar overlap on the planning list (bottom content margin or safe-area inset that keeps the search field and `Einplanen` reachable for the UI tests), then tick 1.3/1.4 and archive `extend-ios-ui-verification`.
- Simulator: Xcode 26.3 cannot drive iOS 18.6 simulators for UI tests; use an iOS 26.3.1 device (`Indooro-Parity`).
- Not verified on a simulator: AR, camera scanner, the "Bluetooth ist aus" banner variant (code review only).
