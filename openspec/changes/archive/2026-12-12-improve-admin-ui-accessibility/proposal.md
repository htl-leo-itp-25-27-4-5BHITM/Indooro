## Why

The React admin (`admin-ui/`) already has a WCAG gate: `tests/browser/a11y.spec.ts` runs `@axe-core/playwright` (tags `wcag2a`, `wcag2aa`, `wcag21a`, `wcag21aa`, serious and critical fail) on every staff route in light and dark at 1440, 768 and 390 px, plus mobile menu, row menu, stacktrace and dialog states. The requirement "Admin UI accessibility violations fail CI" in `openspec/specs/admin-platform-management/spec.md` describes it, and `accessibility.spec.ts` (skip link, `aria-current`, contrast), `editor-accessibility.spec.ts` and `editor-keyboard-matrix.spec.ts` (editor keyboard paths), `page-states.spec.ts` (loading, empty, 500/403/404/network states) and `rebuild-admin-platform` task 2.6 cover the rest. `fix-admin-dashboard-contract-drift` added dialog roles and focus handling for the recipe drawer. `improve-ios-accessibility` is iOS only. This change does not repeat any of that.

What is left, verified in the code:

- **Every page has the same title.** `admin-ui/index.html` sets `<title>Indooro Admin</title>` and nothing in `admin-ui/src` writes `document.title` (grep: no match). WCAG 2.4.2 (Page Titled) is met formally, so axe's `document-title` rule stays green, but a screen reader user cannot tell the 15 pages apart in the tab or window list or in history.
- **Field errors are not tied to their fields.** `StoreCreatePage.tsx` and `StoreDetailPage.tsx` render server field errors as `<small role="alert">` inside the label, with no `aria-invalid`, no `aria-describedby`, and no focus move after a failed submit (among page files, `.focus()` appears only in `RecipesPage.tsx` and `AccessAssignmentsPage.tsx`; `main.tsx` uses it for the shell menu). `RegionsPage.tsx` already does it right (`aria-invalid` plus `aria-describedby`), so the pattern is inconsistent, not unknown.
- **The axe scan never sees a failing state.** `a11y.spec.ts` asserts `getByRole("alert")` has count 0 before scanning, so the error, forbidden, session-expired, not-found and server-validation states (which are exactly the states with live regions and recovery buttons) are never scanned. Form dialogs are scanned only empty.
- **WCAG 2.2 AA and reflow are not covered.** The scan uses 2.1 tags only (no `wcag22aa`, so no `target-size` rule, 2.5.8) and the smallest width is 390 px, so 1.4.10 Reflow (320 CSS px, no horizontal page scroll) is untested for the shell and all non-editor pages.

## What Changes

- New pure module `admin-ui/src/pageTitle.ts`: `pageTitle(pathname, state)` returns a distinct German title per route and per shell state ("Stores – Indooro Admin", "Zugriff verweigert – Indooro Admin"). `main.tsx` sets `document.title` in an effect. Unit tests cover every entry of `staffRoutes` plus the extra routes.
- New helper `admin-ui/src/formErrors.ts`: `fieldProps(formId, name, errors)` returns `aria-invalid` and `aria-describedby` (id of the error element) and `focusFirstInvalid(form)`; used by `StoreCreatePage.tsx` and `StoreDetailPage.tsx` (error element gets the id, `role="alert"` stays on the summary, not on every `<small>`). Focus moves to the first invalid field after a failed save.
- New Playwright file `admin-ui/tests/browser/a11y-states.spec.ts` in the existing `a11y` project: axe (2.1 tags plus `wcag22aa`) on error, forbidden, session-expired, not-found, loading, server-validation (store create and store detail) states; Reflow check at 320 px (`documentElement.scrollWidth <= clientWidth`, editor route excluded, canvas is exempt under 1.4.10) for all non-editor routes; unique-title check per route.
- New known-findings file `admin-ui/tests/browser/a11y-known.json`: each entry is route, rule id, reason. The spec fails on a new finding and also when a listed finding no longer occurs (ratchet), so the list can only shrink. Findings that need more than a few lines of CSS are listed, not fixed here.
- `playwright.config.ts`: the `a11y` project matches `**/a11y*.spec.ts` and the `functional` project ignores the same pattern.
- Defines lane `admin-ui` in `docs/engineering/backlog.yaml` (admin-ui pages outside the editor and catalogue pages).

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-platform-management`: three ADDED requirements (page titles, field error association and focus, accessibility scan of failure states, 2.2 target size and 320 px reflow). The existing requirement "Admin UI accessibility violations fail CI" is not changed.

## Impact

- Files: `admin-ui/src/pageTitle.ts` (+ `pageTitle.test.ts`), `admin-ui/src/formErrors.ts` (+ `formErrors.test.ts`), `admin-ui/src/main.tsx` (one effect), `admin-ui/src/StoreCreatePage.tsx`, `admin-ui/src/StoreDetailPage.tsx`, `admin-ui/src/style.css` (only if a target-size or reflow finding is fixed), `admin-ui/tests/browser/a11y-states.spec.ts`, `admin-ui/tests/browser/a11y-known.json`, `admin-ui/playwright.config.ts`.
- API, migrations, dependencies: none. `@axe-core/playwright` 4.14.1 is already pinned in `admin-ui/package.json`; task 0.3 checks that its bundled axe-core knows `wcag22aa` and `target-size`.
- Dependencies by EP id: none hard. Soft: EP-23 (`add-editor-bulk-editing-and-templates`, extends the axe helper pattern in the editor specs, no shared file), EP-48 (`add-admin-audit-log`, adds an admin page and a `routes.ts` entry; its page needs a title entry, which the unit test over `staffRoutes` will demand), EP-14 and EP-15 (see below).
- Shared files that can conflict: `main.tsx` (also named in tasks of `add-admin-audit-log`, `add-offers-and-promotion-placements`, `add-store-staff-roles`), `StoreDetailPage.tsx` and `StoreCreatePage.tsx` (named by `add-staged-store-readiness`, `add-store-staff-roles`, `add-store-release-gate`), `style.css`, `playwright.config.ts`. Rebase on whichever merges first.
- Cloud class 1 (everything runs on Linux with the existing Playwright setup).
- NOT in the change: `admin-ui/src/editor/**` (lane `editor`, own keyboard and axe specs exist), `BeaconsPage.tsx` (EP-14 unify-beacon-registry-identity) and `ProductsPage.tsx`, `CatalogImport.tsx`, `ProductCsvImport.tsx` (catalog lane, EP-15): their missing `aria-describedby` is listed as a follow-up in design.md. No manual screen reader testing (`(Mensch: …)` task 6.3 records it as open), no contrast redesign, no change of the existing severity gate (serious and critical), no customer web (`web-quality/`), no iOS.
