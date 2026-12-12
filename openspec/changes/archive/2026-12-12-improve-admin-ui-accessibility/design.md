## Context

Existing, not repeated: `a11y.spec.ts` (axe on every route and the dialog, menu and editor states), `accessibility.spec.ts` (skip link, current item, contrast of four shared selectors), `editor-*accessibility*.spec.ts`, `editor-keyboard-matrix.spec.ts`, `page-states.spec.ts` (state behaviour, not axe), recipe drawer focus trap (`RecipesPage.tsx`, `handleDialogKeyDown`), `RowMenu.tsx` (native popover, Escape returns focus), `:focus-visible` and `forced-colors` rules in `style.css`. The admin is a multi-page app: each navigation is a full page load (`<a href>` in `main.tsx`), so no route-change focus handling is needed and none is added.

## Goals / Non-Goals

Goals: distinct page titles; consistent field-error association and focus on failed save for the two store forms; axe on failure states; WCAG 2.2 AA target size; 320 px reflow; a shrinking list of known findings.

Non-goals: editor (own lane), catalogue and beacon pages (own lanes), changing the existing gate severity, manual assistive technology tests, redesign.

## Decisions

1. **Titles from one pure function.** `pageTitle(pathname: string, state: "loading" | "ready" | "forbidden" | "missing" | "unauthorized" | "profile-error"): string`. Pathname rules mirror the `window.location.pathname.includes(...)` chain in `main.tsx` (order matters: `/stores/new`, `/stores/anchors`, `/stores/detail`, `/stores/readiness` before `/stores`). Titles: Dashboard, Regionen, Stores, Store anlegen, Store-Details, Readiness, QR-Anker, Beacons, Produkte, Kategorien, Rezepte, Layout-Editor, Suchindex, Diagnose, Zugänge; format `<Titel> – Indooro Admin`. Alternative: a `title` field on `StaffRoute` in `routes.ts`. Rejected: `routes.ts` has no entries for the sub-pages (new, detail, readiness, anchors) and EP-48 edits it. The unit test over `staffRoutes` still forces a title for every new route.
2. **Field errors.** `fieldProps("store-create", "name", fieldErrors)` returns `{ id, "aria-invalid": true | undefined, "aria-describedby": "store-create-name-error" | undefined }`; the error element is `<small id="store-create-name-error">` (no own `role="alert"`; the form summary already has it). After a failed save `focusFirstInvalid(form)` focuses the first `[aria-invalid="true"]` in DOM order, after React committed the errors (effect keyed on the error object, not a timeout). Alternative: error summary list with links (GOV.UK pattern), rejected as too large for one session; the single `role="alert"` summary stays.
3. **State scan.** `a11y-states.spec.ts` reuses the route-mock approach of `a11y.spec.ts` (its `mockRoutes` is local to that file; the new file copies the small `audit` helper and imports `mockVisualApi` from `tests/browser/visual/fixtures.ts` instead of copying the fixtures). States: `/api/admin/me` 403 (forbidden), 401 on `/api/admin/me` (session expired, shell state "unauthorized"), unknown path (not found), delayed `/api/admin/me` (shell loading state), 500 on `/api/stores` (error with retry), 422 with `fieldErrors` on `POST /api/stores` and `PUT /api/stores/store-1` (validation). Tags: 2.1 set plus `wcag22aa`. Gate: serious and critical, same as the existing requirement, minus entries in `a11y-known.json`.
4. **Reflow.** Viewport 320 x 640, each route of `staffRoutes` except the editor: `document.documentElement.scrollWidth <= document.documentElement.clientWidth`. Elements that scroll inside their own container (`.table-scroll`, see `DataTable.tsx`) are allowed because the page itself does not scroll.
5. **Known findings.** `a11y-known.json`: `[{ "route": "/admin/next/beacons/", "rule": "target-size", "reason": "…", "since": "2026-12" }]`. Test compares found (route, rule) pairs, serious and critical for 2.1 rules, any impact for `target-size` (axe reports it as serious), with the list: unexpected finding fails; listed but absent fails with "remove from a11y-known.json". Alternative: `test.fail()` per case, rejected because it hides new findings in the same route.
6. **Config.** `a11y` project `testMatch: "**/a11y*.spec.ts"`, `functional` `testIgnore: ["**/visual/**", "**/a11y*.spec.ts"]`. `a11y-known.json` is not matched by either.

## Data shapes

`a11y-known.json`: array of `{ route: string, state: string, rule: string, reason: string, since: string }`, unique on (route, state, rule). `state` is the scanned state (`forbidden`, `session-expired`, `not-found`, `loading`, `list-error`, `validation-create`, `validation-detail`, `ready`); one test per state scans all viewports and colour schemes, so the stale check is exact. `fieldProps` input: `Record<string, string[]>` (the `ApiClientError.fieldErrors` shape already used in both pages).

## Error cases

Unknown pathname: title "Seite nicht gefunden". Empty or missing `fieldErrors`: no attributes. Two errors on one field: joined with a space, as today. A form re-render after the first focus does not steal focus again (focus only on the transition from no errors to errors).

## Risks

- `target-size` may report many findings on dense tables and the editor toolbar; the known-findings file bounds the effort, the number is reported in the PR.
- axe results differ between Chromium versions; Playwright is pinned (1.60.0) and CI uses the pinned `ubuntu-24.04` runner.
- Conflicts on `main.tsx`, `StoreDetailPage.tsx`, `StoreCreatePage.tsx` (see proposal); each edit here is small and local.

## Migration

None. No data, API or storage change.

## Open questions for the team

- Title wording and language (German, format `<page> – Indooro Admin`) and whether the store name belongs in the store-detail title.
- Follow-up change for `BeaconsPage.tsx`, `ProductsPage.tsx`, `CategoriesPage.tsx` field-error association after EP-14 and EP-15 merged (not queued by this change).
- Whether `wcag22aa` findings should become a hard gate (moving the known-findings file to empty) before the pilot, and who runs the manual screen reader pass (task 6.3).
