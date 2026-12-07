## 0. Preconditions

- [x] 0.1 Record the starting state: `cd admin-ui && npm ci --no-audit --no-fund && npm run typecheck && npm test && npx playwright install --with-deps chromium && npm run test:browser` pass; note the result in the PR description.
- [x] 0.2 Re-check the gap: `grep -rn "document.title" admin-ui/src` is empty and `StoreCreatePage.tsx` / `StoreDetailPage.tsx` still render `<small role="alert">` without `aria-invalid`. If another change already did one of them, drop that group and say so in the PR.
- [x] 0.3 Confirm axe knows the 2.2 tag: `cd admin-ui && node -e "const a=require('axe-core');console.log(a.getRules(['wcag22aa']).map(r=>r.ruleId))"` lists `target-size` (axe-core is the dependency of `@axe-core/playwright` 4.14.1; no new dependency). If not, drop `wcag22aa` and the target-size part and report.
- [x] 0.4 Create branch `eng/improve-admin-ui-accessibility` from `eng/integration`; check `docs/engineering/backlog.yaml` shows no other `admin-ui` lane change in progress.

## 1. Page titles (tests first)

- [x] 1.1 Write `admin-ui/src/pageTitle.test.ts` (node:test, flat file so the `npm test` glob finds it): one title per entry of `staffRoutes` (`/admin/next/` prefix as in `candidateNavigationPath`), the four store sub-pages, the five shell states, all titles unique, all end with ` – Indooro Admin`. Expected to fail.
- [x] 1.2 Add `admin-ui/src/pageTitle.ts` per design decision 1 until 1.1 passes.
- [x] 1.3 `admin-ui/src/main.tsx`: effect `document.title = pageTitle(window.location.pathname, state)` where state derives from `loading`, `error.kind`, `access`. No other change in the file.
- [x] 1.4 Playwright in the new `a11y-states.spec.ts` (task 3.2): `await expect(page).toHaveTitle(...)` for stores, regions and the forbidden state.

## 2. Field errors (tests first)

- [x] 2.1 Write `admin-ui/src/formErrors.test.ts`: `fieldProps` with no errors, one error, two errors on a field, unknown field name; ids are stable and contain the form id. Expected to fail.
- [x] 2.2 Add `admin-ui/src/formErrors.ts` (`fieldProps`, `focusFirstInvalid`) until 2.1 passes.
- [x] 2.3 `StoreCreatePage.tsx`: apply `fieldProps` to the six text inputs, give the `<small>` the id and drop its own `role="alert"`, call `focusFirstInvalid` from an effect that runs when `fieldErrors` changes from empty to non-empty.
- [x] 2.4 `StoreDetailPage.tsx`: same for the store data form (line with `["storeCode", "Store-Code", …]`).
- [x] 2.5 Playwright (in `a11y-states.spec.ts`): `POST /api/stores` answers 422 with a field error on `storeCode`; assert `aria-invalid`, `aria-describedby` target text, focus on the input, Name input without attributes; same for `PUT /api/stores/store-1`. Use the error body shape that `admin-ui/src/api/client.ts` maps to `fieldErrors` (read `client.test.ts` for a sample).

## 3. Scan of failure states, 2.2 and reflow

- [x] 3.1 `admin-ui/playwright.config.ts`: `a11y` project `testMatch: "**/a11y*.spec.ts"`, `functional` `testIgnore: ["**/visual/**", "**/a11y*.spec.ts"]`. Verify with `npx playwright test --list --project=functional` that `a11y.spec.ts` and `a11y-states.spec.ts` are absent there and present under `--project=a11y`.
- [x] 3.2 Create `admin-ui/tests/browser/a11y-states.spec.ts`: helper `audit(page, info, state)` (tags 2.1 plus `wcag22aa`, attaches the full axe JSON, compares serious/critical findings with `a11y-known.json`, fails on unlisted and on stale entries), then the states of design decision 3 at 1440 and 390 px, light and dark (`colorScheme`).
- [x] 3.3 Reflow test at 320 x 640 for every `staffRoutes` path except the editor plus the four store sub-pages (design decision 4).
- [x] 3.4 Create `admin-ui/tests/browser/a11y-known.json` as `[]`, run `cd admin-ui && npm run test:browser -- --project=a11y`, and copy each real finding into the file with a one-line reason.
- [x] 3.5 Fix findings that need at most a few lines of CSS or markup in `admin-ui/src/style.css` or the page file (not `src/editor/**`, `BeaconsPage.tsx`, `ProductsPage.tsx`, `CatalogImport.tsx`, `ProductCsvImport.tsx`); remove each fixed entry from `a11y-known.json`. Count of fixed and remaining entries goes into the PR description.

## 4. Specs and docs

- [x] 4.1 `openspec/changes/improve-admin-ui-accessibility/specs/admin-platform-management/spec.md` matches the final behaviour; adjust names if implementation differs.
- [x] 4.2 Add one paragraph to `admin-ui/README.md` (section on browser tests): the `a11y*.spec.ts` pattern and the meaning of `a11y-known.json`. Check first that the README has such a section (`grep -n "test:browser" admin-ui/README.md`).

## 5. Final verification

- [x] 5.1 `cd admin-ui && npm run typecheck && npm run lint && npm test` pass.
- [x] 5.2 `cd admin-ui && npm run test:browser` (functional and a11y projects) passes; `npm run test:visual` is unchanged (no snapshot update; if a CSS fix moves a screenshot, regenerate only through the CI baseline workflow, see `docs/engineering/FACTS.md` on ubuntu-24.04 baselines).
- [x] 5.3 `npx -y @fission-ai/openspec@1.3.1 validate improve-admin-ui-accessibility --strict` passes.
- [x] 5.4 `docs/engineering/backlog.yaml` status updated in the PR. — erledigt durch Merge (Abschluss 2026-12-07)

## 6. Not on Linux

- [ ] 6.1 (Mensch: accessibility lead) Keyboard-only walk through the admin (Tab order, skip link, forms, row menu) in Chrome and Firefox; record deviations as new ideas in the planning queue.
- [ ] 6.2 (Mensch: accessibility lead) Screen reader pass (NVDA or VoiceOver) over titles, field errors and the error states; record the result, do not claim it from automated tests.
