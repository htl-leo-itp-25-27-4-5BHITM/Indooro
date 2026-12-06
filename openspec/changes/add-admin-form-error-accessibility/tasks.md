## 0. Preconditions

- [ ] 0.1 Confirm EP-55 `improve-admin-ui-accessibility` is merged: `ls admin-ui/src/formErrors.ts admin-ui/tests/browser/a11y-states.spec.ts admin-ui/tests/browser/a11y-known.json` all exist and `grep -n "export function fieldProps\|export function focusFirstInvalid" admin-ui/src/formErrors.ts` finds both. If not, stop (do not copy the helper).
- [ ] 0.2 Starting state: `cd admin-ui && npm ci --no-audit --no-fund && npm run typecheck && npm test` pass; `npx playwright test --project=functional --trace off tests/browser/beacons.spec.ts tests/browser/products.spec.ts tests/browser/categories.spec.ts` pass (Chromium is preinstalled in the cloud, do not run `playwright install`). Record counts in the PR description.
- [ ] 0.3 Re-check the gap by name: `grep -n "aria-describedby" admin-ui/src/BeaconsPage.tsx admin-ui/src/ProductsPage.tsx admin-ui/src/CategoriesPage.tsx` is empty and `grep -c 'small role="alert"' admin-ui/src/BeaconsPage.tsx admin-ui/src/ProductsPage.tsx` is above 0. If a merged change (EP-14, EP-21, EP-44) already did part of it, drop that part and say so in the PR.
- [ ] 0.4 Branch `eng/add-admin-form-error-accessibility` from `eng/integration`; `docs/engineering/backlog.yaml` shows no other `admin-ui` lane change in progress; check open PRs on `BeaconsPage.tsx` and `ProductsPage.tsx` via `gh api 'repos/htl-leo-itp-25-27-4-5bhitm/indooro/pulls?state=open&per_page=100'` and rebase on them when they merge first.

## 1. Pure helpers (tests first)

- [ ] 1.1 Write `admin-ui/src/formErrorGroups.test.ts` (node:test): `groupProps` with own error only, group error only, both (own id first), neither (both attributes undefined), unknown field; `splitFieldErrors` with all known, one unknown, empty; `errorSummary(1)`, `errorSummary(3)`, `errorSummary(0)` (empty string). Expected to fail.
- [ ] 1.2 Add `admin-ui/src/formErrorGroups.ts` (design decisions 1, 2, 4) until 1.1 passes. Ids follow EP-55: `<formId>-<field>-error`.
- [ ] 1.3 Create `admin-ui/src/CategoriesPage.test.ts` with tests for `validateCategoryDraft` (empty, "0", "1000", "3.5", "310", empty name, whitespace name, 181 characters, valid) first; then export `validateCategoryDraft` from `CategoriesPage.tsx` (task 3.2).
- [ ] 1.4 Add cases to `admin-ui/src/BeaconsPage.test.ts`: for each `validateBeaconDraft` result with `identity` set, a pure helper `beaconInvalidFields(errors)` (new export of `BeaconsPage.tsx`) lists `uuid`, `major`, `minor` in document order; with only `beaconCode` it lists `beaconCode`. Add to `admin-ui/src/ProductsPage.test.ts`: `splitFieldErrors` with the product known-field list and a `storeId` key.
- [ ] 1.5 `cd admin-ui && npm test` fails only on the missing exports.

## 2. Beacons

- [ ] 2.1 `admin-ui/src/BeaconsPage.tsx` (form block of `beacon-form-title` and `saveBeacon` only): ref on the form; `groupProps` for UUID, Major, Minor and `fieldProps` for Beacon-Code and Notizen; `<small id=...>` without `role="alert"`; the `identity` message element gets `id="beacon-form-identity-error"` and no own `role="alert"`; summary via `errorSummary` on client validation failure; server field errors through `splitFieldErrors` (unknown keys appended to `formError`); effect calling `focusFirstInvalid(form)` when the error object changes to a non-empty one.
- [ ] 2.2 Extend `admin-ui/tests/browser/beacons.spec.ts`: new test "beacon form ties errors to fields" (empty code, Major without Minor, then a mocked 422 with `fieldErrors`): attributes, focus, `getByRole("alert")` count 1, UUID/Major/Minor describedby contains the identity id.
- [ ] 2.3 `cd admin-ui && npm test && npx playwright test --project=functional --trace off tests/browser/beacons.spec.ts` pass.

## 3. Categories

- [ ] 3.1 Extend `categories.spec.ts` first: code 1000 shows the message, marks the code input and sends no request; the existing "existiert bereits" tests stay unchanged and green.
- [ ] 3.2 `admin-ui/src/CategoriesPage.tsx`: export `validateCategoryDraft`, per-field state, `noValidate`, `fieldProps` from EP-55, summary live region kept as the single `role="alert"`, duplicate-code message on the code field and in the summary, focus effect.
- [ ] 3.3 `cd admin-ui && npm test && npx playwright test --project=functional --trace off tests/browser/categories.spec.ts` pass.

## 4. Products

- [ ] 4.1 `admin-ui/src/ProductsPage.tsx` (form block of `product-form-title` and `saveProduct` only): `fieldProps` for Produkt-ID, Name, Preis, Kategorie, Meter, Fach, Reihe; no `role="alert"` on the `<small>`; `errorSummary` for client validation; `splitFieldErrors` for server keys; focus effect. Do not touch the availability dialog or the CSV import if they exist by now.
- [ ] 4.2 Extend `admin-ui/tests/browser/products.spec.ts`: client validation (empty name and price) and a mocked 422 with `name` and `storeId` keys: attributes, focus, summary text contains the `storeId` message, one alert.
- [ ] 4.3 `cd admin-ui && npm test && npx playwright test --project=functional --trace off tests/browser/products.spec.ts` pass.

## 5. Accessibility scan

- [ ] 5.1 Create `admin-ui/tests/browser/a11y-form-errors.spec.ts` in the `a11y` project: for beacon, product and category forms in the failing state (mock as in tasks 2.2, 3.1, 4.2) run axe with the tag list of `a11y-states.spec.ts` at 1440 and 390 px; serious and critical findings fail except entries of `a11y-known.json`.
- [ ] 5.2 `cd admin-ui && npx playwright test --project=a11y --trace off tests/browser/a11y-form-errors.spec.ts` passes; list any new known finding in `a11y-known.json` with route, rule and reason (only when it needs more than a few lines of CSS).

## 6. Final verification

- [ ] 6.1 `cd admin-ui && npm run typecheck && npm run lint && npm test && npm run test:browser` pass (run the browser suite through the machine's heavy-command wrapper when the cloud routine requires it).
- [ ] 6.2 `git diff origin/eng/integration --stat` lists only the files named in `proposal.md` Impact; `admin-ui/src/formErrors.ts`, `StoreCreatePage.tsx`, `StoreDetailPage.tsx` unchanged.
- [ ] 6.3 `npx -y @fission-ai/openspec@1.3.1 validate add-admin-form-error-accessibility --strict` and `validate --all --strict` pass.
- [ ] 6.4 (Mensch: Team) Check the three forms with a screen reader (VoiceOver or NVDA): error read on focus, summary read once; record the result, not claimed by the routine.
